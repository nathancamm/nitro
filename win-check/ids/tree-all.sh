#!/usr/bin/env bash
bash win-check/ids/tree.sh; a=$?
B=crates/ardia-sync/src/adapters/pinned; cp $B/{ids,old_key_tests}.rs /tmp/; export CARGO_TERM_COLOR=never KEY_SEEDS=1
python3 - <<'PY' || exit 1
p="crates/ardia-sync/src/adapters/pinned/old_key_tests.rs"; s=open(p).read(); k="holding.min_by_key(|g| g.tab_ids.len())"; assert s.count(k)==1
open(p,"w").write(s.replace(k,"holding.max_by_key(|g| ardia_state::groups::depth(&s.groups, g.id.as_str()))"))
PY
python3 win-check/ids/compare.py && cat win-check/ids/apart.rs >> $B/old_key_tests.rs
cargo test --locked -p ardia-sync --lib -- rules_apart --nocapture > /tmp/apart.txt 2>&1; b=$?
grep -A9 -E '^error' /tmp/apart.txt | head -30; grep -E '^APART|panicked' /tmp/apart.txt | cut -c1-300 | head; cp /tmp/{ids,old_key_tests}.rs $B/
echo "tree-all: tree=$a apart=$b"; exit $(( (a+b) > 0 ))
