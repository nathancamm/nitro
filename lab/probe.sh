set -uo pipefail
out=$PWD/target/move-out; mkdir -p "$out" /tmp/n; swiftc -O lab/drv.swift -o /tmp/drv & curl -sfL -o /tmp/n.zip https://github.com/ardia-browser/ardia/releases/download/v0.2.53/Ardia-0.2.53.zip && ditto -xk /tmp/n.zip /tmp/n; echo "cases release $?"; wait
node lab/move.mjs "$(find /tmp/n -maxdepth 2 -name '*.app' | head -1)" "$out" old 2>&1 | cut -c1-1700 | sed 's/^/cases /'; exit 0
