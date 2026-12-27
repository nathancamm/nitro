const S = "http://127.0.0.1:8931";
const all = async () => (await chrome.windows.getAll({ populate: true })).map((w) => w.tabs.map((t) => (/\/([a-z]+)/.exec(t.url.slice(8)) ?? [])[1] ?? "other"));
setInterval(async () => {
  let c;
  try { c = await (await fetch(S + "/cmd")).json(); } catch { return; }
  if (!c.do) return;
  const said = { n: c.n }, began = Date.now();
  try {
    const held = c.tab && (await chrome.windows.getAll({ populate: true })).find((w) => w.tabs.some((t) => t.url.endsWith("/" + c.tab)));
    if (c.do === "create") await chrome.windows.create({ url: c.tabs.map((t) => S + "/" + t), focused: true });
    if (c.do === "remove") await chrome.windows.remove(held.id);
    if (c.do === "removeTab") await chrome.tabs.remove(held.tabs.find((t) => t.url.endsWith("/" + c.tab)).id);
    said.answer = "ok";
  } catch (e) { said.answer = "error: " + e.message; }
  said.ms = Date.now() - began;
  said.windows = await all();
  await fetch(S + "/said", { method: "POST", body: JSON.stringify(said) });
}, 300);
