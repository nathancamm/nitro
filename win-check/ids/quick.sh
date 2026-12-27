#!/usr/bin/env bash
export CARGO_TERM_COLOR=never
echo "== clippy"; cargo clippy --locked -p ardia-sync --all-targets -- -D warnings 2>&1 | grep -E '^(error|warning)' -A9 | head -40; a=${PIPESTATUS[0]}
echo "== sync"; cargo test --locked --no-fail-fast -p ardia-sync 2>&1 | grep -A6 -E '^test result|FAILED|panicked|^error' | cut -c1-400 | head -60; b=${PIPESTATUS[0]}
bash win-check/keys/lints.sh; f=$?
cargo fmt --all -- --check > /tmp/fmt 2>&1; h=$?; head -20 /tmp/fmt
python3 win-check/ids/counter.py; g=$?
echo "results: clippy=$a sync=$b lints=$f fmt=$h faults=$g"; exit $(( (a+b+f+h+g) > 0 ))
