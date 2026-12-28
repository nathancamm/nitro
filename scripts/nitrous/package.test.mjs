import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

test("the Linux packager and installer pass their Python tests", () => {
  const suite = fileURLToPath(new URL("../../nitrous/linux/test_package.py", import.meta.url));
  const run = spawnSync("python3", ["-IB", suite], { encoding: "utf8" });
  assert.equal(run.status, 0, run.stderr);
  assert.match(run.stderr, /^Ran [1-9]\d* tests/m);
});
