#!/usr/bin/env bash
set -uo pipefail
node --version; node --test apps/browser/src/boundaries.test.mjs > /tmp/b.txt 2>&1; r=$?; echo "row: as checked out: exit $r"; [ $r = 0 ] || grep -aE "Error|Cannot find|ERR_" /tmp/b.txt | head -5 | cut -c1-220 | sed 's/^/row:   /'
if [ $r != 0 ]; then
  P=$(node -p "require('./package.json').packageManager.split('+')[0]"); npx --yes "$P" install --frozen-lockfile --ignore-scripts --filter . > /tmp/i.txt 2>&1; echo "row: packages installed, exit $?"; tail -3 /tmp/i.txt | sed 's/^/row:   /'
  node --test apps/browser/src/boundaries.test.mjs > /tmp/b.txt 2>&1; r=$?; echo "row: with the packages: exit $r $(grep -E '^(ℹ|#) (pass|fail)' /tmp/b.txt | tr '\n' ' ')"; [ $r = 0 ] || grep -aE "Error|✖" -A6 /tmp/b.txt | head -30 | cut -c1-220 | sed 's/^/row:   /'
fi
exit $r
