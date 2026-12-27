const AT = "http://127.0.0.1:8765";
const tell = (body) => fetch(`${AT}/tell`, { method: "POST", body: JSON.stringify(body) });
const wait = (ms) => new Promise((done) => setTimeout(done, ms));
const bounds = ({ left, top, width, height, type, state }) => ({ left, top, width, height, type, state });
const CASES = [
  ["asked for 640 x 520 at 200, 120", { left: 200, top: 120, width: 640, height: 520 }],
  ["asked for 560 x 420 at 40, 60", { left: 40, top: 60, width: 560, height: 420 }],
  ["asked for 800 x 600", { width: 800, height: 600 }],
];
async function run() {
  await wait(2500);
  await tell({ start: (await chrome.windows.getAll()).map(bounds) });
  await wait(4000);
  for (const [name, asked] of CASES) {
    try {
      const made = await chrome.windows.create({ url: `${AT}/page?${encodeURIComponent(name)}`, ...asked });
      await wait(3000);
      const now = bounds(await chrome.windows.get(made.id));
      await tell({ name, asked, answered: bounds(made), now });
      if (name === "never") {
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
