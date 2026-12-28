import assert from "node:assert/strict";
import { test } from "node:test";
import { production, read, rust, ui } from "../lib/gpui-source.mjs";

const uncapped = (code) =>
  [...code.matchAll(/\bTimedTransformation::(?:new|rotation)\(/g)]
    .map(({ index }) => code.slice(index).split(/;|\n\s*\}/)[0])
    .filter((animation) => !/\.with_max_fps\(/.test(animation));

test("every glyph that turns or breathes on its own is capped, since the fastest one paces its whole window", () => {
  const found = rust(ui).map((path) => [path, production(read(path))]).filter(([, code]) => code.includes("TimedTransformation::"));
  assert.ok(found.length >= 3, `found only ${found.map(([path]) => path)}`);
  assert.deepEqual(found.flatMap(([path, code]) => uncapped(code).map((animation) => `${path}: ${animation}`)), [], "end it with .with_max_fps(ardia_theme::motion::INDICATOR_MAX_FPS)");
  assert.equal(uncapped("glyph.with(TimedTransformation::rotation(turn, pose))\n}").length, 1);
  assert.equal(uncapped("TimedTransformation::new(a).alternate();\nTimedTransformation::new(b).with_max_fps(20.0);").length, 1);
});
