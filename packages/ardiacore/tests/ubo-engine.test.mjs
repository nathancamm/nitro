import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { after, test } from "node:test";
import { isDeepStrictEqual } from "node:util";

import { OfflineError, patchedUblock } from "../../../scripts/lib/ublock-pinned.mjs";
import { standInForThePage } from "./ubo-page.mjs";

const UBO_SCRIPT = new URL("../../../crates/ardia-app/resources/ubo.sh", import.meta.url);
const LISTS = { "ublock-filters": "assets/ublock/filters.min.txt", easylist: "assets/thirdparties/easylist/easylist.txt" };

const OPTIONS = { compress: true, compressThreshold: 65_536 };

let opened;
after(async () => (await opened?.catch(() => {}))?.remove());

async function ublock(t) {
  opened ??= patchedUblock(UBO_SCRIPT).then(async ({ ext, remove }) => {
    const packaged = standInForThePage(ext);
    const load = (name) => import(packaged(`js/${name}.js`).href);
    await load("storage");
    const { default: µb } = await load("background");
    const raw = Object.entries(LISTS).map(([assetKey, path]) => [readFileSync(packaged(path), "utf8"), { assetKey, trustedSource: true }]);
    return { remove, load, µb, raw, compiled: raw.map((list) => µb.compileFilters(...list)) };
  });
  try {
    return await opened;
  } catch (error) {
    if (!(error instanceof OfflineError)) throw error;
    return t.skip(error.message);
  }
}

test("lists compiled in slices, several at a time, give the same text as lists compiled in one go", { timeout: 120_000 }, async (t) => {
  const page = await ublock(t);
  if (!page) return;
  assert.ok(page.compiled.every((text) => text.length > 1_000_000));
  const sliced = await Promise.all(page.raw.map((list) => page.µb.ardiaCompileInSlices(...list)));
  assert.ok(sliced.every((text, i) => text === page.compiled[i]));
});

test("an engine built and saved in the worker matches the one made in place", { timeout: 120_000 }, async (t) => {
  const page = await ublock(t);
  if (!page) return;
  const { load, µb, compiled } = page;
  const [{ default: network }, { default: extended }, { openArdiaWorker }, { serialize }] = await Promise.all(
    ["static-net-filtering", "static-ext-filtering", "ardia-engine", "s14e-serializer"].map(load),
  );
  network.reset();
  extended.reset();
  const total = (name) => network[name] + extended[name];
  const counts = compiled.map((text) => {
    const before = [total("acceptedCount"), total("discardedCount")];
    µb.applyCompiledFilters(text, false);
    const entryCount = total("acceptedCount") - before[0];
    return { entryCount, entryUsedCount: entryCount - (total("discardedCount") - before[1]) };
  });
  network.freeze();
  extended.freeze();
  const here = { network: network.toSelfie(), extended: extended.toSelfie() };

  const worker = openArdiaWorker();
  t.after(worker.close);
  for (const [i, content] of compiled.entries()) assert.deepEqual(await worker.ask("apply", { content, options: µb.ardiaCosmeticOptions(false) }), counts[i]);
  const { hints, ...there } = await worker.ask("finish");
  assert.ok(hints["SNFE.origHNTrieContainer.trieDetails"]);
  assert.ok(isDeepStrictEqual(there, here), "both ways of building give the same engine");
  const saved = await worker.ask("save", { options: OPTIONS });
  assert.ok(saved.texts.network === serialize(here.network, OPTIONS) && saved.texts.extended === serialize(here.extended, OPTIONS), "both ways of saving give the same text");
  assert.equal((await extended.fromSelfie(there.extended)) && network.fromSelfie(there.network), true);
});
