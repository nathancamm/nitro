#!/usr/bin/env bash
export CARGO_TERM_COLOR=never
show() { grep -E '^test result|FAILED|panicked|left:|right:|^error|^ *-->' | head -40; }
( bash win-check/lints.sh > /tmp/lints.out 2>&1; echo $? > /tmp/lints.code ) & lints=$!
echo "== rule"; cargo test --locked -p ardia-sync-merge --lib -- title_rest 2>&1 | grep -E '^test |panicked|left:|right:|^error|^ *-->'; t=${PIPESTATUS[0]}; [ $t = 0 ] || exit 1
echo "== clippy"; cargo clippy --locked -p ardia-sync-merge -p ardia-sync -p ardia-mobile-sync --all-targets -- -D warnings 2>&1 | show; a=${PIPESTATUS[0]}
echo "== all"; cargo test --locked --no-fail-fast -p ardia-sync-merge -p ardia-sync -p ardia-mobile-sync 2>&1 | show; b=${PIPESTATUS[0]}
echo "== state"; cargo test --locked -p ardia-state --test integration sync_ 2>&1 | show; d=${PIPESTATUS[0]}
echo "== counter-checks"; if [ $b = 0 ]; then python3 win-check/titles/counter.py; e=$?; else echo "skipped, tests are red"; e=1; fi
wait $lints; f=$(cat /tmp/lints.code); cat /tmp/lints.out
echo "results: clippy=$a tests=$b state=$d counter=$e lints=$f"; exit $(( (a+b+d+e+f) > 0 ))
