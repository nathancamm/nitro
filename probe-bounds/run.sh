#!/usr/bin/env bash
set -uo pipefail
[ "${GITHUB_ACTIONS:-}" = true ] || { echo "only on a CI machine"; exit 1; }
W=$(mktemp -d); O=$PWD/${OUT:-target/shots}; mkdir -p "$O"; fw=()
[ -z "${FILM:-}" ] || { screencapture -v -x -V 1 "$W/try.mov"; [ -s "$W/try.mov" ] || { echo "row: this screen can't be filmed"; exit 1; }; echo "row: filming works"; }
if [ -n "${ENGINE:-}" ]; then mkdir "$W/engine"; tar -xJf "$(ls "$AGENT_DOWNLOADS/$ENGINE/engine-dev-mac-arm64"/*.tar.xz | grep -vE "symbols|source" | head -1)" -C "$W/engine"; fw=(--framework "$(find "$W/engine" -maxdepth 5 -name 'Chromium Framework.framework' | head -1)"); fi
if [ -n "${READY:-}" ]; then mkdir "$W/app"; cp -R "$READY" "$W/app/"; elif [ -n "${APP:-}" ]; then mkdir "$W/app"; tar -xzf "$(find "$AGENT_DOWNLOADS/$APP" -name artifact.tgz | head -1)" -C "$W/app"; else
  scripts/build-gpui-macos.sh ${fw[@]+"${fw[@]}"} --test-build --arch arm64 --out "$W/app" > "$W/build.txt" 2>&1; r=$?; echo "row: app build exit $r"; [ $r = 0 ] || { grep -E "^error" -A8 "$W/build.txt" | head -40 | sed 's/^/row:   /'; tail -12 "$W/build.txt" | sed 's/^/row:   T /'; exit 1; }; fi
app=$(find "$W/app" -maxdepth 3 -name '*.app' | head -1); echo "row: $(sw_vers -productVersion), $(basename "$app"), screen $(system_profiler SPDisplaysDataType | grep -m1 Resolution | xargs)"
python3 probe-bounds/server.py "$O" "$W/rows.txt" & server=$!; sleep 1; data=$HOME/${DATA:-bp}; mkdir -p "$data"
echo '{"version":2,"profiles":{"default":{"id":"default","name":"Personal","color":"#007AFF","icon":null,"createdAt":1}},"profileOrder":["default"],"windows":[{"id":"w1","profileId":"default","incognito":false,"sidebarOpen":true,"frame":[80,80,1080,720],"createdAt":1,"tabIds":[],"activeTabIds":{}}],"windowOrder":["w1"],"focusedWindowId":"w1","tabs":[],"groups":[],"splits":[],"closedTabs":[],"closedWindows":[],"closedGroups":[],"cleanedTabs":[],"settings":{"defaultProfileId":"default","onboardingCompleted":true,"restoreSession":true,"warnBeforeQuitting":false}}' > "$data/session.json"; echo '{"version":1,"completedAt":1}' > "$data/onboarding.json"; echo '{"sharing":false,"installId":null,"decidedAt":1,"askDoneAt":1}' > "$data/telemetry.json"
envs=(--env ARDIA_DATA_DIR="$data" --env ARDIA_TELEMETRY=off); [ "${VISIBLE:-}" = 1 ] || envs+=(--env ARDIA_BACKGROUND=1)
[ -z "${FILM:-}" ] || { (until grep -q "at the start" "$W/rows.txt" 2>/dev/null; do sleep 0.1; done; exec screencapture -v -x -V 22 "$O/film.mov") & film=$!; python3 -c "import time; print('row: film starts', time.time())"; }
open -g -n "${envs[@]}" --stderr "$W/err.txt" --stdout "$W/out.txt" "$app" --args --use-mock-keychain "--load-extension=$PWD/probe-bounds/${EXT:-ext}" --disable-features=DisableLoadExtensionCommandLineSwitch,MediaRouter
for i in $(seq 90); do grep -q "DONE" "$W/rows.txt" 2>/dev/null && break; sleep 2; done; cat "$W/rows.txt"; ls "$O" | tr '\n' ' ' | sed 's/^/row: shots /'; echo
[ -z "${FILM:-}" ] || { wait $film; ls -la "$O/film.mov" | sed "s/^/row: /"; }
grep -q DONE "$W/rows.txt" || { echo "row: NOT FINISHED"; grep -aiE "extension|error" "$W/err.txt" | tail -25 | cut -c1-220 | sed 's/^/row:   E /'; }
if [ -n "${KEEP:-}" ]; then rm -rf target/shots-app; mkdir -p target/shots-app; cp -R "$app" target/shots-app/; fi; kill $server; pkill -f "$W/app/"; sleep 3; exit 0
