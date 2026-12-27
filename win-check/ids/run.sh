#!/usr/bin/env bash
export CARGO_TERM_COLOR=never KEY_SEEDS=${1:-300}
B=crates/ardia-sync/src/adapters/pinned
echo "== clippy"; cargo clippy --locked -p ardia-sync --all-targets -- -D warnings 2>&1 | grep -E '^(error|warning)' -A9 | head -70; a=${PIPESTATUS[0]}
echo "== sync"; cargo test --locked --no-fail-fast -p ardia-sync 2>&1 | grep -A3 -E '^test result|FAILED|panicked|^error' | cut -c1-400 | head -80; b=${PIPESTATUS[0]}
bash win-check/keys/lints.sh; f=$?
if [ $b != 0 ]; then echo "== every failing order"; cp $B/old_key_tests.rs /tmp/every.kept; python3 win-check/ids/every.py
cargo test --locked -p ardia-sync --lib -- in_every_order_of_arrivals_moves --nocapture > /tmp/every.txt 2>&1; cp /tmp/every.kept $B/old_key_tests.rs
echo "EVERY count $(grep -c '^EVERY' /tmp/every.txt)"; grep -E '^EVERY|^error' -A2 /tmp/every.txt | awk '{print length($0), $0}' | sort -n | cut -d' ' -f2- | cut -c1-420 | head -40; fi
echo "== rustfmt"; cargo fmt --all -- --check 2>&1 | head -20; h=${PIPESTATUS[0]}
echo "== without the rule"; cp $B/ids.rs /tmp/ids.kept
python3 - <<'PY'
p="crates/ardia-sync/src/adapters/pinned/ids.rs"; s=open(p).read(); a="held.pin_key() != key"; assert s.count(a)==2; open(p,"w").write(s.replace(a,"false && held.pin_key() != key"))
PY
cargo test --locked --no-fail-fast -p ardia-sync --lib -- old_key_tests 2>&1 | grep -E 'FAILED|^test result|^error' | cut -c1-200 | head -20; cp /tmp/ids.kept $B/ids.rs
echo "results: clippy=$a sync=$b lints=$f fmt=$h"
python3 win-check/ids/counter.py; g=$?
export KEY_SEEDS=600
echo "== compare"; cp $B/old_key_tests.rs /tmp/old.kept; python3 win-check/ids/compare.py
s=$SECONDS; cargo test --locked -p ardia-sync --lib -- compare_rules --nocapture 2>&1 | grep -E '^COMPARE|^CASE|^  today|^  rule|^    [0-2] |^error|panicked|^test result|^ *-->' | cut -c1-520 | grep -v 'today again .*| after joining: a folder' | head -170; echo "took $((SECONDS-s))"
cp /tmp/ids.kept $B/ids.rs; cp /tmp/old.kept $B/old_key_tests.rs; exit $(( (a+b+f+h+g) > 0 ))
