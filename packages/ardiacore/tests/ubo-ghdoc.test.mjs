import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { registerHooks } from "node:module";
import { after, test } from "node:test";
import { isDeepStrictEqual } from "node:util";

import { OfflineError, patchedUblock } from "../../../scripts/lib/ublock-pinned.mjs";
import { inert, standInForThePage } from "./ubo-page.mjs";

const UBO_SCRIPT = new URL("../../../crates/ardia-app/resources/ubo.sh", import.meta.url);
const URLHAUS = "assets/thirdparties/urlhaus-filter/urlhaus-filter-online.txt";
const SUFFIXES = "assets/thirdparties/publicsuffix.org/list/effective_tld_names.dat";
const MOVED = /^\|\|((?:raw\.githubusercontent|github)\.com\/.*)\^\$document$/;
const TO_TABLE = "if ( urlTableAdd(urlTables, line) ) { this.goodFilters.delete(line); }";
const OPTIONS = { compress: true, compressThreshold: 65_536 };
const SAMPLE = 110;
const FEW = 2;
const TRIE = { end: 2050, text: 2051, start: 2056 };

registerHooks({
  load(url, context, next) {
    const loaded = next(url, context);
    if (!url.endsWith("?without-table")) return loaded;
    const source = String(loaded.source);
    assert.ok(source.includes(TO_TABLE), "freeze() moves rules into the table");
    return { ...loaded, source: source.replace(TO_TABLE, "") };
  },
});

let opened;
after(async () => (await opened?.catch(() => {}))?.remove());

async function openUblock() {
  const { ext, remove } = await patchedUblock(UBO_SCRIPT);
  const shown = [];
  const Net = class {
    static canSuspend() {
      return false;
    }
    setSuspendableListener() {}
  };
  const packaged = standInForThePage(ext, {
    browser: { webRequest: inert(), publicSuffix: undefined },
    vAPI: {
      Net,
      Tabs: class {},
      tabs: inert({ replace: (_, url) => shown.push(JSON.parse(new URL(url).searchParams.get("details"))) }),
      noTabId: -1,
      isBehindTheSceneTabId: (id) => id < 0,
      defer: { create: () => inert(), once: () => new Promise(() => {}) },
      getURL: (path) => `chrome-extension://ublock/${path}`,
    },
  });
  const load = (name) => import(packaged(`js/${name}`).href);
  await load("storage.js");
  const { default: µb } = await load("background.js");
  await load("ublock.js");
  await load("tab.js");
  const { default: suffixes } = await load("publicsuffix.js");
  const { default: punycode } = await import(packaged("lib/punycode.js").href);
  suffixes.parse(readFileSync(packaged(SUFFIXES), "utf8"), punycode.toASCII);
  const { default: webRequest } = await load("traffic.js");
  const { default: network } = await load("static-net-filtering.js");
  const { default: before } = await load("static-net-filtering.js?without-table");
  const { default: extended } = await load("static-ext-filtering.js");
  const { openArdiaWorker } = await load("ardia-engine.js");
  const { serialize, deserialize } = await load("s14e-serializer.js");
  const { CompiledListReader } = await load("static-filtering-io.js");
  const { FilteringContext } = await load("filtering-context.js");
  const list = readFileSync(packaged(URLHAUS), "utf8");
  const compile = (text, assetKey = "urlhaus-1") => µb.compileFilters(text, { assetKey, trustedSource: true });
  const add = (engine, texts) => {
    for (const text of texts) engine.fromCompiled(new CompiledListReader(text));
    engine.freeze();
  };
  const build = (engine, texts) => {
    engine.reset();
    add(engine, texts);
  };
  const context = new FilteringContext();
  const match = (engine, url, modifiers) => engine.matchRequest(context.fromDetails({ originURL: url, url, type: "main_frame" }), modifiers);
  const ask = (engine, url) =>
    [0b0011, 0].map((modifiers) => {
      const result = match(engine, url, modifiers);
      const { raw, regex } = result === 0 ? {} : engine.toLogData();
      return { result, important: engine.isBlockImportant(), raw, regex };
    });
  const blocks = (engine, url) => match(engine, url, 0b0011) === 1;
  const visit = (url) => {
    shown.length = 0;
    const answer = webRequest.onBeforeRequest({ url, type: "main_frame", tabId: 5, frameId: 0, parentFrameId: -1, method: "GET", requestId: "1", timeStamp: 0 });
    return { canceled: answer?.cancel === true, page: shown[0] };
  };
  const rules = list.split("\n").map((line) => MOVED.exec(line)?.[1]).filter(Boolean);
  return { remove, µb, network, before, extended, openArdiaWorker, serialize, deserialize, list, rules, compiled: compile(list), compile, add, build, ask, blocks, visit };
}

async function ublock(t) {
  opened ??= openUblock();
  try {
    return await opened;
  } catch (error) {
    if (!(error instanceof OfflineError)) throw error;
    return t.skip(error.message);
  }
}

const tablesOf = (saved) => saved.filterRefs.filter((ref) => ref?.hashes);
const engineOf = ({ bidiTrie: { buf32 }, ...rest }) => ({ ...rest, trie: buf32.subarray(TRIE.start, buf32[TRIE.end] >>> 2), text: buf32.subarray(buf32[TRIE.text] >>> 2) });
const entriesOf = (engine) => tablesOf(engine.toSelfie()).reduce((sum, { hashes }) => sum + hashes.length / 4, 0);
const sampleOf = (rules, size = SAMPLE) => rules.filter((_, i) => i % Math.floor(rules.length / size) === 0);
const swapped = (letter) => (letter === "x" ? "y" : "x");

function addressesNear(rule) {
  const slash = rule.indexOf("/");
  const [host, path] = [rule.slice(0, slash), rule.slice(slash)];
  const middle = slash + 1 + ((path.length - 1) >> 1);
  const encoded = (at) => `%${rule.charCodeAt(at).toString(16)}`;
  const own = `https://${rule}`;
  return [
    own,
    `http://${rule}`,
    `ftp://${rule}`,
    `https://www.${rule}`,
    `https://a.b.${rule}`,
    `https://github.${rule}`,
    `https://evil${rule}`,
    `https://evil-${rule}`,
    `https://${host}.evil.example${path}`,
    `https://${host}.${path}`,
    `https://${host === "github.com" ? "raw.githubusercontent.com" : "github.com"}${path}`,
    `https://${host}${path.toUpperCase()}`,
    own.toUpperCase(),
    ...["/", "?", "?raw=1", "#top", "/more", "more", "-more", ".more", "_more", "%20more", ":more", "&more", "\u00e9", `?${"a".repeat(9000)}`].map((tail) => own + tail),
    `https://${host}:443${path}`,
    `http://${host}:80${path}`,
    `https://${host}:8443${path}`,
    `https://user@${rule}`,
    `https://user:word@${rule}`,
    `https://${host}@${rule}`,
    `https://${host}@evil.example${path}`,
    `https://user${"u".repeat(8179 - rule.length)}@${rule}`,
    `https://user${"u".repeat(8180 - rule.length)}@${rule}`,
    `https://${rule.slice(0, middle)}${encoded(middle)}${rule.slice(middle + 1)}`,
    `https://${host}/${path.slice(1).replace("/", "%2F")}`,
    `https://${rule.replace(/%[0-9a-f]{2}/g, (code) => String.fromCharCode(parseInt(code.slice(1), 16)))}`,
    `https://${rule.slice(0, -1)}`,
    `https://${rule.slice(0, -1)}${swapped(rule.at(-1))}`,
    `https://${rule.slice(0, middle)}${rule.slice(middle + 1)}`,
    `https://${rule.slice(0, middle)}${swapped(rule[middle])}${rule.slice(middle + 1)}`,
    `https://${host}/${path}`,
    `https://${rule.slice(0, rule.lastIndexOf("/"))}`,
    `https://evil.example/${rule}`,
    `https://evil.example/?to=${own}`,
    `https://${host}/x?to=${own}`,
    `https://${host}/x/${rule}`,
  ];
}

const repositoryOf = (rule) => rule.split("/").slice(0, 3).join("/");
const userFilters = [
  [false, (rule) => `@@||${rule}^$document`],
  [false, (rule) => `||${rule}^$document,badfilter`],
  [false, (rule) => `||${rule}^$doc,badfilter`],
  [true, (rule) => `||${rule}^$badfilter`],
  [true, (rule) => `@@||${repositoryOf(rule)}/`],
  [false, (rule) => `@@||${repositoryOf(rule)}/$document`],
  [true, (rule) => `||${rule}^$document,important`],
  [true, (rule) => `@@||${rule}^$document\n||${rule}^$document,important`],
  [true, (rule) => `||${rule}^$document`],
  [false, (rule) => `||${rule}^$document,badfilter\n||${rule}^`],
  [true, () => ""],
];

function assertSame({ network, before, ask }, rules, state) {
  let blocked = 0;
  for (const url of rules.flatMap(addressesNear)) {
    const [now, then] = [ask(network, url), ask(before, url)];
    if (!isDeepStrictEqual(now, then)) assert.deepEqual(now, then, `${state}: ${url}`);
    blocked += now[0].result === 1;
  }
  return blocked;
}

test("every GitHub rule of the packaged malware list is in the table, and still blocks its own address", { timeout: 120_000 }, async (t) => {
  const page = await ublock(t);
  if (!page) return;
  const { network, before, compiled, rules, build, blocks } = page;
  build(network, [compiled]);
  build(before, [compiled]);
  assert.ok(rules.length > 100_000, `${rules.length} rules`);
  assert.equal(entriesOf(network), new Set(rules.map((rule) => rule.toLowerCase())).size);
  assert.equal(entriesOf(before), 0);
  const missed = rules.filter((rule) => !blocks(network, `https://${rule}`));
  assert.equal(missed.length, 0, `not blocked: ${missed.slice(0, 3).join(" ")}`);
  for (const count of ["acceptedCount", "discardedCount", "processedFilterCount"]) assert.equal(network[count], before[count], count);
  const size = (engine) => {
    const { bidiTrie, filterData } = engine.toSelfie();
    return bidiTrie.buf32.byteLength + filterData.byteLength;
  };
  assert.ok(size(network) * 4 < size(before), `${size(network)} bytes, ${size(before)} without the table`);
});

test("addresses near a sample of the moved rules get the same answer as without the table, before and after a save", { timeout: 120_000 }, async (t) => {
  const page = await ublock(t);
  if (!page) return;
  const { network, before, compiled, rules, build, serialize, deserialize } = page;
  const sample = sampleOf(rules);
  const engines = [network, before];
  for (const engine of engines) build(engine, [compiled]);
  assertSame(page, sampleOf(rules, FEW), "as built");
  for (const engine of engines) engine.optimize();
  const blocked = assertSame(page, sample, "optimized");
  assert.ok(blocked > sample.length * 10, `${blocked} addresses blocked`);
  for (const engine of engines) assert.equal(engine.fromSelfie(deserialize(serialize(engine.toSelfie(), OPTIONS))), true);
  assert.equal(assertSame(page, sample, "saved and read back"), blocked);
});

test("the user's own exceptions, $badfilter and $important rules act on moved rules as they did", { timeout: 120_000 }, async (t) => {
  const page = await ublock(t);
  if (!page) return;
  const { network, before, compiled, rules, compile, build, blocks } = page;
  const sample = sampleOf(rules);
  const own = compile(sample.map((rule, i) => userFilters[i % userFilters.length][1](rule)).join("\n"), "user-filters");
  for (const texts of [[compiled, own], [own, compiled]]) {
    for (const engine of [network, before]) build(engine, texts);
    assertSame(page, sample.slice(0, FEW), "as built with My filters");
    for (const engine of [network, before]) engine.optimize();
    assert.deepEqual(userFilters.map((_, i) => blocks(network, `https://${sample[i]}`)), userFilters.map(([blocked]) => blocked));
  }
  assertSame(page, sample, "with My filters");
});

test("the user's $important rule for a moved address beats their wider exception, whichever list loads first", { timeout: 120_000 }, async (t) => {
  const page = await ublock(t);
  if (!page) return;
  const { network, compiled, rules, compile, build, visit } = page;
  const own = compile(`@@||${repositoryOf(rules[0])}/\n||${rules[0]}^$document,important`, "user-filters");
  for (const texts of [[compiled, own], [own, compiled]]) {
    build(network, texts);
    assert.equal(visit(`https://${rules[0]}`).canceled, true, "as built");
    network.optimize();
    assert.equal(visit(`https://${rules[0]}`).canceled, true, "optimized");
  }
  build(network, [compiled, compile(`@@||${repositoryOf(rules[0])}/`, "user-filters")]);
  assert.equal(visit(`https://${rules[0]}`).canceled, false, "the exception alone still opens the page");
});

test("rules added to My filters after the engine is built join the ones already in it", { timeout: 120_000 }, async (t) => {
  const page = await ublock(t);
  if (!page) return;
  const { network, before, compiled, rules, compile, add, build, blocks, serialize, deserialize } = page;
  const sample = sampleOf(rules);
  const own = compile(["||github.com/new/thing^$document", `@@||${sample[0]}^$document`].join("\n"), "user-filters");
  const near = ["github.com/new/thing", ...sample];
  for (const engine of [network, before]) {
    build(engine, [compiled]);
    engine.optimize();
    add(engine, [own]);
  }
  assertSame(page, near, "added");
  assert.equal(blocks(network, "https://github.com/new/thing"), true);
  assert.equal(blocks(network, `https://${sample[0]}`), false);
  for (const engine of [network, before]) assert.equal(engine.fromSelfie(deserialize(serialize(engine.toSelfie(), OPTIONS))), true);
  assertSame(page, near, "added, saved and read back");
});

test("a list compiled in slices puts the same rules in the table as one compiled in one go", { timeout: 120_000 }, async (t) => {
  const page = await ublock(t);
  if (!page) return;
  const { µb, network, list, compiled, build } = page;
  const sliced = await µb.ardiaCompileInSlices(list, { assetKey: "urlhaus-1", trustedSource: true });
  assert.ok(sliced === compiled);
  build(network, [compiled]);
  const whole = engineOf(network.toSelfie());
  build(network, [sliced]);
  assert.ok(isDeepStrictEqual(engineOf(network.toSelfie()), whole));
});

test("the worker hands over the table, its counts and its $badfilter rules with the engine, and the old table answers until then", { timeout: 120_000 }, async (t) => {
  const page = await ublock(t);
  if (!page) return;
  const { µb, network, extended, compiled, rules, compile, build, blocks, openArdiaWorker } = page;
  const [kept, canceled] = sampleOf(rules).map((rule) => `https://${rule}`);
  const own = compile(`||${canceled.slice(8)}^$document,badfilter`, "user-filters");
  build(network, [compiled, own]);
  extended.reset();
  extended.freeze();
  const here = engineOf(network.toSelfie());
  build(network, [compile("||github.com/old/thing^$document")]);
  const answers = () => ["https://github.com/old/thing", kept, canceled].map((url) => blocks(network, url));
  assert.deepEqual(answers(), [true, false, false]);

  const worker = openArdiaWorker();
  t.after(worker.close);
  const counts = await worker.ask("apply", { content: compiled, options: µb.ardiaCosmeticOptions(false) });
  assert.ok(counts.entryUsedCount >= new Set(rules).size);
  await worker.ask("apply", { content: own, options: µb.ardiaCosmeticOptions(true) });
  const there = await worker.ask("finish");
  assert.deepEqual(answers(), [true, false, false], "the page's engine is still the old one");
  assert.ok(isDeepStrictEqual(engineOf(there.network), here), "the worker's engine is the one the page would build");
  assert.equal(network.fromSelfie(there.network), true);
  assert.deepEqual(answers(), [false, true, false]);
});

test("a saved engine whose table was damaged is refused", { timeout: 120_000 }, async (t) => {
  const page = await ublock(t);
  if (!page) return;
  const { network, compiled, rules, build, blocks, serialize, deserialize } = page;
  build(network, [compiled]);
  const text = serialize(network.toSelfie(), OPTIONS);
  for (const damage of [(table) => (table.hashes[4] ^= 1), (table) => (table.hashes = table.hashes.slice(4)), (table) => delete table.hashes]) {
    const saved = deserialize(text);
    damage(tablesOf(saved)[0]);
    assert.equal(network.fromSelfie(saved), false);
    assert.equal(blocks(network, `https://${rules[0]}`), false);
  }
  assert.equal(network.fromSelfie(deserialize(text)), true);
  assert.equal(blocks(network, `https://${rules[0]}`), true);
});

test("opening a moved address shows the blocked page with its rule, unless the list is off or the site is trusted", { timeout: 120_000 }, async (t) => {
  const page = await ublock(t);
  if (!page) return;
  const { µb, network, extended, compiled, rules, compile, build, visit } = page;
  extended.reset();
  extended.freeze();
  build(network, [compiled]);
  for (const rule of sampleOf(rules).slice(0, 20)) {
    const url = `https://${rule}?raw=1`;
    const { canceled, page: details } = visit(url);
    assert.equal(canceled, true, url);
    assert.equal(details.url, url);
    assert.equal(details.fs, `||${rule.toLowerCase()}^$document`);
    const line = compile(details.fs).split("\n").find((text) => text.includes(rule.toLowerCase()));
    assert.ok(line && compiled.includes(`${line}\n`), "the blocked page finds its list by the compiled rule");
    µb.trustedSites.fromText("github.com\nraw.githubusercontent.com");
    assert.equal(visit(url).canceled, false, `trusted: ${url}`);
    µb.trustedSites.fromText("");
    assert.equal(visit(url).canceled, true, `no longer trusted: ${url}`);
  }
  build(network, [compile("||evil.example^$document", "easylist")]);
  for (const rule of sampleOf(rules)) assert.equal(visit(`https://${rule}`).canceled, false, `list off: ${rule}`);
});
