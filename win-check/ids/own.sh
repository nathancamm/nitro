#!/usr/bin/env bash
export CARGO_TERM_COLOR=never
cat win-check/ids/own.rs >> crates/ardia-sync/src/adapters/pinned/unsent_move_tests.rs
cargo test --locked -p ardia-sync --lib -- own_folder_under_an_ungrouped_one --nocapture > /tmp/own.txt 2>&1; a=$?
grep -A9 -E '^error' /tmp/own.txt | head -40; grep -E '^OWN|panicked|left:|right:|^test result' /tmp/own.txt | sed 's/https:..//g' | cut -c1-500; exit $a
