#!/usr/bin/env bash
export CARGO_TERM_COLOR=never
python3 win-check/ids/trial.py || exit 1
cargo test --locked -p ardia-sync --lib -- trial_of_guards --nocapture 2>&1 | grep -A8 -E '^TRIAL|^error|panicked|^test result' | cut -c1-500 | head -120; a=${PIPESTATUS[0]}
echo "== all sync tests with the last guard"; sed -i 's/Cell::new(0) }/Cell::new(2) }/' crates/ardia-sync/src/adapters/pinned/apply.rs
cargo test --locked --no-fail-fast -p ardia-sync --lib -- --skip trial_of_guards 2>&1 | grep -E '^test result|FAILED|panicked|^error' | cut -c1-250 | head -40
echo "trial $a"; exit $a
