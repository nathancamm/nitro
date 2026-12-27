#!/usr/bin/env bash
set -uo pipefail
bad=0; O=crates/ardia-app/src/plugins/v3/manager_ops.rs; cargo fmt -p ardia-app -- --check > /tmp/f.txt 2>&1 && echo "row: format ok" || { echo "row: FORMAT"; bad=1; }
t() { cargo test --locked -p ardia-app --lib -- hot_reload coordinator::quit > /tmp/t.txt 2>&1; echo "row: $1: $(grep '^test result' /tmp/t.txt | cut -c1-70)"; grep -E "^error|FAILED$|panicked" -A3 /tmp/t.txt | cut -c1-190 | head -8 | sed 's/^/row:   /'; }
cp $O /tmp/k; python3 - $O <<'Q' || { echo "row: DOESN'T FIT"; bad=1; }
import sys
p=sys.argv[1]; s=open(p).read(); a="        let serial = self.lifecycle.try_lock_until(deadline);\n"; assert s.count(a)==1; open(p,"w").write(s.replace(a,"        if !std::mem::replace(&mut stops, Stops::new()).ended_by(deadline) { return Closed { plugins: 1, ended: false }; }\n"+a))
Q
t "FAULT plugins are told to stop only after hot reload"; grep -q "told to stop" /tmp/t.txt && echo "row: noticed" || { echo "row: NOT NOTICED"; bad=1; }; cp /tmp/k $O
for i in 1 2 3; do t "as it is"; grep -q "^test result: ok" /tmp/t.txt || bad=1; done; bash probe-held/lint.sh; exit $bad
