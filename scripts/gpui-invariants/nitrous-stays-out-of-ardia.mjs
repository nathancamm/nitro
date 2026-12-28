import assert from "node:assert/strict";
import { test } from "node:test";
import { production, quoted, read, rust } from "../lib/gpui-source.mjs";

const ardiasPlaces =
  /com\.ardia\.browser|dev\.ardia\.(?:browser|linux)|ardia-gpui|Application Support\/Ardia|\.local\/(?:bin|share\/ardia)|\.config\/ardia|\bardia\.desktop\b|^Ardia (?:Connected Accounts|Plugins|Shared|Sync|Sync Key|Sync Google Drive)\b/;
const namesArdiaOnPurpose = {
  "crates/ardia-app/src/cli/folders.rs": "the folders Nitrous refuses to open",
  "crates/ardia-app/src/cli/mod.rs": "the release id a build is compared with",
  "crates/ardia-app/src/plugins/legacy_install.rs": "folder names a catalog may list; Nitrous resolves none of them",
  "crates/ardia-app/src/sync_engine/actions/platform/linux_reauth.rs": "the policy the engine also asks for",
};
const featureTitles = "crates/ardia-browsing-core/src/features.rs";
const named = (path) => quoted(production(read(path)).split("#[test]")[0]).filter((text) => ardiasPlaces.test(text));

test("no part of Nitrous names a folder, login item or keychain entry of Ardia's", () => {
  const found = rust("crates")
    .filter((path) => path !== featureTitles && !namesArdiaOnPurpose[path])
    .flatMap((path) => named(path).map((text) => `${path}: ${text}`));
  assert.deepEqual(found, [], "take the name from crates/ardia-platform/src/brand.rs");
  for (const path of Object.keys(namesArdiaOnPurpose)) assert.notDeepEqual(named(path), [], `${path} no longer needs its exception`);
});

test("none of Nitrous's own names is one of Ardia's", () => {
  const names = quoted(production(read("crates/ardia-platform/src/brand.rs")));
  assert.ok(names.length > 0);
  assert.deepEqual(names.filter((name) => !/nitrous/i.test(name) || /ardia/i.test(name)), []);
});
