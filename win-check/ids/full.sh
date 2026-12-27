#!/usr/bin/env bash
B=crates/ardia-sync/src/adapters/pinned
bash win-check/ids/move.sh; a=$?
cp $B/{ids,old_key_tests}.rs /tmp/; export CARGO_TERM_COLOR=never KEY_SEEDS=1
python3 - <<'PY' || exit 1
p="crates/ardia-sync/src/adapters/pinned/old_key_tests.rs"; s=open(p).read(); k="holding.min_by_key(|g| g.tab_ids.len())"; assert s.count(k)==1
open(p,"w").write(s.replace(k,"holding.max_by_key(|g| ardia_state::groups::depth(&s.groups, g.id.as_str()))"))
PY
python3 win-check/ids/compare.py && cat win-check/ids/apart.rs >> $B/old_key_tests.rs
cargo test --locked -p ardia-sync --lib -- rules_apart --nocapture > /tmp/apart.txt 2>&1; b=$?
grep -A9 -E '^error' /tmp/apart.txt | head -30; grep -E '^APART|^  (A|B|C|the|steps) |panicked' /tmp/apart.txt | sed 's/https:..//g' | cut -c1-600
cp /tmp/{ids,old_key_tests}.rs $B/; echo "full: move=$a apart=$b"; exit $(( (a+b) > 0 ))
