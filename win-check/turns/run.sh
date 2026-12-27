#!/usr/bin/env bash
export CARGO_TERM_COLOR=never
show() { grep -E '^test result|FAILED|panicked|left:|right:|^error|^ *-->' | head -40; }
echo "== turns"; cargo test --locked -p ardia-sync-merge --lib -- turns 2>&1 | grep -E '^test |panicked|left:|right:|^error|^ *-->'; t=${PIPESTATUS[0]}; [ $t = 0 ] || exit 1
echo "== clippy"; cargo clippy --locked -p ardia-sync-merge -p ardia-sync --all-targets -- -D warnings 2>&1 | show; a=${PIPESTATUS[0]}
echo "== merge"; cargo test --locked -p ardia-sync-merge 2>&1 | show; b=${PIPESTATUS[0]}
echo "== sync and phones"; cargo test --locked -p ardia-sync -p ardia-mobile-sync 2>&1 | show; c=${PIPESTATUS[0]}
echo "== state"; cargo test --locked -p ardia-state --test integration sync_ 2>&1 | show; d=${PIPESTATUS[0]}
echo "== counter-checks"; python3 win-check/turns/counter.py; e=$?
bash win-check/lints.sh | grep -E '^[0-9]+ '; f=${PIPESTATUS[0]}
echo "results: clippy=$a merge=$b sync=$c state=$d counter=$e lints=$f"; exit $((a+b+c+d+e+f))
