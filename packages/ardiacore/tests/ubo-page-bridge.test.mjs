import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { after, test } from "node:test";
import vm from "node:vm";

import { OfflineError, patchedUblock } from "../../../scripts/lib/ublock-pinned.mjs";

const built = await patchedUblock(new URL("../scripts/ubo.sh", import.meta.url)).catch((error) => {
  if (error instanceof OfflineError) return { missing: error.message };
  throw error;
});
const bundled = { skip: built.missing ?? false };
after(() => built.remove?.());

const ORIGIN = "chrome-extension://blockjmkbacgjkknlgpkjjiijinjdanf";
const scripts = readFileSync(new URL("../../../crates/ardia-app/src/content_blocker/scripts.rs", import.meta.url), "utf8");
const readExt = (rel) => readFileSync(new URL(rel, built.ext), "utf8");
const copied = (value) => JSON.parse(JSON.stringify(value));

function messagingBlock(source) {
  const start = source.indexOf("vAPI.messaging = {");
  const last = "vAPI.messaging.start();\n";
  const end = source.indexOf(last, start);
  assert.ok(start > 0 && end > start, "vapi-background.js has a messaging block");
  return source.slice(start, end + last.length);
}

function pages(answer, noAnswer = null) {
  const storage = new Map();
  let listener;
  const background = vm.createContext({
    EXTENSION_ORIGIN: ORIGIN,
    ubolog: () => {},
    vAPI: {},
    browser: { runtime: { onMessage: { addListener: (heard) => { listener = heard; } } } },
  });
  vm.runInContext(messagingBlock(readExt("js/vapi-background.js")), background);
  background.vAPI.messaging.setup(() => background.vAPI.messaging.UNHANDLED);
  background.vAPI.messaging.listen({ name: "dashboard", listener: answer, privileged: true });

  const local = {
    get: (key, done) => done(storage.has(key) ? { [key]: storage.get(key) } : {}),
    set: (values, done) => {
      for (const [key, value] of Object.entries(values)) storage.set(key, value);
      done();
    },
    remove: (key, done) => {
      storage.delete(key);
      done();
    },
  };
  const sendMessage = (message, done) => {
    const kept = listener(copied(message), { origin: ORIGIN, url: `${ORIGIN}/blank.html` }, (reply) => setImmediate(done, reply === undefined ? noAnswer : copied(reply)));
    assert.equal(kept, true, "the background page keeps the reply open");
  };
  const prelude = /const PRELUDE: &str = r#"([\s\S]*?)"#;/.exec(scripts)[1];
  const helpers = prelude
    .slice(0, prelude.indexOf("Promise.resolve().then(() => { if (location.origin"))
    .replace("%FAILING%", "false")
    .replace("%OFF%", '""')
    .replace("%ORIGIN%", JSON.stringify(ORIGIN))
    .replace("%LEFT%", "20000")
    .replace("%RELOAD%", "4000");
  const call = async (expression) => {
    const page = vm.createContext({ chrome: { runtime: { sendMessage }, storage: { local } }, setTimeout, clearTimeout, vAPI: { uBO: true } });
    vm.runInContext("var self = globalThis; var window = globalThis;", page);
    vm.runInContext(readExt("js/vapi-client.js"), page);
    return vm.runInContext(`{\n${helpers}\n${expression}\n}`, page, { timeout: 5000 }).then(
      (value) => ({ value }),
      (error) => ({ error: error.message }),
    );
  };
  return { storage, call };
}

test("a list reload that fails in uBlock Origin stays pending until a later one works", bundled, async () => {
  let broken = true;
  const heard = [];
  const { storage, call } = pages(async (message) => {
    heard.push(message.what);
    if (message.what === "reloadAllFilters" && broken) throw new Error("the lists didn't load");
  });
  assert.deepEqual(await call("applyLists(['easylist'])"), { error: "reloadAllFilters: no reply" });
  assert.deepEqual(heard, ["applyFilterListSelection", "reloadAllFilters"]);
  assert.ok(storage.has("ardiaReloadPending"), "the next call still has a reload to finish");
  broken = false;
  assert.deepEqual(await call("pendingReload().then((asked) => asked ? reloadLists() : null).then(() => null)"), { value: null });
  assert.deepEqual(heard, ["applyFilterListSelection", "reloadAllFilters", "reloadAllFilters"]);
  assert.equal(storage.has("ardiaReloadPending"), false);
});

test("a setting uBlock Origin can't write is an error, and one without an answer isn't", bundled, async () => {
  for (const noAnswer of [null, undefined]) {
    const { call } = pages((message) => {
      if (message.whitelist === undefined) throw new Error("no whitelist");
    }, noAnswer);
    assert.deepEqual(await call("send({what: 'setWhitelist'})"), { error: "setWhitelist: no reply" });
    assert.deepEqual(await call("send({what: 'setWhitelist', whitelist: 'example.com'})"), { value: null });
  }
});
