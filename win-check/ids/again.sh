#!/usr/bin/env bash
export CARGO_TERM_COLOR=never KEY_SEEDS=1; B=crates/ardia-sync/src/adapters/pinned
python3 - <<'PY' || exit 1
p="crates/ardia-sync/src/adapters/pinned/old_key_tests.rs"; s=open(p).read(); a="holding.min_by_key(|g| g.tab_ids.len())"; assert s.count(a)==1
open(p,"w").write(s.replace(a,"holding.max_by_key(|g| ardia_state::groups::depth(&s.groups, g.id.as_str()))"))
PY
python3 win-check/ids/compare.py && cat win-check/ids/apart.rs >> $B/old_key_tests.rs
run() { cargo test --locked -p ardia-sync --lib -- rules_apart --nocapture > /tmp/apart.txt 2>&1; echo "== $1: $?"; grep -A9 -E '^error' /tmp/apart.txt | head -30; grep -E '^APART|^  (A|B|C|the|steps) |panicked' /tmp/apart.txt | sed 's/https:..//g' | cut -c1-600; }
run "with the repair"
python3 - <<'PY' || exit 1
B="crates/ardia-sync/src/adapters/pinned/"
for f,a,b in [("claims.rs","with_unsent_moves(s, profile, visible, records);","Cow::Borrowed(visible);"),("apply.rs"," && !standalone.contains(*id)",""),("mod.rs","    s.groups = Arc::new(ardia_state::groups::leave_groups(&s.groups, &gone));\n","    let _: std::collections::HashSet<ardia_state::TabId> = gone;\n")]:
    s=open(B+f).read(); assert s.count(a)==1,(f,s.count(a)); open(B+f,"w").write(s.replace(a,b))
PY
run "without the repair"
