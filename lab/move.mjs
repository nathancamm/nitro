import { spawn, spawnSync, execFileSync } from "node:child_process"; import { mkdtempSync, mkdirSync, openSync, writeFileSync, readFileSync } from "node:fs"; import { homedir } from "node:os"; import { join } from "node:path"; import http from "node:http";
const [app, out, side, film = ""] = process.argv.slice(2), sleep = (m) => new Promise((d) => setTimeout(d, m)), say = (...a) => console.log("RESULT", side, ...a);
const sh = (c, ...a) => (spawnSync(c, a.map(String), { encoding: "utf8", timeout: 20000 }).stdout ?? "").trim(), drv = (...a) => sh("/tmp/drv", ...a), shot = (n) => sh("screencapture", "-x", `${out}/${side}-${n}.png`);
const page = (title, colour, extra = "") => `<!doctype html><title>${title}</title>${extra}<body style="margin:0;background:${colour};font:600 60px sans-serif;padding:60px">${title}`, loads = [];
http.createServer((q, r) => { const at = new URL(q.url, "http://x").pathname; loads.push(at);
  if (at === "/m.json") { r.writeHead(200, { "content-type": "application/json" }); return r.end(JSON.stringify({ name: "Recipes", short_name: "Recipes", start_url: "/recipes", scope: "/recipes", display: "standalone", icons: [{ src: "/icon.svg", sizes: "any", type: "image/svg+xml" }] })); }
  if (at === "/icon.svg") { r.writeHead(200, { "content-type": "image/svg+xml" }); return r.end(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512"><rect width="512" height="512" rx="90" fill="#d2691e"/><circle cx="256" cy="256" r="130" fill="#fff"/></svg>`); }
  r.writeHead(200, { "content-type": "text/html" }); r.end(at === "/recipes" ? page("Recipes", "#ffe4c4", "<link rel=manifest href=/m.json>") : page("Shopping list", "#d0ebd8")); }).listen(8931, "127.0.0.1");
const data = mkdtempSync(join(homedir(), "m-")), tab = (id, path, title) => ({ id, windowId: "w1", profileId: "default", url: `http://127.0.0.1:8931${path}`, title, favicon: null, pinned: false, muted: false, zoom: 1, customTitle: null, customIcon: null, pinnedUrl: null, openerId: null, createdAt: 1, lastActiveAt: 1 });
const seed = (ids) => writeFileSync(join(data, "session.json"), JSON.stringify({ version: 2, profiles: { default: { id: "default", name: "Personal", color: "plum", icon: null, createdAt: 1 } }, profileOrder: ["default"], windows: [{ id: "w1", profileId: "default", incognito: false, sidebarOpen: true, frame: [20, 50, 860, 560], createdAt: 1, tabIds: ids, activeTabIds: { default: "t1" } }], windowOrder: ["w1"], focusedWindowId: "w1", tabs: [tab("t1", "/recipes", "Recipes"), tab("t2", "/list", "Shopping list")].filter((t) => ids.includes(t.id)), groups: [], splits: [], closedTabs: [], closedWindows: [], closedGroups: [], cleanedTabs: [], settings: { cliControl: true, appearance: "light", restoreSession: true, warnBeforeQuitting: false, warnBeforeClosingWindow: false, warnBeforeClosingLastTab: false } }));
mkdirSync(join(data, "config")); for (const f of ["config.json", "config/config.json"]) writeFileSync(join(data, f), JSON.stringify({ settings: { shortcuts: { installPageAsApp: "f8", openInApp: "f9" } } }));
writeFileSync(join(data, "onboarding.json"), JSON.stringify({ version: 1, completedAt: 1 })); writeFileSync(join(data, "telemetry.json"), JSON.stringify({ sharing: false, installId: null, decidedAt: 1, askDoneAt: 1 }));
const binary = join(app, "Contents/MacOS", execFileSync("plutil", ["-extract", "CFBundleExecutable", "raw", join(app, "Contents/Info.plist")]).toString().trim()), log = openSync(`${out}/${side}-app.log`, "w");

const env = { ...process.env, ARDIA_DATA_DIR: data, RUST_LOG: "info", ARDIA_INSTANCE: "chromiumSwitches=--use-mock-keychain", ARDIA_TEST: "keychain=1" };
let p; const wins = () => drv("ax", p.pid, "texts"), titles = () => wins().split("\n").filter(Boolean).map((l) => l.split("|")).map(([sub, , , , title]) => `"${title}"`).join(" + ");
const tabs = () => { const all = [...wins().matchAll(/button '([^']*)' (\d+),(\d+)/g)].filter((m) => Number(m[2]) === 115 && Number(m[3]) > 200).map((m) => m[1]); return all.slice(0, -1).join(", ") || "none"; };
const button = (names) => { for (const n of names) { const m = new RegExp(`button '${n}' (\\d+),(\\d+)`, "i").exec(wins()); if (m) { drv("click", m[1], m[2]); return n; } } return ""; };
const scene = async (name, ids, act) => {
  seed(ids); loads.length = 0; p = spawn(binary, ["--no-onboarding", "--use-mock-keychain"], { env, stdio: ["ignore", log, log] });
  for (let i = 0; i < 80 && !loads.includes("/recipes"); i++) await sleep(500); await sleep(4000); drv("raise", p.pid, "Recipes"); await sleep(1200);
  const rec = film && spawn("screencapture", ["-v", "-x", "-V", "30", `${out}/${side}-${name}.mov`], { stdio: "inherit" }), began = Date.now(); if (rec) await sleep(2500);
  say(`${name}, at first: tabs ${tabs()} | pages asked for: ${loads.filter((x) => /recipes|list/.test(x)).join(" ")}`); shot(`${name}-1`);
  const at = await act(began); await sleep(2300); drv("raise", p.pid, ""); await sleep(2800); shot(`${name}-2`); say(`${name}, after the move: windows ${titles()} | tabs ${tabs()} | pages asked for: ${loads.filter((x) => /recipes|list/.test(x)).join(" ")}`);
  if (rec) { writeFileSync(`${out}/${side}-${name}.json`, JSON.stringify({ at })); await new Promise((d) => rec.on("close", d)); }
  p.kill("SIGKILL"); sh("pkill", "-9", "-f", "app_mode_loader"); await sleep(3000);
};
await scene("dialog", ["t1", "t2"], async (began) => { drv("key", 100); await sleep(3000); say("  pressed", button(["Next"])); await sleep(2000); say("  pressed", button(["Install"])); for (let i = 0; i < 12 && !/Open tab in app/.test(wins()); i++) await sleep(700); await sleep(900); const at = (Date.now() - began) / 1000; say("  pressed", button(["Open tab in app"])); return at; });
await scene("command", ["t1", "t2"], async (began) => { const at = (Date.now() - began) / 1000; drv("key", 101); return at; });
await scene("only", ["t1"], async (began) => { const at = (Date.now() - began) / 1000; drv("key", 101); return at; });
process.exit(0);
