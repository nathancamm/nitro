#!/usr/bin/env bash
export CARGO_TERM_COLOR=never KEY_SEEDS=${1:-1000}
B=crates/ardia-sync/src/adapters/pinned; cp $B/ids.rs /tmp/ids.kept; cp $B/old_key_tests.rs /tmp/old.kept
echo "== planted faults"; python3 win-check/ids/counter.py; a=$?
python3 win-check/ids/compare.py
cargo test --locked -p ardia-sync --lib -- compare_rules --nocapture 2>&1 | grep -E '^COMPARE|^CASE|^  today|^  rule|^    [0-2] |^error|panicked|^test result' | grep -v 'today again |.*| after joining: a folder' | cut -c1-420 | head -260
cp /tmp/ids.kept $B/ids.rs; cp /tmp/old.kept $B/old_key_tests.rs; echo "results: faults=$a"; exit $a
