#!/usr/bin/env bash
set -uo pipefail
bad=0; T=scripts/windows/engine
c() { "${CXX:-c++}" -std=c++20 -Wall -Wextra -Werror -I $T/src "$1" -o /tmp/st > /tmp/c.txt 2>&1 && /tmp/st > /tmp/o.txt 2>&1; }
c $T/tests/start_settled_test.cc; r=$?; [ $r = 0 ] || { bad=1; head -12 /tmp/c.txt | sed 's/^/row:   /'; }; echo "row: every order, exit $r: $(tail -1 /tmp/o.txt)"
python3 -m unittest discover -s $T/tests > /tmp/p.txt 2>&1; r=$?; [ $r = 0 ] || bad=1; echo "row: Windows engine source tests exit $r: $(tail -3 /tmp/p.txt | tr '\n' ' ')"; grep -aE "^(FAIL|ERROR)" /tmp/p.txt | head -8 | sed 's/^/row:   /'
(cd $T && python3 -m unittest startup_background_test > /tmp/q.txt 2>&1); r=$?; [ $r = 0 ] || { bad=1; tail -8 /tmp/q.txt | sed 's/^/row:   /'; }; echo "row: start failure test exit $r: $(tail -1 /tmp/q.txt)"
f() { cp "$2" /tmp/k; python3 - "$2" "$3" "$4" <<'Q' || { echo "row: DOESN'T FIT $1"; bad=1; return; }
import sys
p,a,b=sys.argv[1:4]; s=open(p).read(); assert s.count(a)==1,(a,s.count(a)); open(p,"w").write(s.replace(a,b))
Q
  if c $T/tests/start_settled_test.cc && python3 -m unittest discover -s $T/tests -p test_start_settled.py > /dev/null 2>&1; then echo "row: NOT NOTICED: $1"; bad=1; else echo "row: noticed: $1"; fi; cp /tmp/k "$2"; }
f "a failed write counts as done" $T/src/ardia/win/start_settled.h 'written_ = written_ || write();' 'if (!written_) { write(); written_ = true; }'
f "a quit doesn't write the file any more" $T/src/ardia/win/main.cc $'  MarkExiting();\n  MarkStartSettledBeforeQuit();' '  MarkExiting();'
f "the main thread writes after 15 seconds, as before" $T/src/ardia/win/main.cc 'BindOnce(&MarkStartSettledOnWorker)' 'BindOnce(&MarkStartSettledBeforeQuit)'
f "a caller still uses the old name" $T/src/ardia/win/main.cc $'      MarkStartSettledOnWorker();\n      return;' $'      MarkStartSettled();\n      return;'
node --test scripts/gpui-invariants.test.mjs > /tmp/n.txt 2>&1; r=$?; [ $r = 0 ] || { bad=1; grep -aE "✖" /tmp/n.txt | sort -u | head | sed 's/^/row:   /'; }; echo "row: invariants exit $r"; exit $bad
