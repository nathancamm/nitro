#!/usr/bin/env bash
set -euo pipefail
rounds=${1:-4}; T=$(cygpath -u "$RUNNER_TEMP"); D=$(cygpath -u "$AGENT_DOWNLOADS"); py=$(command -v python3 || command -v python); v=0.2.53
u=https://github.com/ardia-browser/ardia/releases/download
mkdir -p "$T/bins" "$T/zip" "$T/e-main" "$T/e-new"
command -v zstd > /dev/null || choco install -y zstandard --no-progress > /dev/null
export PATH="/c/ProgramData/chocolatey/bin:$PATH"
(curl -fsSL --retry 3 -o "$T/setup.exe" "$u/v$v/Ardia-$v-windows-x64-setup.exe"; MSYS_NO_PATHCONV=1 "$T/setup.exe" /VERYSILENT /SUPPRESSMSGBOXES /NORESTART /NOICONS "/DIR=$(cygpath -w "$T/ardia")") & a=$!
(curl -fsSL --retry 3 -o "$T/zip/e.zip" "$u/windows-engine-61da1fecd343/ardia-chromium-win-x64.zip"; echo "a56708f2403aa898e60e614c8b04caf7b1b2f629b776530fcd6e2573c191afed  $T/zip/e.zip" | sha256sum -c --quiet; cd "$T/e-main"; 7z x -y "$(cygpath -w "$T/zip/e.zip")" > /dev/null) & b=$!
apps=$(find "$D" -name artifact.tgz | head -1); [ -z "$apps" ] || tar -xzf "$apps" -C "$T/bins"
zstd -q -d "$(find "$D" "$T/bins" \( -name ardia_app_host.dll.zst -o -name app.dll.zst \) | head -1)" -o "$T/bins/ardia_app_host.dll"
sides=main; new=$(find "$D" -name ardia-chromium-win-x64.zip | head -1)
if [ -n "$new" ]; then sides="main new"; (cd "$T/e-new"; 7z x -y "$(cygpath -w "$new")" > /dev/null); fi
wait $a; wait $b
for side in $sides; do
  e=$(dirname "$(find "$T/e-$side" -name chrome.dll | head -1)")
  powershell -NoProfile -ExecutionPolicy Bypass -File scripts/windows/assemble-gpui.ps1 -Engine "$(cygpath -w "$e")" -AppDll "$(cygpath -w "$T/bins/ardia_app_host.dll")" -Out "$(cygpath -w "$T/app-$side")" -NoUboSeed -TestBuild -LauncherName Ardia.exe > "$T/assemble-$side.txt" 2>&1 || { tail -20 "$T/assemble-$side.txt"; exit 1; }
  mkdir -p "$T/app-$side/Resources"; rm -rf "${T:?}/app-$side/Resources/Extensions"; cp -R "$T/ardia/Resources/Extensions" "$T/app-$side/Resources/Extensions"
  : > "$T/app-$side/Ardia.test-build"
  echo "row: side $side: app $(sha256sum "$T/app-$side/ArdiaApp.dll" | cut -c1-12) engine $(sha256sum "$T/app-$side/chrome.dll" | cut -c1-12) knows the helper: $(grep -ac 'n.a.t.i.v.e.-.h.o.s.t.s.-.e.n.d\|native-hosts-end' "$T/app-$side/Ardia.exe" || true)"
done
list=""; for side in $sides; do list="${list:+$list;}$side=$(cygpath -w "$T/app-$side/Ardia.exe")"; done
timeout 900 "$py" probe-settled/app.py "$list" "$rounds"
