#!/usr/bin/env bash
set -uo pipefail
[ "${GITHUB_ACTIONS:-}" = true ] || exit 1
K=$(mktemp -d); cp probe-history/show.rs "$K/"; git rm -rqf probe-*; bad=0; D=crates/ardia-webkit/src
sum() { grep -h '^test result' "$1" | awk '{p+=$4; f+=$6} END {print p+0" passed, "f+0" failed"}'; }
cargo test --locked -p ardia-webkit --lib -- history_tests saved_lists > /tmp/t.txt 2>&1; c=$?; echo "row: history tests exit $c: $(sum /tmp/t.txt)"; [ $c = 0 ] || { bad=1; grep -E "^error" -A8 /tmp/t.txt | head -30 | sed 's/^/row:   /'; }
scripts/gpui-checks.sh --crates ardia-webkit,ardia-app fmt lint clippy > /tmp/l.txt 2>&1; c=$?; echo "row: format, lint and clippy exit $c"; [ $c = 0 ] || { bad=1; grep -nE "^error|exceeds|✖|^Diff" -A8 /tmp/l.txt | head -40 | cut -c1-220 | sed 's/^/row:   /'; }
show() { python3 - "$K/show.rs" $D/page_safety.rs <<'Q'
import sys
add=open(sys.argv[1]).read(); p=sys.argv[2]; s=open(p,encoding='utf-8').read(); a="    fn own_history_queue() {\n"; assert s.count(a)==1; open(p,"w",encoding='utf-8').write(s.replace(a,add+a))
Q
cargo test --locked -p ardia-webkit --lib -- --nocapture --test-threads=1 probe_shows_what_is_left > /tmp/s.txt 2>&1; c=$?; echo "row: == $1 exit $c"; grep -oE "SHOW .*" /tmp/s.txt | sed 's/^SHOW /row: | /'; [ $c = 0 ] || { bad=1; grep -E "^error|panicked" -A8 /tmp/s.txt | head -20 | sed 's/^/row:   /'; }; }
show after
git fetch -q --depth 1 origin "$1" && git checkout -q -f "$1" -- $D/page_safety.rs $D/page_safety || { echo "row: no main"; exit 1; }
show before; exit $bad
