#!/usr/bin/env bash
export CARGO_TERM_COLOR=never
echo "== clippy"; cargo clippy --locked -p ardia-state -p ardia-sync --all-targets -- -D warnings 2>&1 | grep -E '^(error|warning)' -A8 | head -40; a=${PIPESTATUS[0]}
echo "== sync"; cargo test --locked --no-fail-fast -p ardia-sync 2>&1 | grep -A2 -E '^test result|FAILED|panicked|^error|last_pin_tests|shared_key_tests' | cut -c1-300 | head -80; b=${PIPESTATUS[0]}
echo "== state"; cargo test --locked --no-fail-fast -p ardia-state 2>&1 | grep -A2 -E '^test result|FAILED|panicked|^error|shared_keys' | cut -c1-300 | head -90; c=${PIPESTATUS[0]}
bash win-check/keys/lints.sh; f=$?
echo "== rustfmt"; cargo fmt --all -- --check 2>&1 | head -20; h=${PIPESTATUS[0]}
echo "results: clippy=$a sync=$b state=$c lints=$f fmt=$h"
cp crates/ardia-state/tests/common/mod.rs /tmp/check.kept
for v in fix main; do echo "== open folders twice in a window: $v"; cp /tmp/check.kept crates/ardia-state/tests/common/mod.rs; python3 win-check/keys/open_folders.py $v
cargo test --locked --no-fail-fast -p ardia-state --test integration 2>&1 | grep -E 'FAILED|one open folder|^test result|^error' | cut -c1-200 | sort | uniq -c | sort -rn | head -14; done
exit $(( (a+b+c+f+h) > 0 ))
