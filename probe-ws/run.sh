#!/usr/bin/env bash
set -uo pipefail
[ "${GITHUB_ACTIONS:-}" = true ] || exit 1
K=$(mktemp -d); cp probe-ws/main.rs "$K/"; git rm -rqf probe-*; H=crates/ardia-app/tests/common/window_server.rs; bad=0
harness() { cargo test --locked -p ardia-app --test macos_harnesses -- hosted_input > "$K/h.txt" 2>&1; local r=$?; echo "row: == $1 exit $r"; grep -E "handed over late|activated hosted window|hosted input result|waiting, because|answered after|^error" -A0 "$K/h.txt" | cut -c1-230 | sed 's/^/row:   /'; grep -q "^error" "$K/h.txt" && grep -E "^error" -A9 "$K/h.txt" | head -30 | cut -c1-200 | sed 's/^/row:   E /'; return $r; }
harness after || bad=1
B=$(grep -oE 'macos_harnesses[^(]*\(([^)]*)\)|\(target[^)]*macos_harnesses-[^)]*\)' "$K/h.txt" | grep -oE '\([^)]*\)' | tr -d '()' | head -1); [ -x "$B" ] && { for i in $(seq 10); do "$B" hosted_input 2>&1 | grep "hosted input result"; done | sort | uniq -c | sed 's/^/row: ten more runs: /'; } || echo "row: no harness program"
cp "$H" "$K/fixed.rs"; cp "$K/main.rs" "$H"; harness "main's helper with the new question" && { echo "row: NOT NOTICED"; bad=1; }; cp "$K/fixed.rs" "$H"
scripts/gpui-checks.sh --crates ardia-app fmt lint clippy > "$K/l.txt" 2>&1; c=$?; echo "row: format, lint and clippy exit $c"; [ $c = 0 ] || { bad=1; grep -nE "^error|exceeds|✖|^Diff" -A8 "$K/l.txt" | head -30 | cut -c1-200 | sed 's/^/row:   /'; }
exit $bad
