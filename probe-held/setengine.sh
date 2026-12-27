#!/usr/bin/env bash
set -uo pipefail
bad=0; S=crates/ardia-app/src/control_ops/settings.rs
(node --test scripts/gpui-invariants.test.mjs > /tmp/n.txt 2>&1; echo $? > /tmp/nr) &
(node --test scripts/gpui-invariants/extension-search-engines.mjs > /tmp/m.txt 2>&1; echo $? > /tmp/mr) &
cargo fmt -p ardia-app -- --check > /tmp/f.txt 2>&1 && echo "row: format ok" || { bad=1; echo "row: FORMAT"; head -12 /tmp/f.txt | sed 's/^/row:   /'; }
show() { echo "row: $1: $(grep -h '^test result' /tmp/t.txt | awk '{p+=$4; f+=$6} END {print p+0" passed, "f+0" failed"}')"; grep -E "^error|FAILED$|panicked" -A7 /tmp/t.txt | head -30 | cut -c1-200 | sed 's/^/row:   /'; }
cargo test --locked --no-fail-fast -p ardia-app > /tmp/t.txt 2>&1; grep -q "^test result: FAILED\|could not compile" /tmp/t.txt && bad=1; show "all of ardia-app"
cp $S /tmp/k; python3 - $S <<'Q' || bad=1
import sys
p=sys.argv[1]; s=open(p).read(); a="    base.extension_search_engines = before.extension_search_engines(&before.last_active_profile());\n"; assert s.count(a)==1; open(p,"w").write(s.replace(a,"    base.clone_from(&base.clone());\n"))
Q
cargo test --locked -p ardia-app --test integration -- a_search_engine_of_another_profile > /tmp/t.txt 2>&1; show "FAULT every profile's engines count, as before" | cut -c1-170 | head -8; grep -q "^test result: FAILED" /tmp/t.txt && echo "row: noticed" || { echo "row: NOT NOTICED"; bad=1; }; cp /tmp/k $S
scripts/gpui-checks.sh --crates ardia-app lint clippy > /tmp/l.txt 2>&1; r=$?; echo "row: lint and clippy exit $r"; [ $r = 0 ] || { bad=1; grep -nE "^error|exceeds|✖" -A7 /tmp/l.txt | head -30 | cut -c1-220 | sed 's/^/row:   /'; }
wait; for k in n m; do r=$(cat /tmp/${k}r); echo "row: invariants ($k) exit $r"; [ $r = 0 ] || { bad=1; grep -aE "exceeds|✖" /tmp/$k.txt | sort -u | head -6 | cut -c1-200 | sed 's/^/row:   /'; }; done; exit $bad
