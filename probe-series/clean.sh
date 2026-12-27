#!/usr/bin/env bash
set -uo pipefail
[ "${GITHUB_ACTIONS:-}" = true ] || { echo "only on a CI machine"; exit 1; }
mkdir -p /tmp/probe && cp probe-series/* /tmp/probe/ && git rm -rqf probe-*; ls -d probe-* 2>/dev/null; bad=0
npx --yes "$(node -p "require('./package.json').packageManager.split('+')[0]")" install --frozen-lockfile --ignore-scripts --filter . > /tmp/i.txt 2>&1 || echo "row: packages didn't install"
T="scripts/ci/test-files-run.test.mjs scripts/ci/workflow-paths.test.mjs scripts/ci/prune-caches.test.mjs scripts/ci/engine-trust.test.mjs scripts/gpui-invariants.test.mjs apps/browser/src/conventions.test.mjs"
for n in $T; do (node --test $n > /tmp/$(basename $n).txt 2>&1; echo $? > /tmp/$(basename $n).rc) & done; wait
for f in $T; do n=$(basename $f); r=$(cat /tmp/$n.rc); echo "row: $n exit $r $(grep -aE '^(ℹ|#) (pass|fail)' /tmp/$n.txt | tr '\n' ' ')"; [ $r = 0 ] || { bad=1; grep -aE "^ *✖|Assertion|^ +new |^ +\+ " /tmp/$n.txt | sort -u | head -12 | cut -c1-230 | sed 's/^/row:   /'; }; done
bash /tmp/probe/files.sh; exit $bad
