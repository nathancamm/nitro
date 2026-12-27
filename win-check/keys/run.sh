#!/usr/bin/env bash
export CARGO_TERM_COLOR=never
say() { grep -A1 -E '^test result|FAILED|panicked|^error|different entries|seed |pc-|^  *left|^  *right|of 60|minimal failing' | cut -c1-420 | head -${1:-60}; }
A=crates/ardia-state/src/actions/mod.rs
if [ "${1:-}" != after ]; then
echo "== before the fix"; cp $A /tmp/mod.kept; sed -i.bak 's/^        tx.keep_keys_apart(prev);$//' $A; rm -f $A.bak
cargo test --locked --no-fail-fast -p ardia-state --test integration -- shared_keys action_sequences 2>&1 | say 40
cargo test --locked --no-fail-fast -p ardia-sync --lib -- shared_key_tests 2>&1 | say 40
cp /tmp/mod.kept $A; touch $A
fi
echo "== clippy"; cargo clippy --locked -p ardia-state -p ardia-sync --all-targets -- -D warnings 2>&1 | grep -E '^(error|warning)' -A8 | head -60; a=${PIPESTATUS[0]}
echo "== sync"; cargo test --locked --no-fail-fast -p ardia-sync 2>&1 | say 60; b=${PIPESTATUS[0]}
echo "== state"; cargo test --locked --no-fail-fast -p ardia-state 2>&1 | say 90; c=${PIPESTATUS[0]}
bash win-check/keys/lints.sh; f=$?
bash win-check/keys/seeds.sh; g=$?
bash win-check/keys/measure.sh 1000
echo "results: clippy=$a sync=$b state=$c lints=$f seeds=$g"; exit $(( (a+b+c+f+g) > 0 ))
