import { readFileSync } from "node:fs";
import { registerHooks } from "node:module";
import { Worker as Thread } from "node:worker_threads";

const ENV = ["chromium", "ipaddress", "native_css_has", "ublock", "webext"];

const THREAD = `
const { readFileSync } = require("node:fs");
const { registerHooks } = require("node:module");
const { parentPort, workerData } = require("node:worker_threads");
const packaged = (path) => new URL(path.replace(/^[/]/, ""), workerData);
registerHooks({ resolve: (name, context, next) => next(name.startsWith("/js/") ? packaged(name).href : name, context) });
globalThis.self = globalThis;
globalThis.fetch = async (path) => new Response(readFileSync(packaged(path)));
globalThis.postMessage = (message) => parentPort.postMessage(message);
import(packaged("js/ardia-engine-worker.js").href).then(() => parentPort.on("message", (data) => self.onmessage({ data })));
`;

export const inert = (known = {}) =>
  new Proxy(function () {}, {
    get: (_, key) => (Object.hasOwn(known, key) ? known[key] : key === "then" ? undefined : key === Symbol.toPrimitive ? () => "" : inert()),
    apply: () => inert(),
    construct: () => inert(),
  });

export function standInForThePage(ext, { browser = {}, vAPI = {} } = {}) {
  const packaged = (path) => new URL(path.replace(/^\//, ""), ext);
  registerHooks({ resolve: (name, context, next) => next(name.startsWith("/js/") ? packaged(name).href : name, context) });
  Object.assign(globalThis, {
    self: globalThis,
    window: globalThis,
    Element: class {},
    XPathResult: {},
    BroadcastChannel: class {
      postMessage() {}
    },
    chrome: inert(),
    browser: inert({ webRequest: {}, ...browser }),
    document: inert({ title: "uBlock Origin Background Page" }),
    fetch: async (path) => new Response(readFileSync(packaged(path))),
    scheduler: { postTask: (run) => new Promise((done) => setImmediate(() => done(run()))) },
    vAPI: inert({ localStorage: { getItem: () => null, setItem() {} }, webextFlavor: { env: ENV, soup: new Set(ENV) }, ...vAPI }),
    Worker: class {
      constructor() {
        this.thread = new Thread(THREAD, { eval: true, workerData: ext.href });
        this.thread.on("message", (data) => this.onmessage({ data }));
        this.thread.on("error", (error) => this.onerror(error));
      }
      postMessage(message) {
        this.thread.postMessage(message);
      }
      terminate() {
        void this.thread.terminate();
      }
    },
  });
  return packaged;
}
