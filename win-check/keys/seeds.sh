#!/usr/bin/env bash
export CARGO_TERM_COLOR=never
T=crates/ardia-sync/src/adapters/pinned/shared_key_tests.rs; grep -q '1..=60u64' $T || exit 2
sed -i 's/1\.\.=60u64/1..=1000u64/' $T
cargo test --locked -p ardia-sync --lib -- no_steps_on_synced 2>&1 | grep -A40 -E '^test result|[0-9] broken|^seed|^error' | cut -c1-600 | head -90; c=${PIPESTATUS[0]}; git checkout -q $T 2>/dev/null; echo "seeds $c"; exit $c
