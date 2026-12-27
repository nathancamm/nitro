import pathlib, sys
p = pathlib.Path("crates/ardia-state/tests/common/mod.rs")
s = p.read_text()
i = s.index("    check_keys(state);")
s = s[:i] + """    let mut open = HashSet::new();
    for g in state.groups.values().filter(|g| !g.pinned) {
        assert!(
            open.insert((&g.profile_id, g.pin_key(), &g.window_id)),
            "one open folder twice in a window: {}, tabs shared {}",
            g.pin_key(),
            state.settings.share_tabs_across_windows
        );
    }
""" + s[i + len("    check_keys(state);\n"):]
p.write_text(s)
if "main" in sys.argv:
    k = pathlib.Path("crates/ardia-state/src/actions/pin_keys/key_owners.rs")
    t = k.read_text()
    a = "        self.keep_keys_apart(prev);\n"
    assert t.count(a) == 1
    k.write_text(t.replace(a, ""))
