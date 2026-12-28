import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { chmodSync, copyFileSync, mkdirSync, mkdtempSync, readFileSync, realpathSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

const repo = join(dirname(fileURLToPath(import.meta.url)), "../..");
const upstream = join(repo, "scripts/linux/ardia-launch");
const reported = ["ARDIA_DATA_DIR", "ARDIA_CONFIG_HOME", "ARDIA_CLI_HOME", "ARDIA_CLI_BIN_DIR", "ARDIA_DESKTOP", "APPDIR", "APPIMAGE", "BREAKPAD_DUMP_LOCATION"];

function executable(path, body, shell = "/usr/bin/env bash") {
  mkdirSync(dirname(path), { recursive: true });
  writeFileSync(path, `#!${shell}\n${body}\n`);
  chmodSync(path, 0o755);
}

function machine(t) {
  const root = realpathSync(mkdtempSync(join(tmpdir(), "nitrous-launch-")));
  t.after(() => rmSync(root, { recursive: true, force: true }));
  const runtime = join(root, "opt/nitrous/lib/ardia");
  mkdirSync(runtime, { recursive: true });
  copyFileSync(join(repo, "nitrous/linux/nitrous-launch"), join(runtime, "ardia-launch"));
  writeFileSync(join(runtime, "ardia-launch-upstream"), readFileSync(upstream, "utf8").replaceAll("/proc/s", `${root}/proc/s`));
  for (const name of ["ardia-launch", "ardia-launch-upstream"]) chmodSync(join(runtime, name), 0o755);
  writeFileSync(join(runtime, "libardia_app.so"), "so");
  executable(join(runtime, "ardia"), `printf '%s\\0' "$@"\nprintf 'ENV\\0'\nfor name in ${reported.join(" ")}; do [[ -z "\${!name+set}" ]] || printf '%s\\0' "$name=\${!name}"; done`);
  mkdirSync(join(root, "bin"));
  if (spawnSync("readlink", ["-m", "/"]).status !== 0) {
    executable(join(root, "bin/readlink"), "import os, sys\nprint(os.path.realpath(sys.argv[-1]))", "/usr/bin/env python3");
  }
  for (const folder of ["home/.local/share/ardia-gpui/Chromium", "home/.local/share/ardia/cli", "home/.config/ardia/Default", "data/ardia-gpui", "data/ardia", "config/ardia", "mine"]) {
    mkdirSync(join(root, folder), { recursive: true });
  }
  writeFileSync(join(root, "home/.config/ardia/Local State"), "{}");
  for (const home of ["home/.local/share/ardia-gpui/ProgramsV3/cli", "home/.local/share/ardia/cli", "mine/ProgramsV3/cli"]) {
    executable(join(root, home, "current/bin/ardia"), "echo handed over to the ardia command; exit 9");
  }
  symlinkSync(join(root, "home/.local/share/ardia-gpui"), join(root, "shortcut"));
  symlinkSync(join(root, "opt/nitrous/lib/ardia/ardia-launch"), join(root, "bin/nitrous"));
  const launch = (args, env = {}) => {
    const named = (text) => text.replaceAll("ROOT", root);
    const result = spawnSync(join(root, "bin/nitrous"), args.map(named), {
      cwd: root,
      encoding: "utf8",
      env: { PATH: `${join(root, "bin")}:${process.env.PATH}`, HOME: join(root, "home"), ...Object.fromEntries(Object.entries(env).map(([name, value]) => [name, named(value)])) },
    });
    const parts = result.stdout.replaceAll(root, "ROOT").split("\0").slice(0, -1);
    const split = parts.indexOf("ENV");
    return {
      status: result.status,
      stdout: result.stdout,
      stderr: result.stderr.replaceAll(root, "ROOT"),
      args: parts.slice(0, split).filter((arg) => !arg.startsWith("--ozone-platform=")),
      env: Object.fromEntries(parts.slice(split + 1).map((line) => [line.slice(0, line.indexOf("=")), line.slice(line.indexOf("=") + 1)])),
    };
  };
  return { root, launch };
}

function started(result) {
  assert.equal(result.status, 0, result.stderr || result.stdout);
  return result.args;
}

test("Nitrous starts in its own folder and says nothing of Ardia's to the engine", (t) => {
  const { launch } = machine(t);
  const plain = launch([]);
  assert.deepEqual(started(plain), ["--no-first-run", "--data-dir=ROOT/home/.local/share/nitrous"]);
  assert.deepEqual(plain.env, {
    ARDIA_CONFIG_HOME: "ROOT/home/.local/share/nitrous/Config",
    ARDIA_DESKTOP: "nitrous.desktop",
    BREAKPAD_DUMP_LOCATION: "ROOT/home/.local/share/nitrous/Chromium/Ardia Crash Reports",
  });
  const inherited = launch(["https://example.com/"], { XDG_DATA_HOME: "ROOT/data", XDG_CONFIG_HOME: "ROOT/config", ARDIA_CONFIG_HOME: "ROOT/home/.config", ARDIA_CLI_HOME: "ROOT/data/ardia/cli", ARDIA_CLI_BIN_DIR: "ROOT/bin", ARDIA_DESKTOP: "ardia.desktop", APPDIR: "ROOT/app", APPIMAGE: "ROOT/a" });
  assert.deepEqual(started(inherited), ["--no-first-run", "--data-dir=ROOT/data/nitrous", "https://example.com/"]);
  assert.deepEqual(Object.keys(inherited.env), ["ARDIA_CONFIG_HOME", "ARDIA_DESKTOP", "BREAKPAD_DUMP_LOCATION"]);
  assert.equal(inherited.env.ARDIA_CONFIG_HOME, "ROOT/data/nitrous/Config");
  assert.equal(inherited.env.ARDIA_DESKTOP, "nitrous.desktop");
});

test("a word that names an ardia command never reaches the installed ardia command", (t) => {
  const { launch } = machine(t);
  for (const args of [["tabs"], ["--help"], ["--version"], ["--json", "windows"], ["--data-dir=ROOT/mine", "tabs"], ["--data-dir", "ROOT/mine", "call", "profiles.list"]]) {
    assert.doesNotMatch(launch(args).stdout, /handed over/, args.join(" "));
  }
  assert.doesNotMatch(launch(["tabs"], { ARDIA_DATA_DIR: "ROOT/mine", ARDIA_CLI_HOME: "ROOT/home/.local/share/ardia/cli" }).stdout, /handed over/);
});

test("a folder of the caller's own is used however it is written", (t) => {
  const { launch } = machine(t);
  const own = "--data-dir=ROOT/mine";
  const calls = [
    [["--data-dir=ROOT/mine"], {}, [own]],
    [["--data-dir", "ROOT/mine", "about:blank"], {}, [own, "about:blank"]],
    [["-data-dir=ROOT/mine"], {}, [own]],
    [[" --data-dir=ROOT/mine "], {}, [own]],
    [["--data-dir=ROOT/other", "--data-dir=ROOT/mine"], {}, [own]],
    [[], { ARDIA_DATA_DIR: "ROOT/mine" }, [own]],
    [["--data-dir=ROOT/mine"], { ARDIA_DATA_DIR: "ROOT/other" }, [own]],
    [["--user-data-dir=ROOT/mine/p"], {}, ["--data-dir=ROOT/home/.local/share/nitrous", "--user-data-dir=ROOT/mine/p"]],
    [["--user-data-dir", "ROOT/mine/p"], {}, ["--data-dir=ROOT/home/.local/share/nitrous", "--user-data-dir=ROOT/mine/p"]],
  ];
  for (const [args, env, expected] of calls) {
    assert.deepEqual(started(launch(args, env)), ["--no-first-run", ...expected], JSON.stringify([args, env]));
  }
});

test("a headless run keeps its profile inside the folder it was given", (t) => {
  const { launch } = machine(t);
  assert.deepEqual(started(launch(["--headless=new"])), ["--no-first-run", "--data-dir=ROOT/home/.local/share/nitrous", "--user-data-dir=ROOT/home/.local/share/nitrous/Headless", "--headless=new"]);
  assert.deepEqual(started(launch(["-headless", "--data-dir=ROOT/mine/"])), ["--no-first-run", "--data-dir=ROOT/mine/", "--user-data-dir=ROOT/mine/Headless", "-headless"]);
  assert.deepEqual(started(launch(["--headless", "--user-data-dir=ROOT/mine/p"])), ["--no-first-run", "--data-dir=ROOT/home/.local/share/nitrous", "--user-data-dir=ROOT/mine/p", "--headless"]);
});

test("no way of naming one of Ardia's folders starts the engine", (t) => {
  const { launch } = machine(t);
  const folders = [
    "ROOT/home/.local/share/ardia-gpui",
    "ROOT/home/.local/share/ardia-gpui/",
    "ROOT/home/.local/share/ardia-gpui/Chromium",
    "ROOT/home/.local/share/ardia-gpui/not/there/yet",
    "ROOT/home/.local/share/ardia",
    "ROOT/home/.config/ardia",
    "ROOT/home/.config/ardia/Default",
    "ROOT/home/.local/share/nitrous/../ardia-gpui",
    "home/.config/ardia",
    "ROOT/shortcut",
    "ROOT/shortcut/Chromium",
    "ROOT/data/ardia-gpui",
    "ROOT/config/ardia",
  ];
  const forms = [
    (folder) => [[`--data-dir=${folder}`]],
    (folder) => [["--data-dir", folder]],
    (folder) => [[`-data-dir=${folder}`]],
    (folder) => [[`\t--data-dir=${folder}\n`, "https://example.com/"]],
    (folder) => [[`--user-data-dir=${folder}`]],
    (folder) => [["--user-data-dir", folder]],
    (folder) => [[` -user-data-dir=${folder}`, "--headless"]],
    (folder) => [["--data-dir=ROOT/mine", `--data-dir=${folder}`]],
    (folder) => [[], { ARDIA_DATA_DIR: folder }],
  ];
  const calls = [...folders.map((folder) => forms[0](folder)), ...folders.map((folder) => forms[4](folder)), ...forms.map((form) => form(folders[0])), ...forms.map((form) => form("ROOT/shortcut"))];
  for (const [args, env] of calls) {
    const result = launch(args, { XDG_DATA_HOME: "ROOT/data", XDG_CONFIG_HOME: "ROOT/config", ...env });
    const said = JSON.stringify([args, env]);
    assert.equal(result.status, 2, said);
    assert.equal(result.stdout, "", said);
    assert.match(result.stderr, /belongs to Ardia/, said);
  }
});

test("Nitrous refuses to start when its own folder leads into Ardia's", (t) => {
  const { root, launch } = machine(t);
  symlinkSync(join(root, "home/.local/share/ardia-gpui"), join(root, "home/.local/share/nitrous"));
  assert.match(launch([]).stderr, /belongs to Ardia/);
  symlinkSync(join(root, "home/.config/ardia"), join(root, "mine/Chromium"));
  assert.match(launch(["--data-dir=ROOT/mine"]).stderr, /mine\/Chromium belongs to Ardia/);
});

test("switches that would send the engine to its built-in folder are refused", (t) => {
  const { launch } = machine(t);
  const refused = [["--user-data-dir="], ["--user-data-dir"], ["-user-data-dir"], ["--user-data-dir", "--headless"], ["--data-dir="], ["--data-dir"], ["--data-dir= "], ["--data-dir", "https://example.com/"], ["--ardia-shell=webui"], [" -ardia-shell=webui"]];
  for (const args of refused) {
    const result = launch(args);
    assert.equal(result.status, 2, args.join(" "));
    assert.equal(result.stdout, "", args.join(" "));
    assert.match(result.stderr, /^nitrous: /, args.join(" "));
  }
  assert.equal(launch([], { HOME: "" }).status, 2);
});

test("what follows -- is a page, not a switch", (t) => {
  const { launch } = machine(t);
  const pages = ["--", "--user-data-dir=ROOT/home/.config/ardia", "file with spaces.html"];
  assert.deepEqual(started(launch(["--incognito", ...pages])), ["--no-first-run", "--data-dir=ROOT/home/.local/share/nitrous", "--incognito", ...pages]);
});
