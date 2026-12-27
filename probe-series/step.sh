#!/usr/bin/env bash
set -uo pipefail
S=scripts/engine/series-zero-fuzz.py; T=scripts/engine/tests/test_series_zero_fuzz.py; W=$(mktemp -d); export RUNNER_TEMP=$W; nproc | sed 's/^/row: processors /'
cp $S $W/new-check; cp $T $W/new-tests; use() { if [ $1 = old ]; then cp probe-series/main-checker.txt $S; cp probe-series/main-tests.txt $T; else cp $W/new-check $S; cp $W/new-tests $T; fi; }
now() { date +%s.%N; }; took() { python3 -c "print(f'{$2-$1:5.1f}')"; }
use new; python3 $S --platform all --offsets warn > /dev/null 2>&1
old() { use old; a=$(now); python3 -m unittest discover -s scripts/engine/tests -v > $W/t 2>&1; r=$?; b=$(now); python3 $S --platform all --offsets warn --strict-since HEAD > $W/old-out 2>&1; q=$?; c=$(now); echo "row: main,    $1: tests $(took $a $b) s + check $(took $b $c) s = $(took $a $c) s (exits $r $q)"; }
new() { use new; a=$(now); SINCE=HEAD RUN_CHECKER_TESTS=true bash --noprofile --norc -eo pipefail probe-series/new-step.txt > $W/new-all 2>&1; r=$?; b=$(now); python3 $S --platform all --offsets warn --strict-since HEAD > $W/new-out 2>&1; q=$?; c=$(now); echo "row: this PR, $1: both at once $(took $a $b) s (exit $r); check alone $(took $b $c) s (exit $q)"; }
for i in 1 2 3; do if ((i % 2)); then old $i; new $i; else new $i; old $i; fi; done
cmp -s $W/old-out $W/new-out && echo "row: the check prints the same, $(wc -l < $W/new-out) lines" || { echo "row: OUTPUT DIFFERS"; diff $W/old-out $W/new-out | head -8 | cut -c1-200 | sed 's/^/row:   /'; }
use new; mv ~/.cache/ardia $W/cache; for i in 1 2; do rm -rf ~/.cache/ardia; python3 $S --platform all --offsets warn > $W/cold 2>&1; echo "row: empty cache, $i: exit $? $(tail -1 $W/cold | cut -c1-60)"; done; exit 0
