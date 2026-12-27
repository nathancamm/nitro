#!/usr/bin/env bash
set -uo pipefail
T=$(mktemp -d); export RUNNER_TEMP=$T; N=/tmp/probe/new-tests-step.txt; D=scripts/engine/tests; echo "row: $(nproc) processors, $(python3 --version)"
t() { a=$(date +%s.%N); "${@:2}" > $T/o 2>&1; r=$?; b=$(date +%s.%N); echo "row: $1: $(python3 -c "print(f'{$b-$a:.1f}')") s, exit $r, $(grep -ahoE '^Ran [0-9]+ test' $T/o | awk '{n+=$2} END {print n}') tests"; }
old() { python3 -m unittest discover -s $D -v; }; new() { bash --noprofile --norc -eo pipefail $N; }
python3 scripts/engine/series-zero-fuzz.py --platform all --offsets warn > /dev/null 2>&1
names() { grep -aoE "^test_[a-z0-9_A-Z]+ \([A-Za-z0-9_.]+\)" $T/o | sed 's/scripts\.engine\.tests\.//' | sort > $1; }
for i in 1 2 3; do if ((i % 2)); then t "main, $i" old; names $T/n-old; t "this PR, $i" new; names $T/n-new; else t "this PR, $i" new; t "main, $i" old; fi; done
cmp -s $T/n-old $T/n-new && echo "row: the same $(wc -l < $T/n-new) test names ran" || { echo "row: NAMES DIFFER"; diff $T/n-old $T/n-new | head -6; }
printf 'import unittest\n' > $D/test_zz_empty.py; t "a file without tests" new; grep -a "::error" $T/o | sed 's/^::/row:   /'; rm $D/test_zz_empty.py
printf 'import unittest\nclass A(unittest.TestCase):\n    def test_a(self): self.fail("on purpose")\n' > $D/test_zz_bad.py; t "a failing file" new; grep -a "::error" $T/o | sed 's/^::/row:   /'; rm $D/test_zz_bad.py
printf 'import nothing_like_this\n' > $D/test_zz_import.py; t "a file that can't be imported" new; grep -a "::error" $T/o | sed 's/^::/row:   /'; rm $D/test_zz_import.py; W=.github/workflows/engine-series.yml; f() { cp $W /tmp/w; python3 - $W "$2" "$3" <<'Q' || { echo "row: DOESN'T FIT $1"; return; }
import sys
p,a,b=sys.argv[1:4]; s=open(p).read(); assert s.count(a)==1,(a,s.count(a)); open(p,"w").write(s.replace(a,b))
Q
if { node --test --test-name-pattern="engine-series.yml" scripts/ci/workflow-paths.test.mjs && node --test scripts/ci/test-files-run.test.mjs; } > /tmp/f.txt 2>&1; then echo "row: NOT NOTICED: $1"; else echo "row: noticed: $1"; fi; cp /tmp/w $W; }
f "more at once than processors, at most" 'most=$(nproc)' 'most=99'
f "one after the other" 'most=$(nproc)' 'most=1'
f "a failure is ignored" 'failed=1' 'failed=0'
f "a file without a result passes" 'echo unknown' 'echo 0'
f "a file is left out" 'files=(scripts/engine/tests/test_*.py)' 'files=(scripts/engine/tests/test_[a-v]*.py)'
f "the loop runs no tests" 'python3 -m unittest "$file" -v' 'cat "$file"'
exit 0
