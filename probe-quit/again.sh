#!/usr/bin/env bash
set -uo pipefail
[ "${GITHUB_ACTIONS:-}" = true ] || exit 1
K=$(mktemp -d); cp probe-quit/* "$K/"; git rm -rqf probe-*; S=crates/ardia-app/src/system_quit.rs; Q=crates/ardia-app/src/coordinator/quit.rs; T=crates/ardia-app/src/coordinator/quit/saving/tests.rs; bad=0
sum() { grep -h '^test result' "$1" | awk '{p+=$4; f+=$6} END {print p+0" passed, "f+0" failed"}'; }
errors() { grep -E "^error|FAILED$|panicked at" -A7 "$1" | head -36 | cut -c1-230 | sed 's/^/row:   /'; }
few() { cargo test --locked -p ardia-app --lib -- system_quit coordinator::quit > "$K/f.txt" 2>&1; }
few; c=$?; echo "row: quit tests exit $c: $(sum "$K/f.txt")"; [ $c = 0 ] || { bad=1; errors "$K/f.txt"; }
show() { cp "$T" "$K/tests.keep"; cat "$K/count.rs" >> "$T"; cargo test --locked -p ardia-app --lib -- --nocapture --test-threads=1 probe_counts > "$K/s.txt" 2>&1; echo "row: == $1"; grep -oE "SHOW .*" "$K/s.txt" | sed 's/^SHOW /row: | /' | cut -c1-330; grep -q SHOW "$K/s.txt" || errors "$K/s.txt"; cp "$K/tests.keep" "$T"; }
show after
cp "$S" "$K/s.keep"; cp "$Q" "$K/q.keep"; cp "$K/system_quit.main" "$S"; cp "$K/quit.main" "$Q"; show before; few; echo "row: main's code with the new tests: $(sum "$K/f.txt")"; grep "FAILED$" "$K/f.txt" | sort -u | sed 's/^/row:   /'; cp "$K/s.keep" "$S"; cp "$K/q.keep" "$Q"
fault() { local name=$1 file=$2; cp "$file" "$K/k"; python3 - "$file" "$3" "$4" <<'P' || { echo "row: the fault didn't apply: $name"; bad=1; return; }
import sys
p,a,b=sys.argv[1:]; s=open(p,encoding='utf-8').read(); assert s.count(a)==1,s.count(a); open(p,"w",encoding='utf-8').write(s.replace(a,b))
P
few; echo "row: -- $name: $(sum "$K/f.txt")"; grep "FAILED$" "$K/f.txt" | sort -u | sed -E 's/^test (.*::)?([a-z_0-9]+) .*/row:      fails: \2/'; grep -q "^test result: FAILED" "$K/f.txt" || { bad=1; echo "row:      NOT NOTICED"; errors "$K/f.txt"; }; cp "$K/k" "$file"; }
fault "a cancelled quit waits for a request that never comes" "$S" "None => OnSaved::Cancelled(self.cancelled())," "None => { *saved = true; OnSaved::WaitForNewer }"
scripts/gpui-checks.sh --crates ardia-app fmt lint clippy > "$K/l.txt" 2>&1; c=$?; echo "row: format, lint and clippy exit $c"; [ $c = 0 ] || { bad=1; grep -nE "^error|exceeds|✖|^Diff" -A8 "$K/l.txt" | head -30 | cut -c1-200 | sed 's/^/row:   /'; }
exit $bad
