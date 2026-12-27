import { spawn, spawnSync } from "node:child_process";
import { openSync, readFileSync, writeFileSync } from "node:fs";
import http from "node:http";
import path from "node:path";
import { setTimeout as sleep } from "node:timers/promises";
const [side, exe, root, out] = process.argv.slice(2);
const PAGES = { mail: ["Mail", "#1d4ed8"], docs: ["Docs", "#15803d"], notes: ["Notes", "#b45309"], calendar: ["Calendar", "#dc2626"] };
const server = http.createServer((request, response) => {
  const page = PAGES[request.url.slice(1)];
  if (!page) { response.statusCode = 404; response.end(); return; }
  response.setHeader("Content-Type", "text/html; charset=utf-8");
  const icon = encodeURIComponent(`<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 16 16'><rect width='16' height='16' rx='4' fill='${page[1]}'/></svg>`);
  response.end(`<!doctype html><title>${page[0]}</title><link rel=icon href="data:image/svg+xml,${icon}"><body style="margin:28px;font:19px sans-serif"><h1 style="color:${page[1]}">${page[0]}</h1>`);
});
await new Promise((done) => server.listen(47321, "127.0.0.1", done));
const say = (text) => console.log(`ROW ${side} | ${text}`);
const run = (command, ...a) => spawnSync(command, a.map(String), { encoding: "utf8", timeout: 20_000 });
const flags = ["--no-onboarding", "--ozone-platform=x11", "--password-store=basic", "--no-sandbox"];
const apps = {};
const start = (name) => {
  const fd = openSync(path.join(out, `${side}-${name}.log`), "w");
  const child = spawn(exe, flags, { env: { ...process.env, ARDIA_DATA_DIR: path.join(root, name), ARDIA_LOG: "info" }, stdio: ["ignore", fd, fd] });
  apps[name] = { child, over: null };
  child.on("exit", (code, signal) => { apps[name].over = code ?? signal; });
};
const family = (pid) => [pid, ...run("pgrep", "-P", pid).stdout.split("\n").filter(Boolean).flatMap((p) => family(p))];
const window = async (name) => {
  for (const end = Date.now() + 60_000; Date.now() < end; await sleep(300)) {
    if (apps[name].over !== null) throw new Error(`${name} ended: ${apps[name].over}`);
    for (const pid of family(apps[name].child.pid)) {
      for (const id of run("xdotool", "search", "--onlyvisible", "--pid", pid).stdout.split("\n").filter(Boolean)) {
        const size = run("xdotool", "getwindowgeometry", "--shell", id).stdout;
        if (Number(/WIDTH=(\d+)/.exec(size)?.[1]) > 300) return id;
      }
    }
  }
  throw new Error(`no window of ${name}`);
};
const place = async (name, x, y) => { const id = await window(name); run("xdotool", "windowsize", id, 560, 400); run("xdotool", "windowmove", id, x, y); return id; };
const pins = (name) => {
  const s = JSON.parse(readFileSync(path.join(root, name, "session.json"), "utf8"));
  const tabs = Object.fromEntries(Object.values(s.tabs).map((t) => [t.id, t]));
  const groups = Object.values(s.groups).filter((g) => g.pinned);
  const title = (t) => new URL(t.pinnedUrl ?? t.url).pathname.slice(1);
  const rows = Object.values(tabs).filter((t) => t.pin).map(title);
  return [...rows, ...groups.map((g) => `${g.name}[${g.tabIds.map((id) => title(tabs[id])).join(" ")}]`)].sort().join(", ");
};
const shoot = (name) => run("import", "-window", "root", path.join(out, `${side}-${name}.png`));
let bad = 0;
try {
  start("A"); await place("A", 10, 10); start("B"); await place("B", 10, 470); await sleep(9_000);
  say(`A and B before C joins: ${pins("A")} | ${pins("B")}`); shoot("before-c");
  if (!/mail/.test(pins("A"))) throw new Error("NOT REACHED: no Mail on A at the start");
  const camera = spawn("ffmpeg", ["-v", "error", "-y", "-f", "x11grab", "-draw_mouse", "1", "-framerate", "60", "-video_size", "1160x420", "-i", `${process.env.DISPLAY}+0,0`, "-c:v", "libx264", "-preset", "ultrafast", "-crf", "16", path.join(out, `${side}.mp4`)], { stdio: ["pipe", "inherit", "inherit"] });
  const zero = Date.now(); const ended = new Promise((done) => camera.on("exit", done));
  await sleep(5_000); start("C"); const c = await place("C", 585, 10);
  const wanted = side === "after" ? /^calendar, mail, Team|^Team\[docs\], calendar, mail/ : /^calendar, Team|^Team\[docs\], calendar$/;
  let there = false;
  for (const end = Date.now() + 90_000; Date.now() < end && !there; await sleep(500)) there = ["A", "B", "C"].every((n) => wanted.test(pins(n)));
  writeFileSync(path.join(out, `${side}.at`), String((Date.now() - zero) / 1000));
  const press = async (y) => {
    run("xdotool", "mousemove", 657, y); await sleep(700); run("xdotool", "click", 1); await sleep(3_500);
    return run("xdotool", "getwindowname", c).stdout.trim();
  };
  await sleep(3_500);
  const opened = [await press(102)];
  if (side === "after") opened.push(await press(139));
  else await sleep(4_200);
  say(`clicked on C's pins from the top, they opened: ${opened.join(", ")}`);
  if (opened.join() !== (side === "after" ? "Calendar,Mail" : "Calendar")) bad = 1;
  await sleep(1_500); camera.stdin.write("q"); await ended; shoot("end");
  say(`A: ${pins("A")}`); say(`B: ${pins("B")}`); say(`C: ${pins("C")}`); say(`as expected ${there} after ${(Date.now() - zero) / 1000}s`);
  if (!there) bad = 1;
} catch (error) { bad = 1; console.log(`FATAL ${side} | ${error.message}`); shoot("failed"); }
for (const { child } of Object.values(apps)) child.kill("SIGTERM");
await sleep(2_500);
for (const { child, over } of Object.values(apps)) if (over === null) child.kill("SIGKILL");
server.close(); process.exit(bad);
