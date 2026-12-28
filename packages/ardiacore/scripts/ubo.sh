#!/usr/bin/env bash
set -euo pipefail

vendor="$(cd "$(dirname "$0")/.." && pwd)/vendor"

UBO_REPO="imputnet/uBlock"
UBO_VERSION="1.78.2"
UBO_ASSET_ID="934592324"
UBO_SHA256="c6a2b7f3ec9fdf2646e3777f4e9a798ef554fdeba351e8314bc614fefa3d40c7"
UBO_KEY="MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAyqQYDhKkM6NlQjOgb11DpHQHsqvK4IMPDIDhvmR47JDGOrf/UyI6+wmx9MfMuqzUBFigip+57UUr+mWoWtI4eNga1zKb8wEphTDmm0Oo0NHInSlN5t8FmUEPjJ0WVf+CiwA3ucf32OAe+1akOLtMAgHqe4jax7k/b69miKDz3gvi7lEPmP+H4XDoQ3dOSgEHyjyP4Nf7QgPPrvK2zkB+8q17T0w2bTApETDDkr45K563pxBqb7i9JmYPP+sXQEB8qDevA5BlPAYBAINFZPOO+SOPpMUguOSA/eb1mjNcfLMGwJs1Zn5ejxqT3RgceqjrN86AgpQvCVeqFtcal/LZFwIDAQAB"
UBO_PATCH="60"
ubo="$vendor/ubo"
stamp="$UBO_VERSION-$UBO_PATCH"
py="$(command -v python3 || command -v python)"
contents() {
  "$py" -I - "$1" <<'PY'
import hashlib, os, sys
root = sys.argv[1]
total = hashlib.sha256()
def stop(problem):
    raise problem
files = []
for folder, folders, names in os.walk(root, onerror=stop):
    if folder == root and "ardia-seed" in folders:
        folders.remove("ardia-seed")
    for name in names + [name for name in folders if os.path.islink(os.path.join(folder, name))]:
        path = os.path.join(folder, name)
        if os.path.islink(path):
            sys.exit(f"ubo.sh: {path} is a link")
        files.append((os.path.relpath(path, root).replace(os.sep, "/").encode(), path))
for name, path in sorted(files):
    with open(path, "rb") as handle:
        held = hashlib.sha256(handle.read()).hexdigest()
    total.update(b"%d %s %s\n" % (len(name), name, held.encode()))
print(total.hexdigest())
PY
}
installed() {
  local held
  [ -f "$ubo/.version" ] && [ -d "$ubo/ext" ] || return 1
  held="$(contents "$ubo/ext")" || return 1
  [ "$(cat "$ubo/.version")" = "$stamp $held" ]
}
if ! installed && [ -z "${UBO_LOCKED:-}" ]; then
  mkdir -p "$ubo"
  UBO_LOCKED=1 exec lockf -k -t 600 "$ubo/.lock" "$0"
fi
if ! installed; then
  mkdir -p "$ubo"
  zip="$ubo/uBlock0_$UBO_VERSION.chromium.zip"
  archive="$zip"
  if [ ! -f "$zip" ]; then
    url="https://github.com/$UBO_REPO/releases/download/$UBO_VERSION/uBlock0_$UBO_VERSION.chromium.zip"
    echo "Downloading $url"
    archive="$zip.part"
    trap 'rm -f "$zip.part"' EXIT
    download=(curl -fL --connect-timeout 15 --max-time 300 --speed-limit 1024 --speed-time 30 --retry 3 -o "$archive")
    if ! status="$("${download[@]}" -w '%{http_code}' "$url")"; then
      [ "$status" = 403 ] || exit 1
      "${download[@]}" -H 'Accept: application/octet-stream' "https://api.github.com/repos/$UBO_REPO/releases/assets/$UBO_ASSET_ID"
    fi
  fi
  if command -v sha256sum >/dev/null 2>&1; then
    echo "$UBO_SHA256  $archive" | sha256sum -c -
  else
    echo "$UBO_SHA256  $archive" | shasum -a 256 -c -
  fi
  if [ "$archive" != "$zip" ]; then
    mv "$archive" "$zip"
    trap - EXIT
  fi
  rm -rf "$ubo/unzip" "$ubo/ext.new" "$ubo/ext.old"
  if command -v unzip >/dev/null 2>&1; then
    unzip -q "$zip" -d "$ubo/unzip"
  else
    "$py" -I -m zipfile -e "$zip" "$ubo/unzip"
  fi
  mv "$ubo/unzip/uBlock0.chromium" "$ubo/ext.new"
  rm -rf "$ubo/unzip"
  "$py" -I - "$ubo/ext.new" "$UBO_KEY" "$UBO_PATCH" <<'PY'
import json, os, sys
ext, key, level = sys.argv[1], sys.argv[2], sys.argv[3]
path = os.path.join(ext, "manifest.json")
with open(path, encoding="utf-8") as handle:
    manifest = json.load(handle)
manifest["key"] = key
manifest["version_name"] = manifest["version"]
manifest["version"] = f"{manifest['version']}.{level}"
manifest["incognito"] = "spanning"
web = ["http://*/*", "https://*/*", "ws://*/*", "wss://*/*"]
if manifest["permissions"].count("<all_urls>") != 1:
    sys.exit("ubo.sh: manifest.json no longer asks for <all_urls>")
manifest["permissions"] = [p for p in manifest["permissions"] if p != "<all_urls>"] + web
scripts = manifest["content_scripts"]
kept = [entry for entry in scripts if entry["js"] not in (["/js/scriptlets/subscriber.js"], ["/js/scriptlets/updater.js"])]
if len(kept) != len(scripts) - 2:
    sys.exit("ubo.sh: manifest.json no longer has the subscriber and updater content scripts")
manifest["content_scripts"] = kept
storage = manifest.get("storage")
if not isinstance(storage, dict) or "managed_schema" not in storage:
    sys.exit("ubo.sh: manifest.json no longer declares storage.managed_schema")
del storage["managed_schema"]
if not storage:
    del manifest["storage"]
with open(path, "w", encoding="utf-8", newline="\n") as handle:
    json.dump(manifest, handle, indent=2)
assets_path = os.path.join(ext, "assets/assets.json")
with open(assets_path, encoding="utf-8") as handle:
    assets_registry = json.load(handle)
for key, entry in assets_registry.items():
    if not isinstance(entry, dict):
        continue
    if "^cdnURLs" in entry:
        cdn_urls = entry.pop("^cdnURLs")
        entry["cdnURLs"] = cdn_urls
        urls = entry.get("contentURL", [])
        if isinstance(urls, str):
            urls = [urls]
        if cdn_urls and not any(isinstance(u, str) and u.startswith(("http://", "https://")) for u in urls):
            entry["contentURL"] = [cdn_urls[0], *urls]
    if "^patchURLs" in entry:
        entry["patchURLs"] = entry.pop("^patchURLs")
    if entry.get("parent") == "Helium filters":
        entry["parent"] = "Built-in filters"
    if isinstance(entry.get("title"), str) and entry["title"].startswith("Helium filters"):
        entry["title"] = entry["title"].replace("Helium filters", "Built-in filters", 1)
for key, remote in (
    ("adguard-generic", ["https://filters.adtidy.org/extension/ublock/filters/2_without_easylist.txt"]),
    ("adguard-cookies", ["https://filters.adtidy.org/extension/ublock/filters/18.txt"]),
):
    if key in assets_registry and not assets_registry[key].get("contentURL"):
        assets_registry[key]["contentURL"] = remote
for key, remote in (
    ("plowe-0", "https://pgl.yoyo.org/adservers/serverlist.php?hostformat=hosts&showintro=1&mimetype=plaintext"),
    ("public_suffix_list.dat", "https://publicsuffix.org/list/public_suffix_list.dat"),
):
    if key in assets_registry:
        urls = assets_registry[key].get("contentURL", [])
        if isinstance(urls, str):
            urls = [urls]
        if remote not in urls:
            assets_registry[key]["contentURL"] = [remote, *urls]
for key in (
    "adguard-generic",
    "adguard-cookies",
    "adguard-spyware-url",
    "easylist-newsletters",
    "easylist-notifications",
    "fanboy-cookiemonster",
    "ublock-annoyances",
    "ublock-cookies-easylist",
):
    if key in assets_registry:
        assets_registry[key]["off"] = True
with open(assets_path, "w", encoding="utf-8", newline="\n") as handle:
    json.dump(assets_registry, handle, indent=2, ensure_ascii=False)
    handle.write("\n")
def patch(rel, old, new):
    path = os.path.join(ext, rel)
    with open(path, encoding="utf-8") as handle:
        source = handle.read()
    if source.count(old) != 1:
        sys.exit(f"ubo.sh: {rel} no longer has exactly one {old.strip().splitlines()[0]!r}")
    with open(path, "w", encoding="utf-8", newline="\n") as handle:
        handle.write(source.replace(old, new))
patch("js/cachestorage.js",
      "        select(api) {",
      """        async seedFilteringEngines(storage) {
            const engines = {};
            const keys = [ 'Main', 'ExtFilteringEngine', 'NetFilteringEngine' ]
                .map(name => 'cache/selfie/staticArdia2' + name);
            const [ saved, ...decoded ] = await Promise.allSettled([
                extensionStorage.set(storage),
                ...keys.map(key => {
                    engines[key] = storage[key];
                    return decompress(engines, key);
                }),
            ]);
            if ( saved.status === 'rejected' ) { throw saved.reason; }
            if ( decoded.some(result => result.status === 'rejected') ) { return; }
            if ( keys.every(key => engines[key] instanceof Object) ) {
                await idbStorage.set(engines);
            }
        },

        select(api) {""")
patch("js/cachestorage.js",
      """            const results = await Promise.all([
                cacheAPIs[fastCache].keys(regex),
                extensionStorage.get(null).catch(( ) => {}),
            ]);
            const keys = new Set(results[0]);
            const bin = results[1] || {};
            for ( const key of Object.keys(bin) ) {""",
      """            const localKeys = () => extensionStorage.get(null).then(Object.keys);
            const local = globalThis.chrome?.storage?.local;
            const results = await Promise.all([
                cacheAPIs[fastCache].keys(regex),
                (typeof local?.getKeys === 'function'
                    ? local.getKeys().catch(localKeys)
                    : localKeys()).catch(() => []),
            ]);
            const keys = new Set(results[0]);
            for ( const key of results[1] ) {""")
patch("js/cachestorage.js",
      """            const req = table.openCursor();
            req.onsuccess = ev => {
                const cursor = ev.target && ev.target.result;
                if ( !cursor ) { return; }
                if ( regex && regex.test(cursor.key) === false ) { return; }
                keys.push(cursor.key);
                cursor.continue();""",
      """            const req = table.openKeyCursor();
            req.onsuccess = ev => {
                const cursor = ev.target && ev.target.result;
                if ( !cursor ) { return; }
                if ( !regex || regex.test(cursor.key) ) { keys.push(cursor.key); }
                cursor.continue();""")
patch("js/static-net-filtering.js",
      """    const newLen = roundToFilterDataPageSize(len);""",
      """    const extra = Math.min($filterData.length >>> 1, FILTER_DATA_PAGE_SIZE * 16);
    const capacity = len + extra < 0x7fff0000 ? Math.max(len, $filterData.length + extra) : len;
    const newLen = roundToFilterDataPageSize(capacity);""")
patch("js/about.js",
      "    dom.text('#aboutNameVer', `${appData.name} ${appData.version} (Helium)`);\n",
      "    dom.text('#aboutNameVer', appData.name + ' ' + appData.version);\n")
patch("js/background.js", "prefetchingDisabled: true,", "prefetchingDisabled: false,")
patch("js/background.js", "    noDashboard: false,", "    noDashboard: true,")
patch("js/background.js", "    autoUpdateDelayAfterLaunch: 37,", "    autoUpdateDelayAfterLaunch: 600,")
patch("js/background.js", "    selfieDelayInSeconds: 53,", "    selfieDelayInSeconds: 3,")
patch("js/background.js", "    showIconBadge: true,", "    showIconBadge: false,")
patch("js/background.js", "    contextMenuEnabled: true,", "    contextMenuEnabled: false,")
patch("js/contextmenu.js", "    newBits |= SUBSCRIBE_TO_LIST_BIT;\n", "")
patch("js/contextmenu.js",
      "const VIEW_SOURCE_BIT            = 0b10000;\n",
      "const VIEW_SOURCE_BIT            = 0b10000;\n"
      "const ARDIA_HIDE_ELEMENT_BIT     = 0b100000;\n")
patch("js/contextmenu.js",
      "const onEntryClicked = function(details, tab) {\n",
      "chrome.webNavigation.onBeforeNavigate.addListener(({ tabId, frameId }) => {\n"
      "    if ( frameId === 0 && µb.ardiaHideElementFrameClick?.tabId === tabId ) {\n"
      "        µb.ardiaHideElementFrameClick = null;\n"
      "    }\n"
      "});\n"
      "\n"
      "const onEntryClicked = function(details, tab) {\n"
      "    if ( details.menuItemId === 'ardia-hideElement' ) {\n"
      "        if ( tab === undefined || /^https?:\\/\\//.test(tab.url) === false ) { return; }\n"
      "        µb.ardiaHideElementFrameClick = { tabId: tab.id, pageUrl: tab.url, frameId: details.frameId, at: Date.now() };\n"
      "        return;\n"
      "    }\n")
patch("js/contextmenu.js",
      "const menuEntries = {\n",
      "const menuEntries = {\n"
      "    ardiaHideElement: {\n"
      "        id: 'ardia-hideElement',\n"
      "        title: 'Hide Element\u2026',\n"
      "        contexts: [ 'all' ],\n"
      "        documentUrlPatterns: [ 'http://*/*', 'https://*/*' ],\n"
      "    },\n")
patch("js/contextmenu.js",
      "    if ( newBits === currentBits ) { return; }\n"
      "    currentBits = newBits;\n"
      "    const usedEntries = [];\n",
      "    newBits |= ARDIA_HIDE_ELEMENT_BIT;\n"
      "    if ( newBits === currentBits ) { return; }\n"
      "    currentBits = newBits;\n"
      "    const usedEntries = [ menuEntries.ardiaHideElement ];\n")
patch("js/vapi-background.js",
      "        let version = manifest.version_name || manifest.version;\n",
      "        let version = manifest.version;\n")
patch("js/start.js",
      "    redirectEngine.invalidateResourcesSelfie(io);\n}\n",
      "    redirectEngine.invalidateResourcesSelfie(io);\n"
      "    µb.ardiaRecompileUserFilters = true;\n"
      "    if ( lastVersionInt < vAPI.app.intFromVersion('1.77.4b45') ) { µb.compiledFormatChanged = true; }\n"
      "    µb.selfieManager.destroy();\n"
      "}\n")
patch("js/start.js",
      "    // Since built-in resources may have changed since last version, we\n"
      "    // force a reload of all resources.\n",
      "    if ( lastVersionInt === 0 ) {\n"
      "        vAPI.net.unsuspend({ discard: true, clear: false });\n"
      "        return;\n"
      "    }\n"
      "\n"
      "    // Since built-in resources may have changed since last version, we\n"
      "    // force a reload of all resources.\n")
patch("js/vapi-background.js",
      "    if ( webext.storage.managed instanceof Object === false ) {\n        return {",
      "    if ( true ) {\n        return {")
patch("js/vapi-background.js",
      "            callback(response);\n"
      "        }).catch(( ) => {\n"
      "            callback();\n"
      "        });\n"
      "        return true;\n",
      "            callback(response ?? null);\n"
      "        }).catch(reason => {\n"
      "            ubolog(reason);\n"
      "            callback({ ardiaFailed: true });\n"
      "        });\n"
      "        return true;\n")
patch("js/vapi-toolbar.js",
      "// parts: bit 0 = icon\n",
      r"""const drawnIcons = icons.map(path => ({ path }));

const drawIcons = async ( ) => {
    for ( const [ state, paths ] of icons.entries() ) {
        const imageData = {};
        for ( const [ size, path ] of Object.entries(paths) ) {
            const response = await fetch(runtime.getURL(path));
            const bitmap = await createImageBitmap(await response.blob());
            const canvas = new OffscreenCanvas(bitmap.width, bitmap.height);
            const context = canvas.getContext('2d', { willReadFrequently: true });
            context.drawImage(bitmap, 0, 0);
            bitmap.close();
            imageData[size] = context.getImageData(0, 0, canvas.width, canvas.height);
        }
        drawnIcons[state] = { imageData };
    }
};

drawIcons().catch(( ) => { });

// parts: bit 0 = icon
""")
patch("js/vapi-toolbar.js",
      "        safeAction.setIcon({ tabId, path: icons[state] });\n",
      "        safeAction.setIcon({ tabId, ...drawnIcons[state] });\n")
patch("js/vapi-client.js",
      "                resolve(response);\n",
      "                resolve(response?.ardiaFailed === true ? undefined : response);\n")
patch("js/vapi-contexts.js",
      "        injectDeclarativeContentScripts(tab.id);\n",
      "        injectDeclarativeContentScripts(tab.id);\n"
      "        for ( const listener of listeners ) {\n"
      "            listener('ardia-tab-open', { tabId: tab.id, url: tab.url });\n"
      "        }\n")
patch("js/vapi-scripting.js",
      "/******************************************************************************/\n"
      "\n"
      "export async function start(fn) {\n",
      "function ardiaInjectOpenTab({ tabId, url }) {\n"
      "    const code = registerContentScript(url)?.code;\n"
      "    if ( Boolean(code) === false ) { return; }\n"
      "    webext.tabs.executeScript(tabId, {\n"
      "        allFrames: true,\n"
      "        matchAboutBlank: true,\n"
      "        runAt: 'document_start',\n"
      "        code,\n"
      "    });\n"
      "}\n"
      "\n"
      "/******************************************************************************/\n"
      "\n"
      "export async function start(fn) {\n")
patch("js/vapi-scripting.js",
      "        if ( type !== 'frame-committed' ) { return; }\n",
      "        if ( type === 'ardia-tab-open' ) { ardiaInjectOpenTab(details); }\n"
      "        if ( type !== 'frame-committed' ) { return; }\n")
patch("js/start.js",
      "        if ( lastVersionInt === 0 && vAPI.webextFlavor.soup.has('chromium') ) {\n"
      "            vAPI.app.restart();\n"
      "            return;\n"
      "        }\n",
      "")
patch("js/start.js",
      "        let needEmergencyUpdate = false;\n"
      "        const entries = await io.getUpdateAges({\n"
      "            filters: µb.selectedFilterLists,\n"
      "            internal: [ '*' ],\n"
      "        });\n"
      "        for ( const entry of entries ) {\n"
      "            if ( entry.ageNormalized < 2 ) { continue; }\n"
      "            needEmergencyUpdate = true;\n"
      "            break;\n"
      "        }\n"
      "        const updateDelay = needEmergencyUpdate\n"
      "            ? 2000\n"
      "            : µb.hiddenSettings.autoUpdateDelayAfterLaunch * 1000;\n"
      "        µb.scheduleAssetUpdater({\n"
      "            auto: true,\n"
      "            updateDelay,\n"
      "            fetchDelay: needEmergencyUpdate ? 1000 : undefined\n"
      "        });\n",
      "        µb.scheduleAssetUpdater({\n"
      "            auto: true,\n"
      "            updateDelay: µb.hiddenSettings.autoUpdateDelayAfterLaunch * 1000,\n"
      "        });\n")
patch("js/start.js",
      "            µb.scheduleAssetUpdater({ auto: true, updateDelay: 2000, fetchDelay : 1000 });\n",
      "            µb.scheduleAssetUpdater({ auto: true, updateDelay: µb.hiddenSettings.autoUpdateDelayAfterLaunch * 1000 });\n")
patch("js/storage.js",
      "        this.badLists.size === 0 ? io.get('ublock-badlists') : false,\n",
      "        this.badLists.size === 0 ? io.get('ublock-badlists', { favorLocal: true }) : false,\n")
patch("js/diff-updater.js",
      "const resolveURL = (path, url) => {\n",
      "const ardiaPatchAllowed = (patchPath, base, patchURL) => {\n"
      "    if ( typeof patchPath !== 'string' || /^(?:[a-z][a-z0-9+.-]*:|[\\\\/])/i.test(patchPath) ) { return false; }\n"
      "    let baseURL;\n"
      "    try { baseURL = new URL(base); } catch { return false; }\n"
      "    if ( patchURL.origin !== baseURL.origin ) { return false; }\n"
      "    const directory = baseURL.pathname.slice(0, baseURL.pathname.lastIndexOf('/') + 1);\n"
      "    const parent = directory.slice(0, directory.slice(0, -1).lastIndexOf('/') + 1) || '/';\n"
      "    return patchURL.pathname.startsWith(parent);\n"
      "};\n"
      "\n"
      "const resolveURL = (path, url) => {\n")
patch("js/diff-updater.js",
      "    const canonicalPatchURL = resolveURL(patchPath, patchURLs?.[0] || cdnURLs[0]);\n"
      "    if ( Boolean(canonicalPatchURL) === false ) { return; }\n"
      "    return canonicalPatchURL.href.replace(/#.*$/, '');\n",
      "    if ( typeof assetDetails.assetKey !== 'string' ) { return; }\n"
      "    const ardiaPatchTargets = [];\n"
      "    for ( const base of patchURLs || cdnURLs ) {\n"
      "        const patchURL = resolveURL(patchPath, base);\n"
      "        if ( patchURL === undefined ) { continue; }\n"
      "        if ( ardiaPatchAllowed(patchPath, base, patchURL) === false ) { continue; }\n"
      "        ardiaPatchTargets.push(patchURL.href.replace(/#.*$/, ''));\n"
      "    }\n"
      "    if ( ardiaPatchTargets.length === 0 ) { return; }\n"
      "    return [ assetDetails.assetKey, ...ardiaPatchTargets ].join('\\n');\n")
patch("js/diff-updater.js",
      "    return canonicalPatchURL && patches.has(canonicalPatchURL);\n",
      "    return Boolean(canonicalPatchURL) && patches.has(canonicalPatchURL);\n")
patch("js/diff-updater.js",
      "        const patchURL = resolveURL(patchPath, cdnURL);\n"
      "        if ( patchURL === undefined ) { continue; }\n",
      "        const patchURL = resolveURL(patchPath, cdnURL);\n"
      "        if ( patchURL === undefined ) { continue; }\n"
      "        if ( ardiaPatchAllowed(patchPath, cdnURL, patchURL) === false ) { continue; }\n")
patch("js/diff-updater.js",
      "        const response = await fetch(patchURL).catch(reason => {\n"
      "            console.error(reason, patchURL);\n"
      "        });\n"
      "        if ( response === undefined ) { continue; }\n"
      "        if ( response.status === 404 ) { break; }\n"
      "        if ( response.ok !== true ) { continue; }\n"
      "        const patchText = await response.text();\n",
      "        const controller = new AbortController();\n"
      "        const deadline = setTimeout(( ) => { controller.abort(); }, 30000);\n"
      "        const stop = ( ) => { clearTimeout(deadline); controller.abort(); };\n"
      "        const response = await fetch(patchURL, { signal: controller.signal, redirect: 'error' }).catch(reason => {\n"
      "            console.error(reason, patchURL);\n"
      "        });\n"
      "        const sameOrigin = response !== undefined && typeof response.url === 'string' &&\n"
      "            response.url.startsWith(patchURL.origin + '/');\n"
      "        if ( response === undefined || sameOrigin === false ) { stop(); continue; }\n"
      "        if ( response.status === 404 ) { stop(); break; }\n"
      "        if ( response.ok !== true ) { stop(); continue; }\n"
      "        const patchText = await response.text().catch(( ) => undefined);\n"
      "        clearTimeout(deadline);\n"
      "        if ( patchText === undefined ) { continue; }\n")
patch("js/storage.js",
      "            const match = /^[a-z]+/.exec(i18n.getUILanguage());\n"
      "            if ( match !== null ) {\n"
      "                re = new RegExp('\\\\b' + match[0] + '\\\\b');",
      "            const langs = new Set([ i18n.getUILanguage(), ...(self.navigator.languages || []) ]\n"
      "                .map(lang => (/^[a-z]+/.exec(lang) || [])[0]).filter(Boolean));\n"
      "            if ( langs.size !== 0 ) {\n"
      "                re = new RegExp('\\\\b(?:' + Array.from(langs).join('|') + ')\\\\b');")
patch("js/background.js", "        compiledMagic: 72,", "        compiledMagic: 175,")
patch("js/background.js", "        selfieMagic: 72,", "        selfieMagic: 175,")
for engine in ("Main", "ExtFilteringEngine", "NetFilteringEngine"):
    for call in ("toCache", "fromCache"):
        patch("js/storage.js", f"io.{call}('selfie/static{engine}'", f"io.{call}('selfie/staticArdia2{engine}'")
patch("js/storage.js",
      "            r = await Promise.all([\n"
      "                loadMain(),\n",
      "            if ( await loadMain() !== true ) { throw new Error('Filtering engine selfie main is not valid'); }\n"
      "            r = await Promise.all([\n"
      "                true,\n")
hiding_cleanup = r'''
const ardiaOldHidingRule = /^[a-z0-9.-]+##[^+^\s][^\n{}]*$/;
const ardiaOldHidingRuleLength = 1024;
const ardiaCosmeticRule = /^[^\s#]*#@?#[^+^\s]/;
const ardiaCodeFilter = /#@?#[+^]|#@?[$%]\??#/;
const ardiaCloserLine = /^(?:\*\/|[)\]"'])/;
const ardiaCodeOption = /\$(?:[^#]*,)?~?(?:redirect|redirect-rule|rewrite|replace|csp|removeparam|urlskip|uritransform|header|permissions|responseheader)(?:[=,]|$)/;

const ardiaRunsCode = part => {
    const line = part.trim();
    if ( line === '' || line.startsWith('!') ) { return false; }
    return ardiaCodeFilter.test(line) || ( line.includes('#') === false && ardiaCodeOption.test(line) );
};

const ardiaSelectorParses = selector => {
    try {
        document.createDocumentFragment().querySelector(selector);
        return true;
    } catch {
        return false;
    }
};

const ardiaSelectorOf = filter => filter.slice(filter.indexOf('##') + 2);

const ardiaStorableHidingRule = filter =>
    filter.length <= ardiaOldHidingRuleLength &&
    ardiaOldHidingRule.test(filter) &&
    ardiaSelectorParses(ardiaSelectorOf(filter));

const ardiaSelectorLeftOpen = filter => ardiaSelectorParses(ardiaSelectorOf(filter) + '##');

const ardiaPlainHidingRule = filter => ardiaStorableHidingRule(filter) && ardiaSelectorLeftOpen(filter) === false;

const ardiaOpensAcrossBreak = filter => {
    for ( let at = filter.indexOf('\r'); at !== -1; at = filter.indexOf('\r', at + 1) ) {
        if ( ardiaSelectorLeftOpen(filter.slice(0, at)) ) { return true; }
    }
    return false;
};

µb.ardiaCleanHidingRules = function(text, { countNeighbours = false } = {}) {
    const lines = text.split('\n');
    const bodyOf = line => line.endsWith('\r') ? line.slice(0, -1) : line;
    const inert = body => body.trim() === '' || body.trim().startsWith('!');
    const keepsWorking = body => inert(body) || ardiaPlainHidingRule(body.trim());
    const continues = i => i > 0 && i < lines.length && bodyOf(lines[i - 1]).endsWith(' \\') && lines[i].startsWith('    ');
    const headOf = i => {
        while ( continues(i) ) { i -= 1; }
        return i;
    };
    const logicalLine = i => {
        let at = headOf(i);
        let line = bodyOf(lines[at]);
        while ( continues(at + 1) ) {
            at += 1;
            line = line.slice(0, -2).trim() + bodyOf(lines[at]).trim();
        }
        return line;
    };
    let spans = 0;
    let disabled = 0;
    const toDisable = new Set();
    for ( let i = 0; i < lines.length; i++ ) {
        const body = bodyOf(lines[i]);
        const filter = body.trim();
        if ( filter.includes('\r') ) {
            const parts = body.split('\r');
            const opened = ardiaStorableHidingRule(filter) && ardiaOpensAcrossBreak(filter);
            const carriesCode = ardiaOldHidingRule.test(parts[0].trim()) && parts.slice(1).some(ardiaRunsCode);
            if ( opened === false && carriesCode === false ) { continue; }
            spans += 1;
            const edited = parts.map(part => {
                const off = opened ? keepsWorking(part) === false : ardiaRunsCode(part);
                if ( off === false ) { return part; }
                disabled += 1;
                return '! ' + part;
            });
            lines[i] = edited.join('\r') + lines[i].slice(body.length);
            continue;
        }
        if ( ardiaStorableHidingRule(filter) === false || ardiaSelectorLeftOpen(filter) === false ) { continue; }
        let joined = filter;
        let end = i;
        let endOpen = true;
        for ( let j = i + 1; j < lines.length; j++ ) {
            const next = bodyOf(lines[j]);
            if ( next.includes('\r') ) { break; }
            joined += '\r' + next;
            if ( joined.length > ardiaOldHidingRuleLength ) { break; }
            if ( ardiaStorableHidingRule(joined) === false ) { continue; }
            end = j;
            endOpen = ardiaSelectorLeftOpen(joined);
        }
        spans += 1;
        toDisable.add(i);
        if ( endOpen === false ) {
            for ( let j = i + 1; j <= end; j++ ) {
                const line = bodyOf(lines[j]).trim();
                if ( ardiaCloserLine.test(line) || ardiaRunsCode(logicalLine(j)) ) { toDisable.add(j); }
            }
        }
        i = end;
    }
    const heads = new Set([...toDisable].map(headOf));
    for ( const i of heads ) {
        if ( inert(bodyOf(lines[i])) ) { continue; }
        lines[i] = '! ' + lines[i];
        disabled += 1;
    }
    let neighbours = 0;
    if ( countNeighbours ) {
        const plain = new Map();
        const plainAt = i => {
            if ( i < 0 || i >= lines.length ) { return false; }
            if ( plain.has(i) === false ) { plain.set(i, ardiaPlainHidingRule(bodyOf(lines[i]).trim())); }
            return plain.get(i);
        };
        for ( let i = 0; i < lines.length; i++ ) {
            const body = bodyOf(lines[i]);
            if ( inert(body) || ardiaCosmeticRule.test(body.trim()) ) { continue; }
            if ( plainAt(i - 1) || plainAt(i + 1) ) { neighbours += 1; }
        }
    }
    return { text: lines.join('\n'), spans, disabled, neighbours };
};
'''
patch("js/storage.js",
      "µb.saveUserFilters = function(content) {\n",
      hiding_cleanup.lstrip("\n") +
      "\n"
      "let ardiaCleanupGate = Promise.resolve();\n"
      "\n"
      "const ardiaBackUpFilters = async text => {\n"
      "    const key = 'ardiaSplitHidingRulesBackups';\n"
      "    const bin = await vAPI.storage.get(key);\n"
      "    const backups = Array.isArray(bin?.[key]) ? bin[key] : [];\n"
      "    if ( backups.includes(text) ) { return true; }\n"
      "    await vAPI.storage.set({ [key]: [...backups, text] });\n"
      "    const stored = (await vAPI.storage.get(key))?.[key];\n"
      "    return Array.isArray(stored) && stored.includes(text) && backups.every(previous => stored.includes(previous));\n"
      "};\n"
      "\n"
      "const ardiaAddToCount = async (key, n) => {\n"
      "    const bin = await vAPI.storage.get(key);\n"
      "    const before = bin instanceof Object && Number.isInteger(bin[key]) ? bin[key] : 0;\n"
      "    await vAPI.storage.set({ [key]: before + n });\n"
      "};\n"
      "\n"
      "const ardiaCleanupDeadlineMs = 15000;\n"
      "\n"
      "const ardiaNoteCleanup = (neighbours, spans, disabled) => {\n"
      "    (async ( ) => {\n"
      "        const seen = await vAPI.storage.get('ardiaHidingRulesNextToScriptRules');\n"
      "        if ( seen?.ardiaHidingRulesNextToScriptRules !== neighbours ) {\n"
      "            await vAPI.storage.set({ ardiaHidingRulesNextToScriptRules: neighbours });\n"
      "        }\n"
      "        if ( spans === 0 && disabled === 0 ) { return; }\n"
      "        await ardiaAddToCount('ardiaSplitHidingRulesRemoved', spans);\n"
      "        await ardiaAddToCount('ardiaHidingRulesQuarantined', disabled);\n"
      "    })().catch(reason => ubolog(reason));\n"
      "};\n"
      "\n"
      "const ardiaCleanUserFilters = async function(cutoff) {\n"
      "    try {\n"
      "        const details = await io.get(µb.userFiltersPath);\n"
      "        if ( details instanceof Object === false || typeof details.content !== 'string' ) { return; }\n"
      "        const { text, spans, disabled, neighbours } = µb.ardiaCleanHidingRules(details.content, { countNeighbours: true });\n"
      "        if ( text === details.content ) {\n"
      "            ardiaNoteCleanup(neighbours, 0, 0);\n"
      "            return;\n"
      "        }\n"
      "        µb.selfieManager.destroy();\n"
      "        µb.removeCompiledFilterList(µb.userFiltersPath);\n"
      "        if ( await ardiaBackUpFilters(details.content) === false ) {\n"
      "            ubolog('Saved Hide Element rules could not be backed up before cleanup');\n"
      "            return;\n"
      "        }\n"
      "        if ( cutoff.passed ) {\n"
      "            ubolog('Saved Hide Element rules were left as they were: the cleanup ran out of time');\n"
      "            return;\n"
      "        }\n"
      "        await io.put(µb.userFiltersPath, text);\n"
      "        const after = await io.get(µb.userFiltersPath);\n"
      "        if ( after instanceof Object === false || after.content !== text ) {\n"
      "            ubolog('Saved Hide Element rules that need cleanup are still stored');\n"
      "            return;\n"
      "        }\n"
      "        ardiaNoteCleanup(neighbours, spans, disabled);\n"
      "        ubolog(`Commented out ${disabled} lines of ${spans} saved filters Hide Element could not have written`);\n"
      "    } catch (reason) {\n"
      "        ubolog(reason);\n"
      "    }\n"
      "};\n"
      "\n"
      "µb.ardiaRemoveSplitHidingRules = function() {\n"
      "    const cutoff = { passed: false };\n"
      "    const cleanup = ardiaCleanupGate.then(( ) => ardiaCleanUserFilters(cutoff));\n"
      "    const deadline = new Promise(resolve => {\n"
      "        setTimeout(( ) => {\n"
      "            cutoff.passed = true;\n"
      "            resolve();\n"
      "        }, ardiaCleanupDeadlineMs);\n"
      "    });\n"
      "    ardiaCleanupGate = Promise.race([ cleanup, deadline ]);\n"
      "    return ardiaCleanupGate;\n"
      "};\n"
      "\n"
      "µb.saveUserFilters = async function(content) {\n"
      "    await ardiaCleanupGate;\n")
patch("js/storage.js",
      "µb.loadUserFilters = function() {\n"
      "    return io.get(this.userFiltersPath);\n",
      "µb.loadUserFilters = async function() {\n"
      "    await ardiaCleanupGate;\n"
      "    return io.get(this.userFiltersPath);\n")
patch("js/storage.js",
      "µb.compileFilters = function(rawText, details = {}) {\n",
      "µb.compileFilters = function(rawText, details = {}) {\n"
      "    if ( details.assetKey === µb.userFiltersPath && typeof rawText === 'string' ) {\n"
      "        rawText = µb.ardiaCleanHidingRules(rawText).text;\n"
      "    }\n")
list_fixes = r'''
const ardiaListFixes = new Map([
    [ 'ublock-filters', [
        'gumtree.com##html > ins[style*="left:-9999px"][style*="top:-9999px"]:style(display: block !important; visibility: visible !important; height: 250px !important;)',
        'gumtree.com##+js(nostif, /isConnected.*offsetHeight/)',
    ] ],
]);

µb.ardiaWithListFixes = function(rawText, assetKey) {
    const fixes = ardiaListFixes.get(assetKey);
    if ( fixes === undefined || typeof rawText !== 'string' ) { return rawText; }
    return `${rawText}\n${fixes.join('\n')}\n`;
};
'''
patch("js/storage.js",
      "µb.compileFilters = function(rawText, details = {}) {\n",
      list_fixes.lstrip("\n") +
      "\n"
      "µb.compileFilters = function(rawText, details = {}) {\n"
      "    rawText = µb.ardiaWithListFixes(rawText, details.assetKey);\n")
patch("js/start.js",
      "    // https://github.com/uBlockOrigin/uBlock-issues/issues/817#issuecomment-565730122\n",
      "    await µb.ardiaRemoveSplitHidingRules();\n"
      "\n"
      "    // https://github.com/uBlockOrigin/uBlock-issues/issues/817#issuecomment-565730122\n")
patch("js/make-scriptlets.js",
      "    const entry = { name: funcName, code, world: details.world ?? 'MAIN',\n"
      "        requiresTrust: details.requiresTrust === true,\n"
      "    };\n",
      "    const entry = { name: funcName, code, world: details.world ?? 'MAIN',\n"
      "        requiresTrust: details.requiresTrust === true,\n"
      "        priority: details.priority ?? 0,\n"
      "    };\n")
patch("js/make-scriptlets.js",
      "            dependencies: scriptlet.dependencies,\n"
      "            requiresTrust: scriptlet.requiresTrust === true,\n"
      "        };\n",
      "            dependencies: scriptlet.dependencies,\n"
      "            requiresTrust: scriptlet.requiresTrust === true,\n"
      "            priority: scriptlet.priority ?? 0,\n"
      "        };\n")
patch("js/make-scriptlets.js",
      "    arglists: new Map([['',0]]),\n",
      "    arglists: new Map([['',0]]),\n"
      "    priorities: new Map(),\n")
patch("js/make-scriptlets.js",
      "    const arglistIndex = worldDetails.arglists.get(arglistKey);\n",
      "    const arglistIndex = worldDetails.arglists.get(arglistKey);\n"
      "    if ( resourceEntry.priority ) {\n"
      "        worldDetails.priorities.set(arglistIndex, resourceEntry.priority);\n"
      "    }\n")
patch("js/make-scriptlets.js",
      "        content = safeReplace(content, 'self.$hasRegexes$', JSON.stringify(scriptletFromRegexes.length !== 0));\n",
      "        content = safeReplace(content, 'self.$hasRegexes$', JSON.stringify(scriptletFromRegexes.length !== 0));\n"
      "        content = safeReplace(content,\n"
      "            'self.$scriptletArglistPriorities$',\n"
      "            JSON.stringify(Object.fromEntries(worldDetails.priorities))\n"
      "        );\n")
patch("js/scriptlet.template.js",
      "    const { functionRefs } = scriptletGlobals;\n"
      "    for ( const ref of todo ) {\n",
      "    const { functionRefs } = scriptletGlobals;\n"
      "    const priorities = self.$scriptletArglistPriorities$;\n"
      "    const byPriority = (a, b) => (priorities[b] ?? 0) - (priorities[a] ?? 0);\n"
      "    for ( const ref of Array.from(todo).sort(byPriority) ) {\n")
patch("js/resources/proxy-apply.js",
      "        proxyToStringFn.nativeToString = Function.prototype.toString;\n",
      "        proxyToStringFn.nativeToString = Function.prototype.toString;\n"
      "        const reflectApply = Reflect.apply;\n"
      "        const getProto = Reflect.getPrototypeOf;\n"
      "        const setProto = Reflect.setPrototypeOf;\n"
      "        const NativeTypeError = TypeError;\n")
patch("js/resources/proxy-apply.js",
      "                return proxyToStringFn.nativeToString.call(proxied);\n"
      "            }\n"
      "        });\n",
      "                return reflectApply(proxyToStringFn.nativeToString, proxied, []);\n"
      "            },\n"
      "            setPrototypeOf(target, next) {\n"
      "                let link = next;\n"
      "                for ( let hops = 0; link !== null; hops++ ) {\n"
      "                    if ( hops === 4096 || link === proxiedToString || link === target ) {\n"
      "                        throw new NativeTypeError('Cyclic __proto__ value');\n"
      "                    }\n"
      "                    try { link = getProto(link); } catch { break; }\n"
      "                }\n"
      "                return setProto(target, next);\n"
      "            }\n"
      "        });\n")
patch("js/resources/proxy-apply.js",
      "        proxyApplyFn.isCtor = new Map();\n"
      "        proxyApplyFn.proxies = new WeakMap();\n",
      "        proxyApplyFn.isCtor = new Map();\n"
      "        proxyApplyFn.proxies = new WeakMap();\n"
      "        proxyApplyFn.reflectApply = Reflect.apply;\n"
      "        proxyApplyFn.getProto = Reflect.getPrototypeOf;\n"
      "        proxyApplyFn.setProto = Reflect.setPrototypeOf;\n"
      "        proxyApplyFn.TypeError = TypeError;\n"
      "        proxyApplyFn.cyclesBack = (next, wrapper, wrapped) => {\n"
      "            let link = next;\n"
      "            for ( let hops = 0; link !== null; hops++ ) {\n"
      "                if ( hops === 4096 || link === wrapper || link === wrapped ) { return true; }\n"
      "                try { link = proxyApplyFn.getProto(link); } catch { return false; }\n"
      "            }\n"
      "            return false;\n"
      "        };\n")
patch("js/resources/proxy-apply.js",
      "                    return proxyApplyFn.nativeToString.call(proxied);\n"
      "                }\n"
      "            });\n",
      "                    return proxyApplyFn.reflectApply(proxyApplyFn.nativeToString, proxied, []);\n"
      "                },\n"
      "                setPrototypeOf(target, next) {\n"
      "                    if ( proxyApplyFn.cyclesBack(next, proxiedToString, target) ) {\n"
      "                        throw new proxyApplyFn.TypeError('Cyclic __proto__ value');\n"
      "                    }\n"
      "                    return proxyApplyFn.setProto(target, next);\n"
      "                }\n"
      "            });\n")
patch("js/resources/proxy-apply.js",
      "    const proxyDetails = {\n"
      "        apply(target, thisArg, args) {\n"
      "            return handler(proxyApplyFn.ApplyContext.factory(target, thisArg, args));\n"
      "        }\n"
      "    };\n",
      "    const proxyDetails = {\n"
      "        apply(target, thisArg, args) {\n"
      "            return handler(proxyApplyFn.ApplyContext.factory(target, thisArg, args));\n"
      "        },\n"
      "        setPrototypeOf(target, next) {\n"
      "            if ( proxyApplyFn.cyclesBack(next, proxiedTarget, target) ) {\n"
      "                throw new proxyApplyFn.TypeError('Cyclic __proto__ value');\n"
      "            }\n"
      "            return proxyApplyFn.setProto(target, next);\n"
      "        }\n"
      "    };\n")
patch("js/contentscript.js",
      "        vAPI.messaging.send('contentscript', {\n"
      "            what: 'shouldRenderNoscriptTags',\n"
      "        });\n",
      "        if ( document.getElementsByTagName('noscript').length !== 0 ) {\n"
      "            vAPI.messaging.send('contentscript', {\n"
      "                what: 'shouldRenderNoscriptTags',\n"
      "            });\n"
      "        }\n")
patch("js/start.js",
      "µb.isReadyPromise = (async function start() {\n",
      "let ardiaFilteringReady;\n"
      "µb.ardiaFilteringReady = new Promise(resolve => { ardiaFilteringReady = resolve; });\n"
      "\n"
      "µb.isReadyPromise = (async function start() {\n")
patch("js/start.js",
      "    µb.readyToFilter = true;\n",
      "    µb.readyToFilter = true;\n"
      "    ardiaFilteringReady();\n")
patch("js/messaging.js",
      "    case 'getLists':\n        await µb.isReadyPromise;\n",
      "    case 'getLists':\n        await µb.ardiaFilteringReady;\n")
patch("js/start.js",
      "µb.isReadyPromise = (async function start() {\n"
      "    µb.staticNetFilteringEngine = new StaticNetFilteringEngine();\n"
      "\n"
      "    try {\n",
      "const ardiaSeedFromPackage = async ( ) => {\n"
      "    try {\n"
      "        const stored = await vAPI.storage.get('version');\n"
      "        if ( stored instanceof Object && stored.version !== undefined ) { return; }\n"
      "        const response = await fetch('/ardia-seed/storage.json').catch(( ) => undefined);\n"
      "        if ( response === undefined || response.ok !== true ) { return; }\n"
      "        const seed = await response.json();\n"
      "        if ( seed instanceof Object === false || seed.storage instanceof Object === false ) { return; }\n"
      "        if ( seed.storage.version !== vAPI.app.version ) { return; }\n"
      "        const env = vAPI.webextFlavor.env.slice().sort().join(' ');\n"
      "        if ( Array.isArray(seed.env) === false || seed.env.slice().sort().join(' ') !== env ) { return; }\n"
      "        const selected = seed.storage.selectedFilterLists;\n"
      "        if ( Array.isArray(selected) === false ) { return; }\n"
      "        const assets = await fetch('/assets/assets.json').then(r => r.json());\n"
      "        for ( const [ key, list ] of Object.entries(assets) ) {\n"
      "            if ( list.content !== 'filters' || list.off !== true ) { continue; }\n"
      "            if ( µb.listMatchesEnvironment(list) && selected.includes(key) === false ) { return; }\n"
      "        }\n"
      "        await cacheStorage.seedFilteringEngines(seed.storage);\n"
      "        ubolog(`Storage seeded from the package ${Date.now()-vAPI.T0} ms after launch`);\n"
      "    } catch (reason) {\n"
      "        ubolog(reason);\n"
      "    }\n"
      "};\n"
      "\n"
      "µb.isReadyPromise = (async function start() {\n"
      "    µb.staticNetFilteringEngine = new StaticNetFilteringEngine();\n"
      "\n"
      "    try {\n"
      "        await ardiaSeedFromPackage();\n")
patch("js/hntrie.js",
      "        const buf32 = this.buf32.subarray(0, this.buf32[CHAR1_SLOT] + 3 >>> 2);\n",
      "        const buf32 = this.buf32.slice(0, this.buf32[CHAR1_SLOT] + 3 >>> 2);\n")
patch("js/biditrie.js",
      "export class BidiTrieContainer {",
      r"""const popcount = v => {
    v -= v >>> 1 & 0x55555555;
    v = (v & 0x33333333) + (v >>> 2 & 0x33333333);
    return Math.imul(v + (v >>> 4) & 0x0F0F0F0F, 0x01010101) >>> 24;
};

export class BidiTrieContainer {""")
patch("js/biditrie.js",
      "    async fromSelfie(selfie) {",
      r"""    toPackedSelfie(extraFrom, dataOf, slots) {
        const buf32 = this.buf32;
        const buf8 = this.buf8;
        const char0 = buf32[CHAR0_SLOT];
        const charLen = buf32[CHAR1_SLOT] - char0;
        const icell0 = TRIE0_U32_START;
        const ncells = ((buf32[TRIE1_SLOT] >>> 2) - icell0) / 3;
        const offs = new Uint32Array(ncells);
        for ( let i = 0; i < ncells; i++ ) {
            const v = buf32[icell0 + i*3 + SEGMENT_INFO];
            if ( v <= 1 || v > BCELL_EXTRA_MAX ) {
                offs[i] = v & 0x00FFFFFF;
                continue;
            }
            offs[i] = extraFrom(v);
            if ( offs[i] > BCELL_EXTRA_MAX ) { throw new RangeError(); }
        }
        const data = dataOf();
        const n = ncells + slots.length;
        if ( n > 0x0FFFFFFF ) { throw new RangeError(); }
        const lenOf = i => i < ncells
            ? buf32[icell0 + i*3 + SEGMENT_INFO] >>> 24
            : data[slots[i-ncells]+1];
        const offOf = i => i < ncells ? offs[i] : data[slots[i-ncells]];
        const tableMask = (1 << (33 - Math.clz32(n))) - 1;
        const table = new Int32Array(tableMask + 1);
        const live = new Int32Array((charLen >>> 5) + 1);
        for ( let i = 0; i < n; i++ ) {
            const len = lenOf(i);
            if ( len === 0 ) { continue; }
            const off = offOf(i);
            if ( off < 0 || len < 0 || off > charLen - len ) {
                throw new RangeError();
            }
            const p0 = char0 + off;
            const p1 = p0 + len;
            let h = 0x811C9DC5 ^ len;
            for ( let p = p0; p < p1; p++ ) {
                h = Math.imul(h ^ buf8[p], 0x01000193);
            }
            let k = (h ^ h >>> 16) & tableMask;
            for (;;) {
                const j = table[k] - 1;
                if ( j === -1 ) {
                    table[k] = i + 1;
                    for ( let p = off; p < off + len; p++ ) {
                        live[p >>> 5] |= 1 << (p & 31);
                    }
                    break;
                }
                if ( lenOf(j) === len ) {
                    let a = char0 + offOf(j), b = p0;
                    while ( b !== p1 && buf8[a] === buf8[b] ) { a += 1; b += 1; }
                    if ( b === p1 ) {
                        if ( i < ncells ) {
                            offs[i] = offOf(j);
                        } else {
                            data[slots[i-ncells]] = offOf(j);
                        }
                        break;
                    }
                }
                k = (k + 1) & tableMask;
            }
        }
        const rank = new Int32Array(live.length);
        let w = 0;
        for ( let iw = 0; iw < live.length; iw++ ) {
            rank[iw] = w;
            w += popcount(live[iw]);
        }
        const char1 = char0 + w;
        const packed = new Uint32Array(char1 + 3 >>> 2);
        const packed8 = new Uint8Array(packed.buffer);
        packed8.set(buf8.subarray(0, char0));
        for ( let iw = 0; iw < live.length; iw++ ) {
            const p = char0 + (iw << 5);
            let q = char0 + rank[iw];
            for ( let bits = live[iw]; bits !== 0; bits &= bits - 1 ) {
                packed8[q++] = buf8[p + 31 - Math.clz32(bits & -bits)];
            }
        }
        const remap = off =>
            rank[off >>> 5] + popcount(live[off >>> 5] & (1 << (off & 31)) - 1);
        for ( let i = 0; i < ncells; i++ ) {
            const len = lenOf(i);
            packed[icell0 + i*3 + SEGMENT_INFO] = len === 0
                ? offs[i]
                : len << 24 | remap(offs[i]);
        }
        for ( let i = ncells; i < n; i++ ) {
            data[slots[i-ncells]] = remap(offOf(i));
        }
        packed[CHAR1_SLOT] = char1;
        return this.toSelfie(packed);
    }

    async fromSelfie(selfie) {""")
patch("js/biditrie.js",
      "    async toSelfie() {\n        const buf32 = this.buf32.subarray(0, this.buf32[CHAR1_SLOT] + 3 >>> 2);\n",
      "    async toSelfie(buf32 = this.buf32.slice(0, this.buf32[CHAR1_SLOT] + 3 >>> 2)) {\n")
for name, words in (
    ("FilterPatternAny", 1),
    ("FilterImportant", 1),
    ("FilterPatternPlain", 4),
    ("FilterPatternGeneric", 5),
    ("FilterAnchorHnLeft", 4),
    ("FilterAnchorLeft", 1),
    ("FilterAnchorRight", 1),
    ("FilterTrailingSeparator", 1),
    ("FilterRegex", 5),
    ("FilterMethod", 3),
    ("FilterNotType", 2),
    ("FilterDomainHit", 3),
    ("FilterDomainHitSet", 7),
    ("FilterDomainRegexHit", 2),
    ("FilterModifier", 4),
    ("FilterHostnameDict", 4),
    ("FilterStrictParty", 2),
    ("FilterOnHeaders", 2),
    ("FilterIPAddress", 2),
    ("FilterMessage", 3),
):
    header = f"class {name} {{\n"
    patch("js/static-net-filtering.js", header, header + f"    static dataLength = {words};\n\n")
patch("js/static-net-filtering.js",
      "        const idata = filterDataAllocLen(4);\n        $filterData[idata+0] = FilterBucket.fid;",
      r"""        const icollection = FilterCollection.create();
        const idata = filterDataAllocLen(4);
        $filterData[idata+0] = FilterBucket.fid;""")
patch("js/static-net-filtering.js",
      "$filterData[idata+1] = FilterCollection.create();   ",
      "$filterData[idata+1] = icollection;                 ")
patch("js/static-net-filtering.js",
      "export class StaticNetFilteringEngine {\n",
      r"""const filterDataPack = bitsToBucket => {
    const src = $filterData;
    const end = $$.filterDataWritePtr;
    if ( end >= 0x40000000 ) { throw new RangeError(); }
    let dst = new Int32Array(Math.min(end, FILTER_DATA_PAGE_SIZE));
    const moved = new Int32Array(end);
    let interned = new Int32Array(1024);
    let internedCount = 0;
    const charSlots = [];
    const iseqs = [];
    let ptr = 2;
    const alloc = len => {
        if ( (len > 0 && ptr + len <= end) === false ) {
            throw new RangeError();
        }
        if ( ptr + len > dst.length ) {
            const grown = new Int32Array(
                Math.min(end, Math.max(ptr + len, dst.length * 2))
            );
            grown.set(dst.subarray(0, ptr));
            dst = grown;
        }
        ptr += len;
        return ptr - len;
    };
    const copy = (idata, len) => {
        const inew = alloc(len);
        dst.set(src.subarray(idata, idata+len), inew);
        return inew;
    };
    const pair = (a, b) => {
        const inew = alloc(2);
        dst[inew+0] = a;
        dst[inew+1] = b;
        return inew;
    };
    const internSlot = (a, b, mask) => {
        const h = Math.imul(Math.imul(a, 0x9E3779B1) ^ b, 0x85EBCA6B);
        return (h ^ h >>> 16) & mask;
    };
    const intern = (a, b, header) => {
        const mask = interned.length - 1;
        let k = internSlot(a, b, mask);
        for (;;) {
            const v = interned[k];
            if ( v === 0 ) { break; }
            const idata = header ? ~v : v;
            if ( idata > 0 && dst[idata] === a && dst[idata+1] === b ) {
                return idata;
            }
            k = (k + 1) & mask;
        }
        const idata = pair(a, b);
        interned[k] = header ? ~idata : idata;
        internedCount += 1;
        if ( internedCount * 2 > interned.length ) {
            const old = interned;
            interned = new Int32Array(old.length * 2);
            const grownMask = interned.length - 1;
            for ( const v of old ) {
                if ( v === 0 ) { continue; }
                const iold = v < 0 ? ~v : v;
                let j = internSlot(dst[iold], dst[iold+1], grownMask);
                while ( interned[j] !== 0 ) { j = (j + 1) & grownMask; }
                interned[j] = v;
            }
        }
        return idata;
    };
    const copySequence = (iseq, frozen) => {
        const base = iseqs.length;
        while ( iseq !== 0 && moved[iseq] === 0 ) {
            iseqs.push(iseq);
            iseq = src[iseq+1];
        }
        let inext = moved[iseq];
        while ( iseqs.length !== base ) {
            const inode = iseqs.pop();
            const iunit = copyUnit(src[inode+0]);
            inext = frozen ? intern(iunit, inext, false) : pair(iunit, inext);
            moved[inode] = inext;
        }
        return inext;
    };
    const copyUnit = iunit => {
        if ( (iunit > 1 && iunit < end) === false ) { throw new RangeError(); }
        let inew = moved[iunit];
        if ( inew !== 0 ) { return inew; }
        const fc = filterClasses[src[iunit+0]];
        switch ( fc ) {
        case FilterCollection:
            inew = pair(src[iunit+0], copySequence(src[iunit+1], false));
            break;
        case FilterCompositeAll:
        case FilterDomainHitAny: {
            const iseq = copySequence(src[iunit+1], true);
            inew = filterIsBidiTrieable(iunit)
                ? pair(src[iunit+0], iseq)
                : intern(src[iunit+0], iseq, true);
            break;
        }
        case FilterBucket: {
            const icollection = copyUnit(src[iunit+1]);
            inew = copy(iunit, 4);
            dst[inew+1] = icollection;
            dst[inew+3] = 0;
            break;
        }
        case FilterBucketIfOriginHits:
        case FilterBucketIfRegexHits: {
            const ibucket = copyUnit(src[iunit+1]);
            const itest = fc === FilterBucketIfOriginHits
                ? copyUnit(src[iunit+2])
                : src[iunit+2];
            inew = copy(iunit, 3);
            dst[inew+1] = ibucket;
            dst[inew+2] = itest;
            break;
        }
        case FilterPlainTrie:
            inew = copy(iunit, 3);
            dst[inew+2] = 0;
            break;
        case FilterPatternPlainLong:
            inew = copy(iunit, 2 + src[iunit+1]);
            break;
        default:
            if ( fc === undefined ) { throw new RangeError(); }
            inew = copy(iunit, fc.dataLength);
            if ( fc.hasCharRef === true ) { charSlots.push(inew + 1); }
            break;
        }
        moved[iunit] = inew;
        return inew;
    };
    const buckets = new Map();
    for ( const [ bits, bucket ] of bitsToBucket ) {
        const packed = new Map();
        for ( const [ tokenHash, iunit ] of bucket ) {
            packed.set(tokenHash, copyUnit(iunit));
        }
        buckets.set(bits, packed);
    }
    const trie = $bidiTrie.toPackedSelfie(
        iseq => copySequence(iseq, true),
        ( ) => dst,
        charSlots
    );
    return {
        bitsToBucket: buckets,
        bidiTrie: trie,
        filterData: dst.slice(0, ptr),
    };
};

const validFilterBuckets = bitsToBucket => {
    const pending = [];
    const enqueue = iunit => {
        const fc = filterGetClass(iunit);
        if ( fc === FilterBucket ) {
            pending.push(iunit);
        } else if ( fc === FilterBucketIfOriginHits || fc === FilterBucketIfRegexHits ) {
            pending.push($filterData[iunit+1]);
        }
        return fc !== undefined;
    };
    let remaining = $$.filterDataWritePtr;
    for ( const bucket of bitsToBucket.values() ) {
        for ( const iunit of bucket.values() ) {
            if ( enqueue(iunit) === false ) { return false; }
        }
        while ( pending.length !== 0 ) {
            const iunit = pending.pop();
            if ( filterGetClass(iunit) !== FilterBucket ) { return false; }
            const collection = $filterData[iunit+1];
            if ( filterGetClass(collection) !== FilterCollection ) { return false; }
            let left = $filterData[iunit+2];
            let i = $filterData[collection+1];
            while ( i !== 0 ) {
                if ( --left < 0 || i < 2 || i+1 >= $$.filterDataWritePtr ) { return false; }
                if ( --remaining < 0 || enqueue($filterData[i]) === false ) { return false; }
                i = $filterData[i+1];
            }
            if ( left !== 0 ) { return false; }
        }
    }
    return true;
};

export class StaticNetFilteringEngine {
""")
patch("js/static-net-filtering.js",
      "        this.bitsToBucket = selfie.bitsToBucket;\n",
      r"""        this.bitsToBucket = selfie.bitsToBucket;
        if ( validFilterBuckets(this.bitsToBucket) === false ) {
            this.reset();
            return false;
        }
""")
patch("js/static-net-filtering.js",
      "        this.destHNTrieContainer.optimize();\n    }\n",
      r"""        this.destHNTrieContainer.optimize();

        const used = roundToFilterDataPageSize(this.filterDataWritePtr);
        if ( used < this.filterData.length ) {
            this.filterData = $filterData = this.filterData.slice(0, used);
        }
    }
""")
patch("js/static-net-filtering.js",
      r"""    async toSelfie() {
        this.optimize(0);
        this.bidiTrie.optimize();
        this.origHNTrieContainer.optimize();
        return {
            version: this.selfieVersion,
            processedFilterCount: this.processedFilterCount,
            acceptedCount: this.acceptedCount,
            discardedCount: this.discardedCount,
            bitsToBucket: this.bitsToBucket,
            urlTokenizer: this.urlTokenizer.toSelfie(),
            destHNTrieContainer: await this.destHNTrieContainer.toSelfie(),
            origHNTrieContainer: await this.origHNTrieContainer.toSelfie(),
            bidiTrie: await this.bidiTrie.toSelfie(),
            filterData: this.filterData.subarray(0, this.filterDataWritePtr),
            filterRefs: this.filterRefs.slice(),
            patterns: this.patterns,
            requestHeaderHostnames: this.requestHeaderHostnames,
        };
    }
""",
      r"""    async toSelfie() {
        this.optimize(0);
        this.bidiTrie.optimize();
        this.origHNTrieContainer.optimize();
        let packed;
        try {
            packed = filterDataPack(this.bitsToBucket);
        } catch (error) {
            if ( error instanceof RangeError === false ) { throw error; }
            const buckets = new Map();
            for ( const [ bits, bucket ] of this.bitsToBucket ) {
                buckets.set(bits, new Map(bucket));
            }
            packed = {
                bitsToBucket: buckets,
                bidiTrie: this.bidiTrie.toSelfie(),
                filterData: this.filterData.slice(0, this.filterDataWritePtr),
            };
        }
        const selfie = {
            version: this.selfieVersion,
            processedFilterCount: this.processedFilterCount,
            acceptedCount: this.acceptedCount,
            discardedCount: this.discardedCount,
            urlTokenizer: this.urlTokenizer.toSelfie(),
            filterRefs: structuredClone(this.filterRefs),
            patterns: this.patterns.slice(),
            requestHeaderHostnames: new Set(this.requestHeaderHostnames),
            ...packed,
        };
        const [ destHNTrieContainer, origHNTrieContainer, bidiTrie ] = await Promise.all([
            this.destHNTrieContainer.toSelfie(),
            this.origHNTrieContainer.toSelfie(),
            packed.bidiTrie,
        ]);
        return { ...selfie, destHNTrieContainer, origHNTrieContainer, bidiTrie };
    }
""")
patch("js/static-net-filtering.js",
      "        return this.knownTokens;\n",
      "        return this.knownTokens.slice();\n")
patch("js/static-net-filtering.js",
      "registerFilterClass(FilterMessage);\n",
      r"""FilterMessage.hasCharRef = true;

registerFilterClass(FilterMessage);
""")
patch("js/static-net-filtering.js",
      "        $filterData[idata+1] = filterSequenceAdd(iunit, $filterData[idata+1]);\n",
      r"""        const iseq = filterSequenceAdd(iunit, $filterData[idata+1]);
        $filterData[idata+1] = iseq;
""")
patch("js/static-net-filtering.js",
      "FilterRegex.isSlow = true;\n",
      r"""FilterRegex.isSlow = true;
FilterRegex.hasCharRef = true;
""")
patch("js/static-net-filtering.js",
      "FilterPatternGeneric.isSlow = true;\n",
      r"""FilterPatternGeneric.isSlow = true;
FilterPatternGeneric.hasCharRef = true;
""")
patch("js/static-net-filtering.js",
      "FilterPatternPlain.isPatternPlain = true;\n",
      r"""FilterPatternPlain.isPatternPlain = true;
FilterPatternPlain.hasCharRef = true;
""")
patch("js/static-net-filtering.js",
      "        if ( selfie.filterData instanceof Int32Array === false ) { return false; }\n",
      r"""        if ( selfie.filterData instanceof Int32Array === false ) { return false; }
        if ( selfie.filterData[1] !== 0 ) { return false; }
""")
patch("js/s14e-serializer.js",
      "        const str = _deserialize();\n",
      "        const str = _deserialize(false);\n")
patch("js/s14e-serializer.js",
      "        return readStr.slice(beg, readPtr);\n",
      r"""        const s = readStr.slice(beg, readPtr);
        return detach && size >= SLICED_STRING_MIN_LENGTH && size * 2 < readEnd
            ? (' ' + s).slice(1)
            : s;
""")
patch("js/s14e-serializer.js",
      "const _deserialize = ( ) => {\n",
      "const _deserialize = (detach = true) => {\n")
patch("js/s14e-serializer.js",
      "const FAILMARK = Number.MAX_SAFE_INTEGER;\n",
      r"""const FAILMARK = Number.MAX_SAFE_INTEGER;
const SLICED_STRING_MIN_LENGTH = 13;
""")
patch("js/storage.js",
      "        this.compiledFormatChanged === false &&\n",
      "        this.compiledFormatChanged === false &&\n"
      "        (assetKey !== this.userFiltersPath || this.ardiaRecompileUserFilters !== true) &&\n")
patch("js/storage.js",
      "        createTimer.off();\n"
      "        if ( µb.inMemoryFilters.length !== 0 ) { return; }\n",
      "        createTimer.off();\n"
      "        if ( µb.ardiaBuiltFrom === undefined ) { return; }\n"
      "        if ( µb.inMemoryFilters.length !== 0 ) { return; }\n")
patch("js/storage.js",
      "        const selfie = await io.fromCache('selfie/staticArdia2Main');\n"
      "        if ( selfie instanceof Object === false ) { return false; }\n"
      "        if ( selfie.magic !== µb.systemSettings.selfieMagic ) { return false; }\n"
      "        if ( selfie.availableFilterLists instanceof Object === false ) { return false; }\n"
      "        if ( Object.keys(selfie.availableFilterLists).length === 0 ) { return false; }\n"
      "        µb.availableFilterLists = selfie.availableFilterLists;\n"
      "        return true;\n",
      "        const selfie = await io.fromCache('selfie/staticArdia2Main');\n"
      "        if ( selfie instanceof Object === false ) { return; }\n"
      "        if ( selfie.magic !== µb.systemSettings.selfieMagic ) { return; }\n"
      "        if ( selfie.availableFilterLists instanceof Object === false ) { return; }\n"
      "        if ( Object.keys(selfie.availableFilterLists).length === 0 ) { return; }\n"
      "        const { builtFrom } = selfie;\n"
      "        if ( Array.isArray(builtFrom?.chosen) === false ) { return; }\n"
      "        if ( builtFrom.chosen.toSorted().join('\\n') !== µb.selectedFilterLists.toSorted().join('\\n') ) { return; }\n"
      "        µb.availableFilterLists = selfie.availableFilterLists;\n"
      "        return builtFrom;\n")
patch("js/storage.js",
      "            if ( await loadMain() !== true ) { throw new Error('Filtering engine selfie main is not valid'); }\n",
      "            const builtFrom = await loadMain();\n"
      "            if ( builtFrom === undefined ) { throw new Error('Filtering engine selfie main is not valid'); }\n")
patch("js/storage.js",
      "            return r.every(v => v);\n"
      "        }\n"
      "        catch (reason) {\n"
      "            ubolog(reason);\n"
      "        }\n"
      "        ubolog('Filtering engine selfie not available');\n",
      "            if ( r.every(v => v) === false ) { return false; }\n"
      "            µb.ardiaBuiltFrom = builtFrom;\n"
      "            return true;\n"
      "        }\n"
      "        catch (reason) {\n"
      "            ubolog(reason);\n"
      "        }\n"
      "        ubolog('Filtering engine selfie not available');\n")
patch("js/assets.js",
      "const updaterUpdated = [];\n",
      "const updaterUpdated = [];\n"
      "const updaterWrites = [];\n")
patch("js/assets.js",
      r"""        assetCacheWrite(assetKey, result.content, {
            url: contentURL,
            resourceTime: result.resourceTime || 0,
        });
""",
      r"""        updaterWrites.push(assetCacheWrite(assetKey, result.content, {
            url: contentURL,
            resourceTime: result.resourceTime || 0,
        }));
""")
patch("js/assets.js",
      r"""                assetCacheWrite(data.assetKey, data.text, {
                    resourceTime: metadata.lastModified || 0,
                });
""",
      r"""                updaterWrites.push(assetCacheWrite(data.assetKey, data.text, {
                    resourceTime: metadata.lastModified || 0,
                }));
""")
patch("js/assets.js",
      "    fireNotification('after-assets-updated', { assetKeys });\n",
      r"""    Promise.allSettled(updaterWrites.splice(0)).then(( ) => {
        fireNotification('after-assets-updated', { assetKeys });
    });
""")
patch("js/storage.js",
      r"""                    if ( this.badLists.has(details.assetKey) === false ) {
                        io.toCache(`compiled/${details.assetKey}`,
                            this.compileFilters(details.content, {
                                assetKey: details.assetKey,
                                trustedSource: this.isTrustedList(details.assetKey),
                            })
                        );
                    }
""",
      r"""                    this.ardiaListUpdated();
                    if ( this.badLists.has(details.assetKey) === false ) {
                        this.ardiaCompileUpdatedList(details.assetKey, details.content);
                    }
""")
patch("js/storage.js",
      "        broadcast({\n            what: 'assetUpdated',\n            key: details.assetKey,\n            cached,\n",
      r"""        if ( [ 'assets.json', 'ublock-badlists' ].includes(details.assetKey) ) { this.ardiaListEdits += 1; }
        broadcast({
            what: 'assetUpdated',
            key: details.assetKey,
            cached,
""")
patch("js/storage.js",
      "    return io.put(this.userFiltersPath, content);\n",
      r"""    const stored = await io.put(this.userFiltersPath, content);
    this.removeCompiledFilterList(this.userFiltersPath);
    return stored;
""")
patch("js/storage.js",
      "    const newAvailableLists = {};\n",
      r"""    const badlists = this.badLists.size === 0 &&
        await io.get('ublock-badlists', { favorLocal: true });
    const newAvailableLists = {};
""")
patch("js/storage.js", "registeredAssets, badlists ] = await", "registeredAssets ] = await")
patch("js/storage.js", "        this.badLists.size === 0 ? io.get('ublock-badlists', { favorLocal: true }) : false,\n", "")
patch("js/storage.js",
      "        this.selfieManager.destroy();\n        return;\n",
      r"""        const leavesEngineCurrent = cached &&
            details.assetKey !== 'ublock-badlists' &&
            Object.hasOwn(this.availableFilterLists, details.assetKey) === false;
        if ( leavesEngineCurrent ) { return; }
        this.selfieManager.destroy();
        return;
""")
patch("js/storage.js",
      r"""µb.loadFilterLists = async function loadFilterLists() {
    ubolog('loadFilterLists() Start');
    const { promise, resolve } = Promise.withResolvers();
    const { pendingPromise } = loadFilterLists;
    loadFilterLists.pendingPromise = promise;
    await pendingPromise;

    const elapsed = ( ) => `${Date.now() - t0} ms`;
    const t0 = Date.now();

    await this.loadRedirectResources();
    ubolog(`loadFilterLists() Redirects/scriptlets ready at ${elapsed()}`);

    const lists = await this.getAvailableLists();
    µb.availableFilterLists = lists;
    ubolog(`loadFilterLists() available lists ready at ${elapsed()}`);
    vAPI.storage.set({ 'availableFilterLists': µb.availableFilterLists });

    logger.writeOne({ realm: 'message',
        type: 'info',
        text: 'Reloading all filter lists: start'
    });

    const snfeNew = new StaticNetFilteringEngine();
    await snfeNew.init();
    ubolog(`loadFilterLists() New static network filtering engine instance created at ${elapsed()}`);
    staticExtFilteringEngine.reset();
    µb.selfieManager.destroy({ suspend: true });
    staticFilteringReverseLookup.resetLists();
    ubolog(`loadFilterLists() All static extended filters removed at ${elapsed()}`);

    const loadedListKeys = [];
    const applyCompiledFilters = (assetKey, compiled) => {
        ubolog(`loadFilterLists() Loading filters from ${assetKey} at ${elapsed()}`);
        const sxfe = staticExtFilteringEngine;
        const acceptedCount = snfeNew.acceptedCount + sxfe.acceptedCount;
        const discardedCount = snfeNew.discardedCount + sxfe.discardedCount;
        µb.applyCompiledFilters(snfeNew, compiled, assetKey === µb.userFiltersPath);
        if ( Object.hasOwn(µb.availableFilterLists, assetKey) ) {
            const entry = µb.availableFilterLists[assetKey];
            entry.entryCount = snfeNew.acceptedCount + sxfe.acceptedCount -
                acceptedCount;
            entry.entryUsedCount = entry.entryCount -
                (snfeNew.discardedCount + sxfe.discardedCount - discardedCount);
        }
        loadedListKeys.push(assetKey);
    };
    // Build a complete list of assets to pull first
    const toLoad = [];
    for ( const assetKey in lists ) {
        if ( Object.hasOwn(lists, assetKey) === false ) { continue; }
        if ( lists[assetKey].off ) { continue; }
        toLoad.push(
            µb.getCompiledFilterList(assetKey).then(details => {
                applyCompiledFilters(details.assetKey, details.content);
            })
        );
    }
    if ( µb.inMemoryFilters.length !== 0 ) {
        if ( µb.inMemoryFiltersCompiled === '' ) {
            µb.inMemoryFiltersCompiled =
                µb.compileFilters(µb.inMemoryFilters.join('\n'), {
                    assetKey: 'in-memory',
                    trustedSource: true,
                });
        }
        if ( µb.inMemoryFiltersCompiled !== '' ) {
            toLoad.push(
                µb.applyCompiledFilters(snfeNew, µb.inMemoryFiltersCompiled, true)
            );
        }
    }
    await Promise.all(toLoad);
    ubolog(`loadFilterLists() All compiled filters in memory at ${elapsed()}`);

    snfeNew.freeze();
    µb.staticNetFilteringEngine = snfeNew;
    ubolog(`loadFilterLists() New static network filtering engine instance used at ${elapsed()}`);

    staticExtFilteringEngine.freeze();
    redirectEngine.freeze();
    filteringBehaviorChanged();
    ubolog(`loadFilterLists() All filters ready at ${elapsed()}`);

    logger.writeOne({ realm: 'message',
        type: 'info',
        text: `Reloading all filter lists: done, took ${elapsed()}`
    });

    broadcast({
        what: 'staticFilteringDataChanged',
        parseCosmeticFilters: µb.userSettings.parseAllABPHideFilters,
        ignoreGenericCosmeticFilters: µb.userSettings.ignoreGenericCosmeticFilters,
        listKeys: loadedListKeys
    });

    µb.selfieManager.destroy();
    µb.compiledFormatChanged = false;
    resolve();
};
""",
      r"""{
    const loadedListKeys = [];
    let chosenListKeys = [];
    let missingListKeys = [];
    let loadingPromise;
    let t0 = 0;
    let again = false;
    let loadedFrom;
    let reading = [];
    let listUpdates = 0;
    let listUpdatesSeen = 0;
    let builder;
    let nextEngine;

    const loadsFrom = ( ) => JSON.stringify([
        µb.selectedFilterLists.toSorted(),
        µb.inMemoryFilters,
        µb.userSettings,
        µb.hiddenSettings,
        µb.ardiaListEdits,
    ]);

    µb.ardiaLoadAgainIfChanged = ( ) => {
        if ( µb.readyToFilter !== true || loadedFrom === undefined ) { return; }
        again ||= loadsFrom() !== loadedFrom;
    };

    const buildInWorker = async lists => {
        let worker;
        try {
            worker = openArdiaWorker();
            const apply = (content, firstparty) =>
                worker.ask('apply', { content, options: µb.ardiaCosmeticOptions(firstparty) });
            if ( µb.inMemoryFilters.length !== 0 ) {
                µb.inMemoryFiltersCompiled ||= µb.compileFilters(µb.inMemoryFilters.join('\n'), {
                    assetKey: 'in-memory',
                    trustedSource: true,
                });
                await apply(µb.inMemoryFiltersCompiled, true);
            }
            const addList = async (assetKey, { content, error }) => {
                if ( error !== undefined ) {
                    missingListKeys.push(assetKey);
                    ubolog(error);
                }
                if ( content === undefined || again ) { return; }
                Object.assign(lists[assetKey], await apply(content, assetKey === µb.userFiltersPath));
                loadedListKeys.push(assetKey);
            };
            const late = [];
            for ( const assetKey of Object.keys(lists) ) {
                if ( lists[assetKey].off ) { continue; }
                const reading = µb.getCompiledFilterList(assetKey).catch(error => ({ error }));
                const details = await Promise.race([
                    reading,
                    new Promise(resolve => { setTimeout(resolve, 1000); }),
                ]);
                if ( again ) { return false; }
                if ( details === undefined ) {
                    late.push([ assetKey, reading ]);
                } else {
                    await addList(assetKey, details);
                }
            }
            for ( const [ assetKey, reading ] of late ) {
                await addList(assetKey, await reading);
            }
            if ( again ) { return false; }
            const { network, extended } = await worker.ask('finish');
            if ( again ) { return false; }
            const snfe = new StaticNetFilteringEngine();
            if ( await snfe.fromSelfie(network) !== true ) {
                throw new Error('The network engine built in the worker is not valid');
            }
            if ( again ) { return false; }
            staticExtFilteringEngine.reset();
            if ( await staticExtFilteringEngine.fromSelfie(extended) !== true ) {
                throw new Error('The extended engine built in the worker is not valid');
            }
            nextEngine = snfe;
            builder = worker;
            return true;
        } catch (reason) {
            ubolog(reason);
        } finally {
            if ( builder === undefined ) { worker?.close(); }
        }
    };

    µb.ardiaListUpdated = ( ) => {
        listUpdates += 1;
        µb.ardiaBuiltFrom = undefined;
    };

    const elapsed = ( ) => `${Date.now() - t0} ms`;

    const onDone = ( ) => {
        ubolog(`loadFilterLists() All filters in memory at ${elapsed()}`);

        if ( builder === undefined ) {
            nextEngine.freeze();
            staticExtFilteringEngine.freeze();
        }
        µb.staticNetFilteringEngine = nextEngine;
        nextEngine = undefined;
        redirectEngine.freeze();
        filteringBehaviorChanged();

        ubolog(`loadFilterLists() All filters ready at ${elapsed()}`);

        logger.writeOne({
            realm: 'message',
            type: 'info',
            text: `Reloading all filter lists: done, took ${elapsed()}`
        });

        vAPI.storage.set({ 'availableFilterLists': µb.availableFilterLists });

        broadcast({
            what: 'staticFilteringDataChanged',
            parseCosmeticFilters: µb.userSettings.parseAllABPHideFilters,
            ignoreGenericCosmeticFilters: µb.userSettings.ignoreGenericCosmeticFilters,
            listKeys: loadedListKeys
        });

        if ( listUpdatesSeen === listUpdates ) {
            µb.ardiaBuiltFrom = { chosen: chosenListKeys, missing: missingListKeys };
        }
        if ( builder === undefined ) {
            µb.selfieManager.destroy();
        } else {
            µb.selfieManager.saveBuilt(builder);
            builder = undefined;
        }
        µb.compiledFormatChanged = false;
        µb.ardiaRecompileUserFilters = false;
    };

    const applyCompiledFilters = (assetKey, compiled) => {
        ubolog(`loadFilterLists() Loading filters from ${assetKey} at ${elapsed()}`);
        const snfe = nextEngine;
        const sxfe = staticExtFilteringEngine;
        const acceptedCount = snfe.acceptedCount + sxfe.acceptedCount;
        const discardedCount = snfe.discardedCount + sxfe.discardedCount;
        µb.applyCompiledFilters(snfe, compiled, assetKey === µb.userFiltersPath);
        if ( Object.hasOwn(µb.availableFilterLists, assetKey) ) {
            const entry = µb.availableFilterLists[assetKey];
            entry.entryCount = snfe.acceptedCount + sxfe.acceptedCount -
                acceptedCount;
            entry.entryUsedCount = entry.entryCount -
                (snfe.discardedCount + sxfe.discardedCount - discardedCount);
        }
        loadedListKeys.push(assetKey);
    };

    const onFilterListsReady = async lists => {
        logger.writeOne({
            realm: 'message',
            type: 'info',
            text: 'Reloading all filter lists: start'
        });

        µb.availableFilterLists = lists;
        chosenListKeys = µb.selectedFilterLists.slice();
        missingListKeys = [];

        µb.selfieManager.destroy({ suspend: true });
        staticFilteringReverseLookup.resetLists();

        if ( µb.readyToFilter && nextEngine === undefined ) {
            const built = await buildInWorker(lists);
            if ( built !== undefined ) { return built; }
            loadedListKeys.length = 0;
            missingListKeys = [];
        }

        nextEngine = new StaticNetFilteringEngine();
        await nextEngine.init();
        staticExtFilteringEngine.reset();

        ubolog(`loadFilterLists() All extended filters removed at ${elapsed()}`);

        const toLoad = reading = [];
        for ( const assetKey in lists ) {
            if ( Object.hasOwn(lists, assetKey) === false ) { continue; }
            if ( lists[assetKey].off ) { continue; }
            toLoad.push(
                µb.getCompiledFilterList(assetKey).then(details => {
                    applyCompiledFilters(details.assetKey, details.content);
                    if ( details.error !== undefined ) { throw details.error; }
                }).catch(reason => {
                    missingListKeys.push(assetKey);
                    ubolog(reason);
                })
            );
        }

        if ( µb.inMemoryFilters.length !== 0 ) {
            if ( µb.inMemoryFiltersCompiled === '' ) {
                µb.inMemoryFiltersCompiled =
                    µb.compileFilters(µb.inMemoryFilters.join('\n'), {
                        assetKey: 'in-memory',
                        trustedSource: true,
                    });
            }
            if ( µb.inMemoryFiltersCompiled !== '' ) {
                toLoad.push(
                    µb.applyCompiledFilters(nextEngine, µb.inMemoryFiltersCompiled, true)
                );
            }
        }

        return Promise.all(toLoad);
    };

    const loadOnce = async ( ) => {
        again = false;
        loadedFrom = undefined;
        µb.ardiaBuiltFrom = undefined;
        loadedListKeys.length = 0;
        await µb.loadRedirectResources();
        ubolog(`loadFilterLists() Redirects/scriptlets ready at ${elapsed()}`);
        await µb.ardiaUpdatedListsCompiled();
        listUpdatesSeen = listUpdates;
        const lists = await µb.getAvailableLists();
        loadedFrom = loadsFrom();
        if ( await onFilterListsReady(lists) !== false ) { onDone(); }
    };

    const loadUntilCurrent = async ( ) => {
        let failed = false;
        try {
            do {
                await loadOnce().catch(async reason => {
                    if ( failed ) { throw reason; }
                    failed = again = true;
                    ubolog(reason);
                    builder?.close();
                    builder = undefined;
                    await Promise.allSettled(reading);
                });
            } while ( again );
        } finally {
            nextEngine = undefined;
            loadingPromise = undefined;
        }
    };

    µb.loadFilterLists = function() {
        if ( loadingPromise instanceof Promise ) {
            µb.ardiaLoadAgainIfChanged();
            return loadingPromise;
        }
        ubolog('loadFilterLists() Start');
        t0 = Date.now();
        loadingPromise = loadUntilCurrent();
        return loadingPromise;
    };
}
""")
patch("js/storage.js",
      r"""µb.getCompiledFilterList = async function(assetKey) {
    const compiledPath = `compiled/${assetKey}`;
""",
      r"""const ardiaCompiling = new Map();
const ardiaCompiledRemovals = new Map();

µb.ardiaListEdits = 0;

const ardiaCacheCompiled = async (assetKey, removals, compiled) => {
    if ( ardiaCompiledRemovals.get(assetKey) !== removals ) { return; }
    await io.toCache(`compiled/${assetKey}`, compiled);
    if ( ardiaCompiledRemovals.get(assetKey) === removals ) { return; }
    await io.remove(`compiled/${assetKey}`);
};

µb.ardiaUpdatedListsCompiled = ( ) => Promise.all(ardiaCompiling.values());

µb.ardiaCompileUpdatedList = function(assetKey, content) {
    const removed = this.removeCompiledFilterList(assetKey);
    const removals = ardiaCompiledRemovals.get(assetKey);
    const compile = async ( ) => {
        await removed;
        const compiled = await this.ardiaCompileInSlices(content, {
            assetKey,
            trustedSource: this.isTrustedList(assetKey),
        });
        await ardiaCacheCompiled(assetKey, removals, compiled);
    };
    const job = compile().catch(reason => {
        ubolog(reason);
    }).finally(( ) => {
        if ( ardiaCompiling.get(assetKey) === job ) { ardiaCompiling.delete(assetKey); }
    });
    ardiaCompiling.set(assetKey, job);
};

µb.getCompiledFilterList = async function(assetKey) {
    while ( ardiaCompiling.has(assetKey) ) { await ardiaCompiling.get(assetKey); }

    const compiledPath = `compiled/${assetKey}`;
    const removals = ardiaCompiledRemovals.get(assetKey);
""")
patch("js/storage.js",
      "    io.toCache(compiledPath, compiledContent);\n",
      "    ardiaCacheCompiled(assetKey, removals, compiledContent);\n")
patch("js/storage.js",
      "    io.remove(`compiled/${assetKey}`);\n",
      r"""    ardiaCompiledRemovals.set(assetKey, (ardiaCompiledRemovals.get(assetKey) || 0) + 1);
    if ( this.selectedFilterLists.includes(assetKey) ) { this.ardiaListEdits += 1; }
    return io.remove(`compiled/${assetKey}`);
""")
patch("js/storage.js",
      "µb.compileFilters = function(rawText, details = {}) {\n",
      "const ardiaCompileSteps = function*(rawText, details = {}) {\n")
patch("js/storage.js", "        parser.parse(line);\n", "        yield;\n        parser.parse(line);\n")
patch("js/storage.js",
      r"""        = `${this.systemSettings.compiledMagic}\n` + writer.toString();

    return compiledContent;
};
""",
      r"""        = `${µb.systemSettings.compiledMagic}\n` + writer.toString();

    return compiledContent;
};

const ardiaCompileUntil = (steps, deadline) => {
    for (;;) {
        const step = steps.next();
        if ( step.done || performance.now() >= deadline ) { return step; }
    }
};

µb.compileFilters = function(rawText, details) {
    return ardiaCompileUntil(ardiaCompileSteps(rawText, details), Infinity).value;
};

µb.ardiaCompileInSlices = async function(rawText, details) {
    const steps = ardiaCompileSteps(rawText, details);
    for (;;) {
        const step = await scheduler.postTask(
            ( ) => ardiaCompileUntil(steps, performance.now() + 10),
            { priority: 'background' }
        );
        if ( step.done ) { return step.value; }
    }
};
""")
def add(rel, source):
    path = os.path.join(ext, rel)
    if os.path.exists(path):
        sys.exit(f"ubo.sh: {rel} already exists")
    with open(path, "w", encoding="utf-8", newline="\n") as handle:
        handle.write(source)
add("js/ardia-engine-worker.js", r"""const inert = (known = {}) => new Proxy(function() {}, {
    get(_, key) {
        if ( Object.hasOwn(known, key) ) { return known[key]; }
        if ( key === Symbol.toPrimitive ) { return ( ) => ''; }
        return key === 'then' ? undefined : inert();
    },
    apply: ( ) => inert(),
    construct: ( ) => inert(),
});

let engine;
let built;

const load = async ( ) => {
    Object.assign(self, {
        browser: inert(),
        chrome: inert(),
        vAPI: inert({ webextFlavor: { env: [], soup: new Set() } }),
    });
    const [ { CompiledListReader }, { StaticNetFilteringEngine }, extended ] = await Promise.all([
        import('./static-filtering-io.js'),
        import('./static-net-filtering.js'),
        import('./static-ext-filtering.js'),
    ]);
    const network = new StaticNetFilteringEngine();
    await network.init();
    return { CompiledListReader, network, extended: extended.default };
};

const jobs = {
    async apply({ content, options }) {
        engine ??= await load();
        const { CompiledListReader, network, extended } = engine;
        const accepted = network.acceptedCount + extended.acceptedCount;
        const discarded = network.discardedCount + extended.discardedCount;
        if ( content !== '' ) {
            const reader = new CompiledListReader(content);
            network.fromCompiled(reader);
            extended.fromCompiledContent(reader, options);
        }
        const entryCount = network.acceptedCount + extended.acceptedCount - accepted;
        const entryUsedCount = entryCount -
            (network.discardedCount + extended.discardedCount - discarded);
        return { entryCount, entryUsedCount };
    },
    async finish() {
        engine ??= await load();
        engine.network.freeze();
        engine.extended.freeze();
        const [ network, extended ] = await Promise.all([
            engine.network.toSelfie(),
            engine.extended.toSelfie(),
        ]);
        built = { network, extended };
        return built;
    },
    async serialize({ data, options }) {
        const { serialize } = await import('./s14e-serializer.js');
        return serialize(data, options);
    },
    async save({ options }) {
        const network = await jobs.serialize({ data: built.network, options });
        const extended = await jobs.serialize({ data: built.extended, options });
        return { ...built, texts: { network, extended } };
    },
};

self.onmessage = async ({ data }) => {
    try {
        self.postMessage({ result: await jobs[data.what](data) });
    } catch (reason) {
        self.postMessage({ error: `${reason}` });
    }
};
""")
add("js/ardia-engine.js", r"""const answerWithinMs = 60000;

export const openArdiaWorker = ( ) => {
    const worker = new Worker('js/ardia-engine-worker.js', { type: 'module' });
    let failure;
    let settle = ( ) => {};
    const fail = error => {
        failure ??= error;
        settle({ error });
    };
    worker.onmessage = ({ data }) => settle(data);
    worker.onmessageerror = ( ) => fail('unreadable answer');
    worker.onerror = ({ message }) => fail(message || 'worker error');
    return {
        ask: (what, details) => new Promise((resolve, reject) => {
            const timer = setTimeout(( ) => fail(`no answer to ${what}`), answerWithinMs);
            settle = ({ error, result }) => {
                clearTimeout(timer);
                if ( error === undefined ) { return resolve(result); }
                reject(new Error(`Engine worker: ${error}`));
            };
            if ( failure !== undefined ) { return fail(failure); }
            worker.postMessage({ what, ...details });
        }),
        close() {
            worker.terminate();
            fail('closed');
        },
    };
};

export const serializeInWorker = async (data, options) => {
    const worker = openArdiaWorker();
    try {
        return await worker.ask('serialize', { data, options });
    } finally {
        worker.close();
    }
};
""")
patch("js/assets.js",
      "    await cacheStorage.set({ [`cache/${assetKey}`]: content });\n",
      r"""    await cacheStorage.set(
        { [`cache/${assetKey}`]: content },
        { [`cache/${assetKey}`]: options.serialized }
    );
""")
patch("js/assets.js",
      "assets.toCache = async function(assetKey, content) {\n    return assetCacheWrite(assetKey, content);\n",
      "assets.toCache = async function(assetKey, content, serialized) {\n    return assetCacheWrite(assetKey, content, { serialized });\n")
patch("js/cachestorage.js",
      "import { ubolog } from './console.js';\n",
      "import { serializeInWorker } from './ardia-engine.js';\nimport { ubolog } from './console.js';\n")
patch("js/cachestorage.js",
      "const pendingWrite = new Map();\n",
      r"""const pendingWrite = new Map();
const latestWrite = new Map();
const forgetWrite = key => {
    pendingWrite.delete(key);
    latestWrite.delete(key);
};
""")
patch("js/cachestorage.js",
      r"""        const after = await s14e.serializeAsync(data, {
            compress: µbhs.cacheStorageCompression,
            compressThreshold: µbhs.cacheStorageCompressionThreshold,
            multithreaded: µbhs.cacheStorageMultithread,
        });
        bin[key] = after;
""",
      r"""        const options = {
            compress: µbhs.cacheStorageCompression,
            compressThreshold: µbhs.cacheStorageCompressionThreshold,
            multithreaded: µbhs.cacheStorageMultithread,
        };
        const isLarge = typeof data === 'string'
            ? data.length >= 262144
            : /^cache\/selfie\/static\w+FilteringEngine$/.test(key);
        if ( isLarge && µb.readyToFilter ) {
            bin[key] = await serializeInWorker(data, options).catch(ubolog);
        }
        bin[key] ??= await s14e.serializeAsync(data, options);
""")
patch("js/cachestorage.js",
      "        async set(rawbin) {\n            const keys = Object.keys(rawbin);\n",
      "        async set(bin, serialized = {}) {\n            const rawbin = { ...bin };\n            const keys = Object.keys(rawbin);\n            for ( const key of keys ) { latestWrite.set(key, rawbin); }\n")
patch("js/cachestorage.js",
      r"""                const serializedbin = {};
                const promises = [];
                for ( const key of keys ) {
                    promises.push(compress(serializedbin, key, rawbin[key]));
                }
                await Promise.all(promises);
""",
      r"""                const serializedbin = {};
                const promises = [];
                for ( const key of keys ) {
                    serializedbin[key] = serialized[key];
                    if ( serialized[key] !== undefined ) { continue; }
                    promises.push(compress(serializedbin, key, rawbin[key]));
                }
                await Promise.all(promises);
                for ( const key of keys ) {
                    if ( latestWrite.get(key) === rawbin ) { continue; }
                    delete rawbin[key];
                    delete serializedbin[key];
                }
""")
patch("js/cachestorage.js",
      "            for ( const key of keys ) {\n                pendingWrite.delete(key);\n            }\n",
      r"""            for ( const key of keys ) {
                if ( latestWrite.get(key) === rawbin ) { forgetWrite(key); }
            }
""")
patch("js/cachestorage.js",
      "        remove(...args) {\n            cacheAPIs[fastCache].remove(...args);\n",
      r"""        remove(...args) {
            keysFromGetArg(args[0]).forEach(forgetWrite);
            cacheAPIs[fastCache].remove(...args);
""")
patch("js/cachestorage.js",
      "        clear(...args) {\n            cacheAPIs[fastCache].clear(...args);\n",
      "        clear(...args) {\n            Array.from(latestWrite.keys()).forEach(forgetWrite);\n            cacheAPIs[fastCache].clear(...args);\n")
patch("js/storage.js",
      "import logger from './logger.js';\n",
      "import logger from './logger.js';\nimport { openArdiaWorker } from './ardia-engine.js';\n")
patch("js/storage.js",
      "µb.applyCompiledFilters = function(snfe, rawText, firstparty) {\n",
      r"""µb.ardiaCosmeticOptions = firstparty => ({
    skipGenericCosmetic: µb.userSettings.ignoreGenericCosmeticFilters,
    skipCosmetic: !firstparty && !µb.userSettings.parseAllABPHideFilters
});

µb.applyCompiledFilters = function(snfe, rawText, firstparty) {
""")
patch("js/storage.js",
      r"""    staticExtFilteringEngine.fromCompiledContent(reader, {
        skipGenericCosmetic: this.userSettings.ignoreGenericCosmeticFilters,
        skipCosmetic: !firstparty && !this.userSettings.parseAllABPHideFilters
    });
""",
      "    staticExtFilteringEngine.fromCompiledContent(reader, this.ardiaCosmeticOptions(firstparty));\n")
patch("js/storage.js",
      "    const compiledContent = this.compileFilters(rawDetails.content, {\n",
      r"""    const compile = this.readyToFilter ? this.ardiaCompileInSlices : this.compileFilters;
    const compiledContent = await compile(rawDetails.content, {
""")
patch("js/storage.js",
      "    await this.saveUserFilters(details.content.trim() + '\\n' + filters);\n",
      "    await this.saveUserFilters(details.content.trim() + '\\n' + filters);\n    this.ardiaLoadAgainIfChanged();\n")
patch("js/storage.js",
      "    const create = async function() {\n",
      r"""    let edits = 0;
    let saving = Promise.resolve();

    const write = async (edit, network, extended, texts = {}) => {
        if ( edit !== edits || µb.ardiaBuiltFrom === undefined ) { return; }
        await Promise.all([
            io.toCache('selfie/staticArdia2Main', {
                magic: µb.systemSettings.selfieMagic,
                availableFilterLists: µb.availableFilterLists,
                builtFrom: µb.ardiaBuiltFrom,
            }),
            io.toCache('selfie/staticArdia2ExtFilteringEngine', extended, texts.extended),
            io.toCache('selfie/staticArdia2NetFilteringEngine', network, texts.network),
        ]);
        if ( edit !== edits ) { return io.remove(/^selfie\/static/); }
        µb.selfieIsInvalid = false;
        ubolog('Filtering engine selfie created');
    };

    const save = (...args) => {
        saving = saving.then(( ) => write(...args)).catch(ubolog);
        return saving;
    };

    const saveBuilt = async worker => {
        vAPI.alarms.clear('createSelfie');
        createTimer.off();
        const edit = edits;
        try {
            if ( µb.ardiaBuiltFrom === undefined ) { return; }
            if ( µb.inMemoryFilters.length !== 0 ) { return; }
            const { network, extended, texts } = await worker.ask('save', {
                options: {
                    compress: µb.hiddenSettings.cacheStorageCompression,
                    compressThreshold: µb.hiddenSettings.cacheStorageCompressionThreshold,
                },
            });
            save(edit, network, extended, texts);
        } catch (reason) {
            ubolog(reason);
            destroy();
        } finally {
            worker.close();
        }
    };

    const create = async function() {
""")
patch("js/storage.js",
      r"""        await Promise.all([
            io.toCache('selfie/staticArdia2Main', {
                magic: µb.systemSettings.selfieMagic,
                availableFilterLists: µb.availableFilterLists,
            }),
            staticExtFilteringEngine.toSelfie().then(selfie =>
                io.toCache('selfie/staticArdia2ExtFilteringEngine', selfie)
            ),
            µb.staticNetFilteringEngine.toSelfie().then(selfie =>
                io.toCache('selfie/staticArdia2NetFilteringEngine', selfie)
            ),
        ]);
        µb.selfieIsInvalid = false;
        ubolog('Filtering engine selfie created');
""",
      r"""        const edit = edits;
        const [ network, extended ] = await Promise.all([
            µb.staticNetFilteringEngine.toSelfie(),
            staticExtFilteringEngine.toSelfie(),
        ]);
        await save(edit, network, extended);
""")
patch("js/storage.js",
      "    const destroy = function(options = {}) {\n",
      "    const destroy = function(options = {}) {\n        edits += 1;\n")
patch("js/storage.js",
      "    µb.selfieManager = { load, create, destroy };\n",
      "    µb.selfieManager = { load, create, destroy, saveBuilt };\n")
PY
  [ -d "$ubo/ext" ] && mv "$ubo/ext" "$ubo/ext.old"
  mv "$ubo/ext.new" "$ubo/ext"
  rm -rf "$ubo/ext.old"
  held="$(contents "$ubo/ext")"
  echo "$stamp $held" > "$ubo/.version"
fi
