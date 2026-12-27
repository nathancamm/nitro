#!/usr/bin/env bash
set -uo pipefail
bad=0; cargo fmt -p ardia-app -- --check > /tmp/f.txt 2>&1 && echo "row: format ok" || { echo "row: FORMAT"; head -20 /tmp/f.txt | sed 's/^/row:   /'; bad=1; }
cargo test --locked -p ardia-app --lib -- plugins:: > /tmp/p.txt 2>&1 || bad=1; echo "row: all plugin tests: $(grep '^test result' /tmp/p.txt | cut -c1-70)"; grep -E "^error|FAILED$|panicked" -A6 /tmp/p.txt | head -30 | cut -c1-200 | sed 's/^/row:   /'
bash probe-held/lint.sh; bash probe-held/cases.sh; exit $bad
