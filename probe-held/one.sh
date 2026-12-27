#!/usr/bin/env bash
set -uo pipefail
cd /Users/barreloflube/.t3/worktrees/ardia/t3-7a389609-933f6a4cc6bb6f6c; H=target/held-logs; n=${1:?name}; shift
scripts/agent/run --ci "$@" > "$H/$n.log" 2>&1; echo "== $n exit $?"
L=$(grep -ao '/[^ ]*\.log' "$H/$n.log" | tail -1)
if [ -z "$L" ]; then tail -4 "$H/$n.log"; else cp "$L" "$H/$n-full.log"; grep -a "^row" "$L" | cut -c1-900; fi
