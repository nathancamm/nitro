import assert from "node:assert/strict";
import { test } from "node:test";
import { app, production, read, rust, state, ui } from "../lib/gpui-source.mjs";

test("the desktop app unpacks the bang list only for typed text with a ! in it", () => {
  const sources = [app, ui, state].flatMap(rust).map((path) => [path, production(read(path))]);
  assert.ok(sources.some(([, code]) => /\bBangs::bundled_for\(/.test(code)), "the command bar still looks bangs up");
  assert.deepEqual(sources.filter(([, code]) => /\bBangs::bundled\b/.test(code)).map(([path]) => path), [], "Bangs::bundled() keeps about 1.4 MB for good, so go through Bangs::bundled_for(text)");
});
