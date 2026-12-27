const AT = "http://127.0.0.1:8765";
const tell = (body) => fetch(`${AT}/tell`, { method: "POST", body: JSON.stringify(body) });
const wait = (ms) => new Promise((done) => setTimeout(done, ms));
const bounds = ({ left, top, width, height, type, state }) => ({ left, top, width, height, type, state });
const CASES = [
  ["nothing asked", {}],
  ["nothing asked, again", {}],
  ["asked", { left: 300, top: 200, width: 900, height: 700 }],
  ["asked, all of it on the screen", { left: 200, top: 120, width: 640, height: 520 }],
  ["popup, asked", { left: 300, top: 200, width: 900, height: 700, type: "popup" }],
  ["only a size", { width: 800, height: 600 }],
  ["only a place", { left: 120, top: 90 }],
  ["too small", { left: 200, top: 150, width: 420, height: 360 }],
  ["partly off the left edge", { left: -100, top: 160, width: 900, height: 600 }],
  ["partly off the bottom", { left: 500, top: 700, width: 700, height: 600 }],
  ["off every screen", { left: 9000, top: 9000, width: 600, height: 500 }],
];
async function run() {
  await wait(2500);
  await tell({ start: (await chrome.windows.getAll()).map(bounds) });
  for (const [name, asked] of CASES) {
    try {
      const made = await chrome.windows.create({ url: `${AT}/page?${encodeURIComponent(name)}`, ...asked });
      await wait(3000);
      const now = bounds(await chrome.windows.get(made.id));
      await tell({ name, asked, answered: bounds(made), now });
      if (name === "asked") {
        const again = await chrome.windows.create({ url: `${AT}/page?again`, left: now.left, top: now.top, width: now.width, height: now.height });
        await wait(3000);
        await tell({ name: "that window's bounds again", asked: now, answered: bounds(again), now: bounds(await chrome.windows.get(again.id)) });
        await chrome.windows.remove(again.id);
      }
      await chrome.windows.remove(made.id);
      await wait(800);
    } catch (error) { await tell({ name, asked, error: String(error.message ?? error) }); }
  }
  await tell({ done: true });
}
let started = false;
const once = () => { if (!started) { started = true; run().catch((error) => tell({ done: true, error: String(error) })); } };
chrome.runtime.onInstalled.addListener(once); chrome.runtime.onStartup.addListener(once); setInterval(() => chrome.runtime.getPlatformInfo(), 15000); once();
