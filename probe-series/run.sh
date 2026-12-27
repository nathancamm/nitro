#!/usr/bin/env bash
set -uo pipefail
C=~/.cache/ardia; ls "$C" 2>/dev/null; python3 probe-series/measure.py "nothing cached"
du -sh "$C"/series-base "$C"/helium/* | sed 's/^/row: /'; tar -C "$C" -cf - helium | zstd -q -T0 | wc -c | sed 's/^/row: helium packed, bytes /'
for i in 1 2 3; do mv "$C/helium" "$C/helium-$i"; python3 probe-series/measure.py "as main caches it, $i"; done
for i in 1 2; do python3 probe-series/measure.py "helium kept too, $i"; done
