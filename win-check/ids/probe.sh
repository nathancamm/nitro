#!/usr/bin/env bash
export CARGO_TERM_COLOR=never; B=crates/ardia-sync/src/adapters/pinned
cat win-check/ids/probe.rs >> $B/unsent_move_tests.rs
run() { echo "== $1"; cargo test --locked -p ardia-sync --lib -- probe_new_pages a_new_folder_keeps_its_pages --nocapture --test-threads=1 > /tmp/p.txt 2>&1; grep -A9 -E '^error' /tmp/p.txt | head -30; grep -E '^PROBE|panicked|left:|right:|^test result' /tmp/p.txt | sed 's/https:..//g' | cut -c1-420; }
mkdir -p /tmp/now; cp $B/{apply,claims,small,mod,extract,ids}.rs /tmp/now/
run "second try"
for v in first main before; do cp win-check/ids/v/$v/*.rs $B/; run $v; done
cp /tmp/now/*.rs $B/
