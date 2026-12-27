set -uo pipefail
T=$(cygpath -u "$RUNNER_TEMP"); D=$(cygpath -u "$AGENT_DOWNLOADS")
command -v zstd >/dev/null || choco install -y zstandard --no-progress --limit-output | tail -1
export PATH="$PATH:/c/ProgramData/chocolatey/bin"
zstd -dqf "$(find "$D" -name 'ardia_app_host.dll.zst' | head -1)" -o "$T/ardia_app_host.dll"; echo "STEP app $?"
mkdir -p "$T/zip" "$T/engine"; u=https://github.com/ardia-browser/ardia/releases/download/$ENGINE/ardia-chromium-win-x64.zip
curl -fsSL --retry 3 -o "$T/zip/e.zip" "$u" && [ "$(sha256sum "$T/zip/e.zip" | cut -c1-64)" = "$(curl -fsSL --retry 3 "$u.sha256" | cut -c1-64)" ] || { echo "STEP wrong engine"; exit 1; }
(cd "$T/engine" && 7z x -y -bso0 "$(cygpath -w "$T/zip/e.zip")")
mkdir -p "$T/after"; (cd "$T/after" && 7z x -y -bso0 "$(cygpath -w "$(find "$D" -name 'ardia-chromium-win-x64.zip' | head -1)")")
mv "$T/engine" "$T/before"
for side in before after; do e=$(dirname "$(find "$T/$side" -name chrome.dll | head -1)"); pwsh -NoProfile -Command "scripts/windows/assemble-gpui.ps1 -Engine '$(cygpath -w "$e")' -AppDll '$(cygpath -w "$T/ardia_app_host.dll")' -LauncherName Ardia.exe -TestBuild -Out '$(cygpath -w "$T/app-$side")'" 2>&1 | tail -1; echo "STEP $side ${PIPESTATUS[0]} chrome.dll $(sha256sum "$T/app-$side/chrome.dll" | cut -c1-12)"; done
timeout 3300 python lab/pair_probe.py "$(cygpath -w "$T/app-before")" "$(cygpath -w "$T/app-after")" "$(cygpath -w "$T/out")" 2>&1
echo "STEP probe $?"
