set -uo pipefail
out=$PWD/target/move-film; mkdir -p "$out"; swiftc -O lab/drv.swift -o /tmp/drv; find "$AGENT_DOWNLOADS" -name artifact.tgz | sed 's/^/cases got /'
for s in before after; do mkdir -p "/tmp/$s"; f=$(find "$AGENT_DOWNLOADS" -name artifact.tgz -path "*$(cat lab/$s.run)*"); tar -xzf "$f" -C "/tmp/$s"; app=$(find "/tmp/$s" -maxdepth 2 -name '*.app' | head -1); echo "cases $s $app"; node lab/move.mjs "$app" "$out" "$s" film 2>&1 | cut -c1-500 | sed 's/^/cases /'; done; exit 0
