import assert from "node:assert/strict";
import { test } from "node:test";
import { read } from "../lib/gpui-source.mjs";

test("the Mac app turns on the Linux launcher's loading features with the same settings", () => {
  const linux = [...read("scripts/linux/ardia-launch").matchAll(/^ *loading_features\+?=,?(.*)$/gm)].flatMap(([, list]) => list.split(","));
  const mac = read("crates/ardia-engine/src/launch.rs").match(/const ENABLED_FEATURES: &str = "([^"]*)"/)[1].replace(/\\\n/g, "").split(",");
  const name = (entry) => entry.split(":")[0];
  assert.ok(linux.length > 0, "the launcher lists its loading features");
  assert.deepEqual(mac.filter((entry) => linux.some((ours) => name(ours) === name(entry))), linux);
});
