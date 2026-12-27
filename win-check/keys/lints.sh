#!/usr/bin/env bash
node --test scripts/gpui-invariants.test.mjs > /tmp/inv.out 2>&1; a=$?
[ $a = 0 ] || awk '/failing tests/{p=1} p' /tmp/inv.out | cut -c1-300 | head -50
for t in "scripts/lint-patterns.sh" "node --test apps/browser/src/conventions.test.mjs" "node --test scripts/parity-check.test.mjs"; do $t > /tmp/l.out 2>&1; c=$?; echo "$c $t"; [ $c = 0 ] || { tail -40 /tmp/l.out | cut -c1-300; a=1; }; done
echo "invariants+rest $a"; exit $a
