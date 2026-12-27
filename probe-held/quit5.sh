#!/usr/bin/env bash
set -uo pipefail
bad=0; A=crates/ardia-app/src; P='plugins:: quit hosted_desktop folder_watch hosts ipc'
cargo fmt -p ardia-app -- --check > /tmp/f.txt 2>&1 && echo "row: format ok" || { echo "row: FORMAT"; head -20 /tmp/f.txt | sed 's/^/row:   /'; bad=1; }
[ "$(uname)" = Linux ] && P=''; cargo test --locked -p ardia-app --lib -- $P > /tmp/t.txt 2>&1 || bad=1; echo "row: tests [${P:-all}] $(uname | cut -c1-6): $(grep '^test result' /tmp/t.txt | cut -c1-80)"; grep -E "^error|FAILED$|panicked" -A8 /tmp/t.txt | head -50 | cut -c1-200 | sed 's/^/row:   /'
[ "$(uname)" = Linux ] || exit $bad
grep -qE "^error: could not compile" /tmp/t.txt && { echo "row: DOES NOT COMPILE"; exit 1; }
bash probe-held/lint.sh
t() { timeout 420 cargo test --locked -p ardia-app --lib -- quit hosts closing_says a_quit work_offered no_thread > /tmp/t.txt 2>&1; echo "row: $1: $(grep '^test result' /tmp/t.txt | cut -c1-70)"; grep -E "^error|FAILED$" -A2 /tmp/t.txt | cut -c1-170 | head -8 | sed 's/^/row:   /'; }
f() { cp "$2" /tmp/k; python3 - "$2" "$3" "$4" <<'Q' || { echo "row: DOESN'T FIT $1"; bad=1; return; }
import sys
p,a,b=sys.argv[1:4]; s=open(p).read(); assert s.count(a)==1,(a,s.count(a)); open(p,"w").write(s.replace(a,b))
Q
  t "FAULT $1"; grep -q "^test result: FAILED" /tmp/t.txt && echo "row: noticed" || { echo "row: NOT NOTICED"; bad=1; }; cp /tmp/k "$2"; }
f "a stopped worker starts again" $A/plugins/v3/lane.rs '*self.door.lock() = Door::Stopped;' '{ let _ = Door::Stopped; *self.door.lock() = Door::Idle; }'
f "an unsaved journal counts as saved" $A/plugins/v3/event_journal/disk.rs 'written && !self.disk.owes()' 'written'
f "a second stop forgets the first" $A/coordinator/control_socket.rs 'self.control_socket.stop.stop_by(deadline, ||' 'OneStopAtATime::default().stop_by(deadline, ||'
t "as it is"; grep -q "^test result: ok" /tmp/t.txt || bad=1; exit $bad
