set -uo pipefail
out=$PWD/target/meet-pop; mkdir -p "$out" /tmp/n; swiftc -O lab/drv.swift -o /tmp/drv || exit 7
if [ "$1" = chrome ]; then app=/Applications/Google\ Chrome.app; elif [ "$1" = safari ]; then app=/Applications/Safari.app; else curl -sfL -o /tmp/n.zip https://github.com/ardia-browser/ardia/releases/download/v0.2.53/Ardia-0.2.53.zip && ditto -xk /tmp/n.zip /tmp/n || exit 8; app=$(find /tmp/n -maxdepth 2 -name '*.app' | head -1); fi
echo "cases $1 $(defaults read "$app/Contents/Info" CFBundleShortVersionString) macOS $(sw_vers -productVersion)"; EACH=${2:-1} CASES="${3:-}" node lab/pop.mjs "$1" "$app" "$out" 2>&1 | cut -c1-1300 | sed 's/^/cases /'
