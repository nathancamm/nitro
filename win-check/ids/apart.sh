#!/usr/bin/env bash
export CARGO_TERM_COLOR=never KEY_SEEDS=1; B=crates/ardia-sync/src/adapters/pinned
python3 win-check/ids/compare.py && cat win-check/ids/apart.rs >> $B/old_key_tests.rs
cargo test --locked -p ardia-sync --lib -- rules_apart --nocapture > /tmp/apart.txt 2>&1; a=$?
grep -A9 -E '^error' /tmp/apart.txt | head -40; grep -E '^APART|^  (A|B|C|the|steps) |^test result|panicked' /tmp/apart.txt | sed 's/https:..//g' | cut -c1-700; exit $a
