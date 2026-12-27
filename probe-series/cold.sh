#!/usr/bin/env bash
set -uo pipefail
S=scripts/engine/series-zero-fuzz.py; W=$(mktemp -d); cp $S $W/new
for v in new main new main; do rm -rf ~/.cache/ardia; [ $v = new ] && cp $W/new $S || cp probe-series/main-checker.txt $S; a=$(date +%s); python3 $S --platform all --offsets warn > $W/out 2> $W/err; r=$?
echo "row: empty cache, $v: exit $r in $(($(date +%s)-a)) s"; grep -aE "^error|^STALE|Traceback" $W/out $W/err | cut -d: -f2- | cut -c1-330 | head -4 | sed 's/^/row:   /'; grep -c retry $W/err | sed 's/^/row:   retries /'; done; cp $W/new $S; exit 0
