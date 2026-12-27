#!/usr/bin/env bash
set -uo pipefail
bad=0; [ "$(uname)" = Linux ] || { bash probe-held/measure.sh; cargo test --locked -p ardia-app --lib -- plugins:: coordinator::quit hosted_desktop folder_watch > /tmp/t.txt 2>&1; r=$?; echo "row: tests here: $(grep '^test result' /tmp/t.txt | cut -c1-80)"; grep -E "^error|FAILED$|panicked" -A6 /tmp/t.txt | head -40 | cut -c1-200 | sed 's/^/row:   /'; exit $r; }
bash probe-held/whole.sh || bad=1; A=crates/ardia-app/src
t() { timeout 420 cargo test --locked -p ardia-app --lib -- coordinator::quit hot_reload hosts hosted_desktop > /tmp/t.txt 2>&1; echo "row: $1: $(grep '^test result' /tmp/t.txt | cut -c1-70)"; grep -E "^error|FAILED$|panicked" -A2 /tmp/t.txt | cut -c1-190 | head -14 | sed 's/^/row:   /'; }
f() { cp "$2" /tmp/k; python3 - "$2" "$3" "$4" <<'Q' || { echo "row: DOESN'T FIT $1"; bad=1; return; }
import sys
p,a,b=sys.argv[1:4]; s=open(p).read(); assert s.count(a)==1,(a,s.count(a)); open(p,"w").write(s.replace(a,b))
Q
  t "FAULT $1"; grep -q "^test result: FAILED" /tmp/t.txt && echo "row: noticed" || { echo "row: NOT NOTICED"; bad=1; }; cp /tmp/k "$2"; }
f "hot reload stops on the quit's own thread" $A/plugins/v3/manager_safe.rs '            hot.reload_nothing_more();' '            hot.stop(); hot.reload_nothing_more();'
f "a sync of the hosts is waited for" $A/native_messaging/linux/platform.rs 'self.active.try_lock_until(deadline)' 'Some(self.active.lock())'
f "extras are waited for without a limit" $A/coordinator/quit/extras.rs 'ended.recv_timeout(left).unwrap_or(false)' '{ let _ = left; ended.recv().unwrap_or(false) }'
f "a plugin manager that wasn't done counts as done" $A/plugins/v3/manager_ops.rs 'let ended = stopped && serial.is_some();' 'let ended = stopped || serial.is_some() || !stopped;'
bash probe-held/measure.sh; git checkout -q HEAD -- crates; t "as it is"; grep -q "^test result: ok" /tmp/t.txt || bad=1; exit $bad
