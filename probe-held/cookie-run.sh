#!/usr/bin/env bash
set -uo pipefail
python=python3; command -v python3 >/dev/null || python=python; $python probe-held/cookie.patch.py || { echo "row: DOESN'T FIT"; exit 1; }
session='{"version":2,"profiles":{"default":{"id":"default","name":"Personal","color":"#007AFF","icon":null,"createdAt":1}},"profileOrder":["default"],"windows":[{"id":"w1","profileId":"default","incognito":false,"sidebarOpen":true,"frame":[80,80,1080,720],"createdAt":1,"tabIds":[],"activeTabIds":{}}],"windowOrder":["w1"],"focusedWindowId":"w1","tabs":[],"groups":[],"splits":[],"closedTabs":[],"closedWindows":[],"closedGroups":[],"cleanedTabs":[],"settings":{"defaultProfileId":"default","onboardingCompleted":true,"restoreSession":true,"warnBeforeQuitting":false}}'
report() { echo "row: $1"; cat "$2" 2>/dev/null | tr -d '\r' | sed 's/^/row:   /'; grep -q DONE "$2" 2>/dev/null; }
sums() { (cd "$1" && for f in *.sha256; do want=$(awk '{print $1}' "$f"); have=$(sha256sum "${f%.sha256}" 2>/dev/null || shasum -a 256 "${f%.sha256}"); [ "$want" = "${have%% *}" ] && echo "row: checksum ok ${f%.sha256}" || echo "row: CHECKSUM ${f%.sha256}"; done); }
NEW=${NEW:?run}; OLD=${OLD:?run}; B=$(mktemp -d); export PYTHONUTF8=1; export MSYS_NO_PATHCONV=1
sp="$B"; [ "$(uname)" = Darwin ] || sp=$(cygpath -m "$B"); port=8443; [ "$(uname)" = Darwin ] || port=443; $python probe-held/cookie-server.py "$sp" "$sp/asked.txt" $port > "$B/server.txt" 2>&1 & server=$!
for i in $(seq 30); do [ -e "$B/ready" ] && break; sleep 1; done; [ -e "$B/ready" ] || { echo "row: NO SERVER"; tail -5 "$B/server.txt" | sed 's/^/row:   /'; exit 1; }
if [ "$(uname)" != Darwin ]; then
  [ "${GITHUB_ACTIONS:-}" = true ] || { echo "row: only on a CI machine"; exit 1; }
  printf '\r\n127.0.0.1 suggest.probe.example\r\n' >> /c/Windows/System32/drivers/etc/hosts; ipconfig /flushdns > /dev/null
  certutil -addstore -f Root "$(cygpath -w "$B/root.pem")" > "$B/store.txt" 2>&1; echo "row: certificate trusted, exit $?"
  curl -sS --ssl-no-revoke -m 20 https://suggest.probe.example/self-check > "$B/self.txt" 2>&1; echo "row: self-check exit $? $(tr -d '\r\n' < "$B/asked.txt" | cut -c1-90)"
fi
flags='--ignore-certificate-errors'; rules='--host-resolver-rules=MAP suggest.probe.example:443 127.0.0.1:8443'; [ "$(uname)" = Darwin ] || rules='--no-first-run'
bad=0
for side in "before $OLD" "after $NEW"; do set -- $side; R=$2; W=$(mktemp -d); : > "$B/asked.txt"; echo "row: ===== $1, engine from run $R"
one() (
if [ "$(uname)" = Darwin ]; then
  D="$AGENT_DOWNLOADS/$R/engine-dev-mac-arm64"; ls "$D" | sed 's/^/row:   /'; sums "$D"; mkdir "$W/engine"; tar -xJf "$(ls "$D"/*.tar.xz | grep -vE "symbols|source" | head -1)" -C "$W/engine"
  fw=$(find "$W/engine" -maxdepth 5 -name "Chromium Framework.framework" | head -1); echo "row: engine ${fw#$W/}"; [ -d "$fw" ] || { find "$W/engine" -maxdepth 3 | head -20 | sed "s/^/row:   /"; exit 1; }
  scripts/build-gpui-macos.sh --framework "$fw" --test-build --arch arm64 --out "$W/app" > "$W/build.txt" 2>&1; r=$?; echo "row: app build exit $r"; [ $r = 0 ] || { grep -E "^error" -A8 "$W/build.txt" | head -40 | sed 's/^/row:   /'; tail -12 "$W/build.txt" | sed 's/^/row:   T /'; exit 1; }
  data="$HOME/sp-$1"; mkdir -p "$data"; echo "$session" > "$data/session.json"; app=$(ls -d "$W"/app/*.app | head -1)
  open -g -n --env ARDIA_BACKGROUND=1 --env ARDIA_DATA_DIR="$data" --env ARDIA_TELEMETRY=off --env ARDIA_SUGGEST_PROBE="$W/out.txt" --stderr "$W/err.txt" --stdout "$W/err2.txt" "$app" --args --disable-features=MediaRouter --use-mock-keychain "$flags" "$rules"
else
  D=$(cygpath -u "$AGENT_DOWNLOADS")/$R/engine-dev-win-x64; ls "$D" | sed 's/^/row:   /'; sums "$D"; mkdir "$W/engine"; z=$(ls "$D"/*.zip | grep -v symbols | head -1); (cd "$W/engine" && 7z x -y "$(cygpath -w "$z")" > /dev/null) || echo "row: UNZIP"
  e=$(dirname "$(find "$W/engine" -maxdepth 3 -name "chrome.dll" | head -1)"); echo "row: engine $(ls "$W/engine" | head -5 | tr '\n' ' ')"
  cargo build --locked -p ardia-app-host > "$W/build.txt" 2>&1; r=$?; echo "row: app build exit $r"; [ $r = 0 ] || { grep -E "^error" -A8 "$W/build.txt" | head -40 | sed 's/^/row:   /'; exit 1; }
  dll=$(find "${CARGO_TARGET_DIR:-target}" -name ardia_app_host.dll -not -path "*/deps/*" | head -1)
  pwsh -NoProfile -File scripts/windows/assemble-gpui.ps1 -Engine "$(cygpath -w "$e")" -AppDll "$(cygpath -w "$dll")" -LauncherName Ardia.exe -TestBuild -Out "$(cygpath -w "$W/app")" > "$W/asm.txt" 2>&1; r=$?; echo "row: assemble exit $r"; [ $r = 0 ] || { tail -15 "$W/asm.txt" | sed 's/^/row:   /'; ls -R "$W/engine" | head -30 | sed 's/^/row:   /'; exit 1; }
  data="$W/sp"; mkdir -p "$data"; echo "$session" > "$data/session.json"
  ARDIA_BACKGROUND=1 ARDIA_DATA_DIR="$(cygpath -w "$data")" ARDIA_TELEMETRY=off RUST_LOG=info ARDIA_SUGGEST_PROBE="$(cygpath -w "$W/out.txt")" "$W/app/Ardia.exe" --no-onboarding "$flags" "$rules" > "$W/err.txt" 2>&1 &
fi
for i in $(seq 90); do grep -q DONE "$W/out.txt" 2>/dev/null && break; sleep 2; done
report "what the real loader answered on $(uname | cut -c1-12)" "$W/out.txt" && { sed "s/^/row:   SERVER /" "$B/asked.txt"; tr -d '\r' < "$B/asked.txt" > "$B/clean.txt"; all="sid_lax, sid_none, sid_strict"; [ "$1" = before ] && quiet="$all" || quiet=none
  for line in "/told got cookies: $all" "/told-not got cookies: $quiet" "/not-told got cookies: $quiet"; do grep -qxF -- "$line" "$B/clean.txt" || { echo "row: UNEXPECTED, wanted: $line"; exit 1; }; done; echo "row: as expected for the engine $1 the change"; exit 0; }
echo "row: NO COMPLETE ANSWER"; tail -40 "$W/err.txt" | cut -c1-220 | sed 's/^/row:   E /'; find "$data" -name "*.log" | head -3 | while read -r l; do tail -25 "$l" | cut -c1-220 | sed 's/^/row:   L /'; done; exit 1
)
one "$1" || bad=1
if [ "$(uname)" = Darwin ]; then pkill -f "$W/app" ; else taskkill /F /IM Ardia.exe > /dev/null 2>&1; fi; sleep 3
done; kill $server; exit $bad
