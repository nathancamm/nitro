#!/usr/bin/env bash
export CARGO_TERM_COLOR=never; B=crates/ardia-sync/src/adapters/pinned; G=crates/ardia-state/src/groups.rs
( bash win-check/keys/lints.sh > /tmp/lints.txt 2>&1; echo "lints exit $?" >> /tmp/lints.txt ) & l=$!
echo "== clippy"; cargo clippy --locked -p ardia-sync -p ardia-state --all-targets -- -D warnings 2>&1 | grep -E '^(error|warning)' -A9 | head -60; a=${PIPESTATUS[0]}
echo "== tests"; cargo test --locked --no-fail-fast -p ardia-sync -p ardia-state 2>&1 | grep -A7 -E '^test result: F|FAILED|panicked|^error' | cut -c1-600 | head -90; b=${PIPESTATUS[0]}
wait $l; tail -5 /tmp/lints.txt; cargo fmt --all -- --check > /tmp/fmt 2>&1; h=$?; head -20 /tmp/fmt
echo "== faults"; python3 win-check/ids/tree_faults.py; f=$?
time_it() { cat win-check/ids/tree_time.rs >> $B/old_key_tests.rs; echo "== time: $1"; timeout 240 cargo test --locked -p ardia-sync --lib -- time_of_a_long_chain --nocapture 2>&1 | grep -E '^TIME|^error|test result|overflow' | cut -c1-200; }
mkdir -p /tmp/k; cp $B/*.rs /tmp/k/; cp $G /tmp/k-groups.rs
time_it "this change"; cp /tmp/k/*.rs $B/
cp win-check/ids/of-main/{apply,ids,mod,old_key_tests}.rs $B/; cp win-check/ids/of-main/groups.rs $G
time_it "main"; cp /tmp/k/*.rs $B/; cp /tmp/k-groups.rs $G
echo "== compare"; export KEY_SEEDS=300; cp $B/{ids,old_key_tests}.rs /tmp/; python3 win-check/ids/compare.py
cargo test --locked -p ardia-sync --lib -- compare_rules_step --nocapture 2>&1 | grep -E '^COMPARE|^error|panicked|^test result' | grep -v 'today again' | cut -c1-420 | head -30; cp /tmp/{ids,old_key_tests}.rs $B/
echo "results: clippy=$a tests=$b fmt=$h faults=$f"; exit $(( (a+b+h+f) > 0 ))
