#!/usr/bin/env bash
set -uo pipefail
[ "${GITHUB_ACTIONS:-}" = true ] || exit 1
git rm -rqf probe-*; bad=0
show() { grep -h '^test result' /tmp/t.txt | awk '{p+=$4; f+=$6} END {print p+0" passed, "f+0" failed"}'; }
cargo test --locked --no-fail-fast -p ardia-engine -p ardia-app > /tmp/t.txt 2>&1; c=$?; echo "row: tests exit $c: $(show)"; [ $c = 0 ] || { bad=1; grep -E "^error|FAILED$|panicked" -A7 /tmp/t.txt | head -30 | cut -c1-200 | sed 's/^/row:   /'; }
sed -i 's/NewBrowserWindow::Use(_) if placed =>/NewBrowserWindow::Use(_) if placed \&\& false =>/' crates/ardia-engine/src/policy.rs; git diff --quiet -- crates/ardia-engine/src/policy.rs && { echo "row: the fault didn't apply"; bad=1; }
cargo test --locked -p ardia-engine --lib -- a_window_asked_for_at_a_place > /tmp/t.txt 2>&1; grep -q "^test result: FAILED" /tmp/t.txt && echo "row: noticed: a placed window joins the front one, as before" || { echo "row: NOT NOTICED"; bad=1; }
git checkout -q -- crates/ardia-engine/src/policy.rs
scripts/gpui-checks.sh --crates ardia-app,ardia-engine fmt lint clippy > /tmp/l.txt 2>&1; c=$?; echo "row: format, lint and clippy exit $c"; [ $c = 0 ] || { bad=1; grep -nE "^error|exceeds|✖|^Diff" -A7 /tmp/l.txt | head -30 | cut -c1-220 | sed 's/^/row:   /'; }
exit $bad
