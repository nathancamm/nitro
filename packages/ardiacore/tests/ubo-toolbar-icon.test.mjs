import assert from "node:assert/strict";
import { after, test } from "node:test";

import { OfflineError, patchedUblock } from "../../../scripts/lib/ublock-pinned.mjs";

const built = await patchedUblock(new URL("../scripts/ubo.sh", import.meta.url)).catch((error) => {
  if (error instanceof OfflineError) return { missing: error.message };
  throw error;
});
after(() => built.remove?.());

const ORIGIN = "chrome-extension://blockjmkbacgjkknlgpkjjiijinjdanf/";
const ICONS = { 16: `${ORIGIN}img/icon_16.png`, 32: `${ORIGIN}img/icon_32.png` };

test("a page visit reuses the toolbar pictures instead of loading them again", { skip: built.missing ?? false }, async () => {
  const loaded = [];
  const shown = [];
  const quiet = async () => {};
  Object.assign(globalThis, {
    vAPI: {},
    chrome: {
      browserAction: { setTitle: quiet, setBadgeText: quiet, setBadgeTextColor: quiet, setBadgeBackgroundColor: quiet, setIcon: async (details) => shown.push(details), onClicked: { addListener() {} } },
      runtime: { getURL: (path) => ORIGIN + path, getManifest: () => ({ browser_action: { default_title: "uBlock Origin", default_icon: ICONS } }) },
    },
    fetch: async (url) => {
      loaded.push(url);
      return { blob: async () => url };
    },
    createImageBitmap: async (url) => ({ url, width: 16, height: 16, close() {} }),
    OffscreenCanvas: class {
      getContext(_, { willReadFrequently }) {
        assert.equal(willReadFrequently, true);
        let picture;
        return { drawImage: (bitmap) => { picture = bitmap.url; }, getImageData: () => ({ picture }) };
      }
    },
  });
  await import(new URL("js/vapi-toolbar.js", built.ext).href);
  await new Promise((done) => setImmediate(done));
  shown.length = 0;
  for (const tab of [1, 2, 3]) await vAPI.setIcon(tab, { parts: 0b0001, state: 1, badge: "" });
  await vAPI.setIcon(4, { parts: 0b0001, state: 0, badge: "" });

  const pictures = (suffix) => ({ 16: { picture: `${ORIGIN}img/icon_16${suffix}.png` }, 32: { picture: `${ORIGIN}img/icon_32${suffix}.png` } });
  assert.deepEqual(shown, [1, 2, 3].map((tabId) => ({ tabId, imageData: pictures("") })).concat({ tabId: 4, imageData: pictures("-off") }));
  assert.equal(loaded.length, 4);
});
