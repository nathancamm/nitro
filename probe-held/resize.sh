#!/usr/bin/env bash
set -uo pipefail
bad=0
python3 scripts/engine/series-zero-fuzz.py --platform all --offsets warn > /tmp/s.txt 2>&1; r=$?; [ $r = 0 ] || bad=1; echo "row: engine patches exit $r"; { grep -aiE "error|fail|offset|fuzz" /tmp/s.txt | head -12; tail -4 /tmp/s.txt; } | cut -c1-260 | sed 's/^/row:   /'
(cd engine/ardiacore-linux/tests && python3 -m unittest test_wayland_host test_app_extension_views > /tmp/p.txt 2>&1); r=$?; [ $r = 0 ] || bad=1; echo "row: engine source tests exit $r"; { grep -aE "^(FAIL|ERROR)|Error:" /tmp/p.txt | head -12; tail -3 /tmp/p.txt; } | cut -c1-260 | sed 's/^/row:   /'
cargo fmt -p ardia-app-host -p gpui_linux -- --check > /tmp/f.txt 2>&1 && echo "row: format ok" || { echo "row: FORMAT"; head -12 /tmp/f.txt | sed 's/^/row:   /'; }
cargo test --locked --no-fail-fast -p gpui_linux -p ardia-app-host > /tmp/t.txt 2>&1 || bad=1; echo "row: Rust: $(grep -h '^test result' /tmp/t.txt | awk '{p+=$4; f+=$6} END {print p+0" passed, "f+0" failed"}')"; grep -E "^error|FAILED$|panicked" -A8 /tmp/t.txt | head -40 | cut -c1-200 | sed 's/^/row:   /'
scripts/gpui-checks.sh --crates ardia-app-host lint clippy > /tmp/l.txt 2>&1; r=$?; [ $r = 0 ] || { bad=1; grep -nE "error" -A7 /tmp/l.txt | head -30 | cut -c1-220 | sed "s/^/row:   /"; grep -aE "^ *✖|exceeds|^warning" /tmp/l.txt | sort -u | head -20; tail -6 /tmp/l.txt | cut -c1-220 | sed "s/^/row:   T /"; }; echo "row: lint and clippy exit $r"; exit $bad
