set -uo pipefail
out=$PWD/target/film; mkdir -p "$out" /tmp/n
swiftc -O lab/drv.swift -o /tmp/drv & swiftc -O lab/native.swift -o /tmp/native & curl -sfL -o /tmp/n.zip https://github.com/ardia-browser/ardia/releases/download/v0.2.53/Ardia-0.2.53.zip && ditto -xk /tmp/n.zip /tmp/n; echo "cases release $?"; wait
echo "cases $(sw_vers -productVersion)"; defaults read -g NSUserDictionaryReplacementItems 2>&1 | tr '\n' ' ' | cut -c1-300 | sed 's/^/cases stored /'; echo
app=$(find /tmp/n -maxdepth 2 -name "*.app" | head -1); node lab/probe.mjs "$app" "$out" 2>&1 | cut -c1-900 | sed 's/^/cases /'
exit 0
