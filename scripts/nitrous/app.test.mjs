import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import { chmodSync, cpSync, existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, realpathSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import test from "node:test";

const root = join(dirname(fileURLToPath(import.meta.url)), "../..");
const resources = join(root, "crates/ardia-app/resources");
const onMac = { skip: process.platform !== "darwin" && "the bundler packages a macOS app and runs only on a Mac" };
const helperNames = ["Chromium Helper (Alerts).app", "Chromium Helper (Aperitif Alerts).app"];

function writeTool(dir, name, body) {
  writeFileSync(join(dir, name), `#!/usr/bin/env bash\nset -euo pipefail\n${body}\n`);
  chmodSync(join(dir, name), 0o755);
}

function plist(entries) {
  const body = Object.entries(entries).map(([key, value]) => `<key>${key}</key><string>${value}</string>`).join("");
  return `<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict>${body}</dict></plist>`;
}

function readPlist(app) {
  const result = spawnSync("plutil", ["-convert", "json", "-o", "-", join(app, "Contents/Info.plist")], { encoding: "utf8" });
  assert.equal(result.status, 0, result.stderr);
  return JSON.parse(result.stdout);
}

function fakeEngine(work) {
  const framework = join(work, "engine/Chromium Framework.framework");
  const version = join(framework, "Versions/A");
  mkdirSync(join(version, "Helpers"), { recursive: true });
  writeFileSync(join(version, "Chromium Framework"), "engine", { mode: 0o755 });
  symlinkSync("A", join(framework, "Versions/Current"));
  symlinkSync("Versions/Current/Chromium Framework", join(framework, "Chromium Framework"));
  for (const name of helperNames) {
    const contents = join(version, "Helpers", name, "Contents");
    mkdirSync(join(contents, "Resources"), { recursive: true });
    writeFileSync(join(contents, "Info.plist"), plist({
      CFBundleIdentifier: "com.ardia.browser.framework.AlertNotificationService",
      CFBundleName: "Chromium",
      CFBundleIconFile: "app.icns",
      CFBundleIconName: "AppIcon",
    }));
    writeFileSync(join(contents, "Resources/app.icns"), "crown");
    writeFileSync(join(contents, "Resources/Assets.car"), "crown");
  }
  return framework;
}

function bundle(t, { brand = "nitrous", actool = true, engine = false } = {}) {
  const work = realpathSync(mkdtempSync(join(tmpdir(), "nitrous-app-")));
  t.after(() => rmSync(work, { recursive: true, force: true }));
  const [target, bin, out] = ["target", "bin", "out"].map((name) => join(work, name));
  for (const dir of [join(target, "debug"), bin, out]) mkdirSync(dir, { recursive: true });
  t.after(() => rmSync(`/tmp/ardia-app-swap-${createHash("sha256").update(out).digest("hex").slice(0, 16)}.lockf`, { force: true }));
  writeFileSync(join(target, "debug/ardia"), "stub");
  chmodSync(join(target, "debug/ardia"), 0o755);
  writeTool(bin, "xcrun", `[[ "\${1:-}" == actool ]] || exit 1
[[ "\${2:-}" != --version ]] || { echo fake; exit 0; }
${actool ? "" : "exit 1"}
while [[ $# -gt 0 ]]; do
  case "$1" in
    --compile) into="$2"; shift 2 ;;
    --app-icon) name="$2"; shift 2 ;;
    *) source="$1"; shift ;;
  esac
done
[[ -f "$source/icon.json" ]] || exit 1
printf 'catalog of %s' "$(basename "$source")" > "$into/Assets.car"
printf 'icns of %s' "$(basename "$source")" > "$into/$name.icns"`);
  writeTool(bin, "iconutil", `while [[ $# -gt 0 ]]; do if [[ "$1" == -o ]]; then printf ardia-icns > "$2"; fi; shift; done`);
  writeTool(bin, "otool", `echo "@executable_path/../Frameworks"`);
  writeTool(bin, "codesign", `printf '%s\\n' "$*" >> "${work}/signed"`);
  for (const [name, body] of [["install_name_tool", "exit 0"], ["curl", "exit 1"]]) writeTool(bin, name, body);
  const framework = engine ? ["--framework", fakeEngine(work)] : ["--no-framework"];
  const result = spawnSync("bash", [join(root, "scripts/build-gpui-macos.sh"), "--brand", brand, ...framework, "--skip-build", "--out", out], {
    cwd: root,
    encoding: "utf8",
    env: { ...process.env, CI: "", CARGO_TARGET_DIR: target, PATH: `${bin}:${process.env.PATH}` },
  });
  return { ...result, work, out, app: join(out, "Nitrous.app") };
}

test("Nitrous.app carries its own ID, name and wording, and only offers to open web files", onMac, (t) => {
  const { app, out, status, stderr } = bundle(t);
  assert.equal(status, 0, stderr);
  assert.deepEqual(readdirSync(out), ["Nitrous.app"]);
  const info = readPlist(app);
  assert.equal(info.CFBundleIdentifier, "io.github.nathancamm.nitrous");
  assert.deepEqual([info.CFBundleName, info.CFBundleDisplayName], ["Nitrous", "Nitrous"]);
  assert.deepEqual(info.CFBundleDocumentTypes.map((type) => type.LSHandlerRank), ["Alternate"]);
  const { CFBundleExecutable, OSAScriptingDefinition, ArdiaEngineMatch, ...shown } = info;
  assert.equal(CFBundleExecutable, "ardia");
  assert.equal(OSAScriptingDefinition, "Ardia.sdef");
  assert.doesNotMatch(JSON.stringify(shown), /ardia/i);
  assert.match(info.NSLocalNetworkUsageDescription, /^Nitrous finds/);
  assert.match(info.NSCalendarsFullAccessUsageDescription, /Nitrous/);
});

test("Nitrous.app shows its own icon, and the build stops rather than fall back to Ardia's", onMac, (t) => {
  const { app, status, stderr } = bundle(t);
  assert.equal(status, 0, stderr);
  const packed = join(app, "Contents/Resources");
  const info = readPlist(app);
  assert.deepEqual([info.CFBundleIconFile, info.CFBundleIconName], ["Nitrous", "Nitrous"]);
  assert.equal(readFileSync(join(packed, "Assets.car"), "utf8"), "catalog of Nitrous.icon");
  assert.equal(readFileSync(join(packed, "Nitrous.icns"), "utf8"), "icns of Nitrous.icon");
  assert.deepEqual(readFileSync(join(packed, "AppIcon.icns")), readFileSync(join(resources, "Nitrous.icns")));

  const failed = bundle(t, { actool: false });
  assert.notEqual(failed.status, 0);
  assert.match(failed.stderr, /Nitrous\.icon could not be compiled/);
  assert.equal(existsSync(failed.app), false);
});

test("Nitrous's notification helpers are their own apps, and the shared engine is left as it was", onMac, (t) => {
  const { app, work, status, stderr } = bundle(t, { engine: true });
  assert.equal(status, 0, stderr);
  const helpers = "Chromium Framework.framework/Versions/Current/Helpers";
  for (const name of helperNames) {
    const packed = join(app, "Contents/Frameworks", helpers, name);
    const info = readPlist(packed);
    assert.equal(info.CFBundleIdentifier, "io.github.nathancamm.nitrous.framework.AlertNotificationService", name);
    assert.deepEqual([info.CFBundleName, info.CFBundleIconFile, info.CFBundleIconName], ["Nitrous", "Nitrous", "Nitrous"], name);
    const files = readdirSync(join(packed, "Contents/Resources")).sort();
    assert.deepEqual(files, ["Assets.car", "Nitrous.icns"], name);
    for (const file of files) assert.doesNotMatch(readFileSync(join(packed, "Contents/Resources", file), "utf8"), /crown/, name);
    const source = join(work, "engine", helpers, name);
    assert.equal(readPlist(source).CFBundleIdentifier, "com.ardia.browser.framework.AlertNotificationService", name);
    assert.equal(readFileSync(join(source, "Contents/Resources/app.icns"), "utf8"), "crown", name);
  }
  assert.match(readFileSync(join(work, "signed"), "utf8"), /--deep --sign - .*Nitrous\.app/);
});

test("the packaged ID is the one the app calls itself", onMac, (t) => {
  const brand = join(root, "crates/ardia-platform/src/brand.rs");
  if (!existsSync(brand)) return t.skip("crates/ardia-platform/src/brand.rs is not on this branch");
  const id = readFileSync(brand, "utf8").match(/BUNDLE_ID: &str =\s*"([^"]+)"/)?.[1];
  const { app, status, stderr } = bundle(t);
  assert.equal(status, 0, stderr);
  assert.equal(readPlist(app).CFBundleIdentifier, id);
});

test("the real actool compiles Nitrous.icon with both appearances", onMac, (t) => {
  if (spawnSync("xcrun", ["actool", "--version"]).status !== 0) return t.skip("actool is not installed");
  const into = mkdtempSync(join(tmpdir(), "nitrous-icon-"));
  t.after(() => rmSync(into, { recursive: true, force: true }));
  cpSync(join(resources, "Nitrous.icon"), join(into, "Nitrous.icon"), { recursive: true });
  const built = spawnSync("xcrun", ["actool", "--compile", into, "--app-icon", "Nitrous", "--platform", "macosx", "--minimum-deployment-target", "12.0", "--output-partial-info-plist", join(into, "partial.plist"), join(into, "Nitrous.icon")], { encoding: "utf8" });
  assert.equal(built.status, 0, built.stdout + built.stderr);
  assert.ok(existsSync(join(into, "Nitrous.icns")));
  const info = spawnSync("xcrun", ["assetutil", "--info", join(into, "Assets.car")], { encoding: "utf8" });
  const looks = new Set(JSON.parse(info.stdout).filter((asset) => asset.AssetType === "IconImageStack").map((asset) => asset.Appearance));
  assert.ok(looks.has("NSAppearanceNameAqua") && looks.has("NSAppearanceNameDarkAqua"), [...looks].join());
});
