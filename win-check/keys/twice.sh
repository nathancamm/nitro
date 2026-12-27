#!/usr/bin/env bash
export CARGO_TERM_COLOR=never KEY_SEEDS=${1:-1000}
T=crates/ardia-sync/src/adapters/pinned/shared_key_tests.rs
K=crates/ardia-state/src/actions/pin_keys/key_owners.rs
cp $T /tmp/t.kept
cp $K /tmp/k.kept
cat win-check/keys/measure.rs >> $T
m() {
  echo "== $1"
  cargo test --locked -p ardia-sync --lib -- measure_keys --nocapture 2>&1 | grep -A6 -E '^MEASURED|^    only|^error|panicked|^test result' | cut -c1-300 | head -40
}
m "with the fix, 1"
m "with the fix, 2"
sed -i 's/^        self.keep_keys_apart(prev);$//' $K
m "main, 1"
m "main, 2"
cp /tmp/k.kept $K
cp /tmp/t.kept $T
