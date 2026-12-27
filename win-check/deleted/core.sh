#!/usr/bin/env bash
export CARGO_TERM_COLOR=never
( bash win-check/lints.sh > /tmp/lints.out 2>&1; echo $? > /tmp/lints.code ) & lints=$!
echo "== clippy"; cargo clippy --locked -p ardia-mobile-store -p ardia-mobile --all-targets -- -D warnings 2>&1 | grep -E '^(error|warning)' -A8 | head -40; a=${PIPESTATUS[0]}
echo "== tests"; cargo test --locked --no-fail-fast -p ardia-mobile-store -p ardia-mobile 2>&1 | grep -E '^test result|FAILED|panicked|^error|saved_file' | head -40; b=${PIPESTATUS[0]}
echo "== counter-checks"; if [ $b = 0 ]; then python3 win-check/deleted/counter.py; e=$?; else e=1; fi
wait $lints; f=$(cat /tmp/lints.code); cat /tmp/lints.out
echo "results: clippy=$a tests=$b counter=$e lints=$f"; exit $(( (a+b+e+f) > 0 ))
