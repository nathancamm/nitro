#!/usr/bin/env bash
set -uo pipefail
[ "${GITHUB_ACTIONS:-}" = true ] || exit 1
git rm -rqf probe-*; bad=0
npx --yes "$(node -p "require('./package.json').packageManager.split('+')[0]")" install --frozen-lockfile --ignore-scripts --filter . > /tmp/i.txt 2>&1 || echo "row: packages didn't install"
r() { "${@:2}" > /tmp/$1.txt 2>&1; echo $? > /tmp/$1.rc; }
r series python3 scripts/engine/series-zero-fuzz.py --platform all --offsets warn --strict-since HEAD^ & r docs bash -c 'cd engine/patches/build/tests && python3 -m unittest test_patch_docs' & r life python3 -IB scripts/engine/patch-lifecycle-check.py --base HEAD^ &
r bounds node --test apps/browser/src/boundaries.test.mjs & r inv node --test scripts/gpui-invariants.test.mjs & r conv node --test apps/browser/src/conventions.test.mjs & r paths node --test scripts/ci/test-files-run.test.mjs scripts/ci/workflow-paths.test.mjs & wait
for n in series docs life bounds inv conv paths; do c=$(cat /tmp/$n.rc); echo "row: $n exit $c"; [ $c = 0 ] || { bad=1; grep -aE "^ *✖|Error|^error|FAIL|exceeds|^ +new " /tmp/$n.txt | sort -u | head -8 | cut -c1-260 | sed 's/^/row:   /'; }; done
cargo fmt -p ardia-app -p ardia-engine -- --check > /tmp/f.txt 2>&1 && echo "row: format ok" || { bad=1; echo "row: FORMAT"; head -12 /tmp/f.txt | sed 's/^/row:   /'; }
show() { echo "row: $1: $(grep -h '^test result' /tmp/t.txt | awk '{p+=$4; f+=$6} END {print p+0" passed, "f+0" failed"}')"; grep -E "^error|FAILED$|panicked" -A7 /tmp/t.txt | head -30 | cut -c1-200 | sed 's/^/row:   /'; }
cargo test --locked --no-fail-fast -p ardia-engine -p ardia-app > /tmp/t.txt 2>&1; grep -q "^test result: FAILED\|could not compile" /tmp/t.txt && bad=1; show "ardia-engine and ardia-app"
P=crates/ardia-app/src/events_pump.rs; cp $P /tmp/k; python3 - $P <<'Q' || bad=1
import sys
p=sys.argv[1]; s=open(p).read(); a="            url: None,\n            frame,\n"; assert s.count(a)==1; open(p,"w").write(s.replace(a,"            url: None,\n            frame: frame.filter(|_| false),\n"))
Q
cargo test --locked -p ardia-app --test integration -- a_window_opens_at_the_frame > /tmp/t.txt 2>&1; grep -q "^test result: FAILED" /tmp/t.txt && echo "row: noticed: the asked frame is dropped, as before" || { echo "row: NOT NOTICED"; bad=1; }; cp /tmp/k $P
scripts/gpui-checks.sh --crates ardia-app,ardia-engine lint clippy > /tmp/l.txt 2>&1; c=$?; echo "row: lint and clippy exit $c"; [ $c = 0 ] || { bad=1; grep -nE "^error|exceeds|✖" -A7 /tmp/l.txt | head -30 | cut -c1-220 | sed 's/^/row:   /'; }; exit $bad
