#!/usr/bin/env bash
set -uo pipefail
bad=0; W=.github/workflows/engine-series.yml; S=scripts/engine/series-base-pack.py
npx --yes "$(node -p "require('./package.json').packageManager.split('+')[0]")" install --frozen-lockfile --ignore-scripts --filter . > /tmp/i.txt 2>&1 || echo "row: packages didn't install"
for n in scripts/ci/workflow-paths.test.mjs scripts/ci/prune-caches.test.mjs scripts/ci/engine-trust.test.mjs scripts/gpui-invariants.test.mjs apps/browser/src/conventions.test.mjs; do (node --test $n > /tmp/$(basename $n).txt 2>&1; echo $? > /tmp/$(basename $n).rc) & done
(python3 -m unittest discover -s scripts/engine/tests > /tmp/py.txt 2>&1; echo $? > /tmp/py.rc) & wait
for n in workflow-paths.test.mjs prune-caches.test.mjs engine-trust.test.mjs gpui-invariants.test.mjs conventions.test.mjs; do r=$(cat /tmp/$n.rc); echo "row: $n exit $r $(grep -aE '^(ℹ|#) (pass|fail)' /tmp/$n.txt | tr '\n' ' ')"; [ $r = 0 ] || { bad=1; grep -aE "^ *✖|Assertion|probe-" /tmp/$n.txt | sort -u | head -8 | cut -c1-230 | sed 's/^/row:   /'; }; done
r=$(cat /tmp/py.rc); [ $r = 0 ] || { bad=1; grep -aE "^(FAIL|ERROR)|Error:" /tmp/py.txt | head -8 | sed 's/^/row:   /'; }; echo "row: engine series tests exit $r: $(tail -3 /tmp/py.txt | tr '\n' ' ')"
f() { cp "$2" /tmp/k; python3 - "$2" "$3" "$4" "${5:-1}" <<'Q' || { echo "row: DOESN'T FIT $1"; bad=1; return; }
import sys
p,a,b,n=sys.argv[1:5]; s=open(p).read(); assert s.count(a)>=int(n),(a,s.count(a)); open(p,"w").write(s.replace(a,b,int(n)))
Q
  if [ "$2" = $W ]; then node --test --test-name-pattern="engine-series.yml" scripts/ci/workflow-paths.test.mjs > /tmp/f.txt 2>&1; else python3 -m unittest scripts/engine/tests/test_series_zero_fuzz.py -k read_once -k for_itself > /tmp/f.txt 2>&1; fi && { echo "row: NOT NOTICED: $1"; bad=1; } || echo "row: noticed: $1"; cp /tmp/k "$2"; }
f "the files run one after the other" $W $'> "$logs/$name.txt" 2>&1 &\n' $'> "$logs/$name.txt" 2>&1 & wait $! || true\n'
f "a failing file doesn't fail the job" $W 'failed=1' 'failed=0'
f "the last file is left out" $W 'files=(scripts/engine/tests/test_*.py)' 'files=(scripts/engine/tests/test_[a-v]*.py)'
exit $bad
