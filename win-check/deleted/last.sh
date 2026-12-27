#!/usr/bin/env bash
export CARGO_TERM_COLOR=never
echo "== clippy"; cargo clippy --locked -p ardia-mobile-store -p ardia-mobile --all-targets -- -D warnings 2>&1 | grep -E '^(error|warning)' -A8 | head -40; a=${PIPESTATUS[0]}
echo "== tests"; cargo test --locked --no-fail-fast -p ardia-mobile-store 2>&1 | grep -E '^test result|FAILED|panicked|^error' | head -40; b=${PIPESTATUS[0]}
echo "core: clippy=$a tests=$b"
bash win-check/deleted/iphone.sh; c=$?
echo "all: clippy=$a tests=$b iphone=$c"; exit $((a+b+c > 0))
