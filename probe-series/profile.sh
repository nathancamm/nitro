#!/usr/bin/env bash
S=scripts/engine/series-zero-fuzz.py; P=scripts/engine/series-base-pack.py; T=$(mktemp -d); t() { a=$(date +%s.%N); "${@:2}" > $T/o 2>&1; r=$?; b=$(date +%s.%N); echo "row: $1: $(python3 -c "print(f'{$b-$a:.1f}')") s, exit $r"; }
cp $P $T/new; python3 $S --platform all --offsets warn > /dev/null 2>&1
for i in 1 2 3; do cp probe-series/main-pack.txt $P; t "main, check, $i" python3 $S --platform all --offsets warn; cp $T/o $T/old; cp $T/new $P; t "read once, check, $i" python3 $S --platform all --offsets warn; done
cmp -s $T/o $T/old && echo "row: same output, $(wc -l < $T/o) lines" || diff $T/o $T/old | head -5
python3 probe-series/profile.py all | head -8
t "all of its tests" python3 -m unittest discover -s scripts/engine/tests
cat > $T/slow.py <<'Q'
import collections, sys, time, unittest
class R(unittest.TextTestResult):
    def startTest(self, t): self.at = time.perf_counter(); super().startTest(t)
    def stopTest(self, t): spent.append((time.perf_counter() - self.at, t.id())); super().stopTest(t)
spent = []; suite = unittest.defaultTestLoader.discover("scripts/engine/tests"); unittest.TextTestRunner(resultclass=R, stream=open("/dev/null", "w")).run(suite)
by = collections.Counter()
for s, n in spent: by[n.split(".")[0]] += s
[print(f"row:   {s:6.2f} s {n}") for n, s in by.most_common(8)]; [print(f"row:     {s:6.2f} s {n}") for s, n in sorted(spent)[::-1][:9]]
Q
python3 $T/slow.py
