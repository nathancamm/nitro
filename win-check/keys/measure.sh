#!/usr/bin/env bash
export CARGO_TERM_COLOR=never KEY_SEEDS=${1:-1000}
T=crates/ardia-sync/src/adapters/pinned/shared_key_tests.rs
K=crates/ardia-state/src/actions/pin_keys/key_owners.rs
cp $T /tmp/t.kept
cp $K /tmp/k.kept
cat win-check/keys/measure.rs >> $T
m() {
  echo "== $1"
  local s=$SECONDS
  cargo test --locked -p ardia-sync --lib -- measure_keys --nocapture 2>&1 | grep -A6 -E '^MEASURED|^    only|^error|panicked|^test result' | cut -c1-400 | head -90
  echo "took $((SECONDS - s))"
  cp /tmp/k.kept $K
}
m "with the fix, also after sync"
sed -i 's/^    fn keep_keys_apart(&mut self, prev: &BrowserState) {$/&\n        if crate::sync_writes::writing_from_sync() { return; }/' $K
grep -c 'writing_from_sync() { return; }' $K
m "with the fix, not after sync"
sed -i 's/^        self.keep_keys_apart(prev);$//' $K
m "main"
cp /tmp/t.kept $T
