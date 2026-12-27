#!/usr/bin/env bash
export CARGO_TERM_COLOR=never KEY_SEEDS=1; B=crates/ardia-sync/src/adapters/pinned
python3 win-check/ids/compare.py && cat win-check/ids/trace.rs >> $B/old_key_tests.rs
cargo test --locked -p ardia-sync --lib -- trace_examples --nocapture > /tmp/trace.txt 2>&1; a=$?
grep -A9 -E '^error' /tmp/trace.txt | head -40; grep -E '^TRACE|^  (A|B|C|the|steps) |^test result|panicked' /tmp/trace.txt | sed 's/https:..//g' | cut -c1-900; exit $a
