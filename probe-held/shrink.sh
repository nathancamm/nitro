#!/usr/bin/env bash
set -uo pipefail
bad=0
P=$(node -p "require('./package.json').packageManager.split('+')[0]"); npx --yes "$P" install --frozen-lockfile --ignore-scripts --filter . > /tmp/i.txt 2>&1 || echo "row: packages didn't install"
for n in scripts/gpui-invariants.test.mjs apps/browser/src/boundaries.test.mjs scripts/gpui-invariants/extension-search-engines.mjs; do (node --test $n > /tmp/n-$(basename $n).txt 2>&1; echo $? > /tmp/r-$(basename $n)) & done; wait
for n in gpui-invariants.test.mjs boundaries.test.mjs extension-search-engines.mjs; do r=$(cat /tmp/r-$n); [ $r = 0 ] || { bad=1; grep -aE "exceeds|^✖|AssertionError" /tmp/n-$n.txt | sort -u | head -8 | cut -c1-220 | sed 's/^/row:   /'; }; echo "row: $n exit $r"; done
cargo fmt -p ardia-state -p ardia-ui -- --check > /tmp/f.txt 2>&1 && echo "row: format ok" || { bad=1; echo "row: FORMAT"; head -12 /tmp/f.txt | sed 's/^/row:   /'; }
scripts/gpui-checks.sh --crates ardia-state,ardia-ui,ardia-app lint clippy > /tmp/l.txt 2>&1; r=$?; echo "row: lint and clippy exit $r"; [ $r = 0 ] || { bad=1; grep -nE "^error|exceeds|✖" -A7 /tmp/l.txt | head -40 | cut -c1-220 | sed 's/^/row:   /'; }
cargo test --locked --no-fail-fast -p ardia-state -p ardia-ui > /tmp/t.txt 2>&1; grep -q "^test result: FAILED\|could not compile" /tmp/t.txt && bad=1; echo "row: ardia-state and ardia-ui: $(grep -h '^test result' /tmp/t.txt | awk '{p+=$4; f+=$6} END {print p+0" passed, "f+0" failed"}')"; grep -E "^error|FAILED$|panicked" -A8 /tmp/t.txt | head -40 | cut -c1-200 | sed 's/^/row:   /'; exit $bad
