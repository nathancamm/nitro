import pathlib

p = pathlib.Path("crates/ardia-sync/src/adapters/pinned/apply.rs")
s = p.read_text()


def r(a, b):
    global s
    assert s.count(a) == 1, (a, s.count(a))
    s = s.replace(a, b)


r(
    "    key_of_local: [HashMap<String, String>; 2],\n}\n",
    """    key_of_local: [HashMap<String, String>; 2],
    live: HashSet<String>,
}

thread_local! {
    pub static KEY_GUARD: std::cell::Cell<u8> = const { std::cell::Cell::new(0) };
}

impl Ids {
    fn is_other(&self, prefixes: &[&str], id_key: &str, key: &str) -> bool {
        id_key != key
            && match KEY_GUARD.with(std::cell::Cell::get) {
                0 => false,
                1 => true,
                _ => prefixes.iter().any(|p| self.live.contains(&format!("{p}{id_key}"))),
            }
    }
}
""",
)
r(
    "    let taken = s.tabs.get(key).is_some_and(|t| t.profile_id != *profile);\n",
    "    let taken = s.tabs.get(key).is_some_and(|t| t.profile_id != *profile || ids.is_other(&[PIN_TAB], t.pin_key(), key));\n",
)
r(
    "        .is_some_and(|g| g.profile_id != *profile || !g.pinned);\n    ids.local(true, taken, key)",
    "        .is_some_and(|g| g.profile_id != *profile || !g.pinned || ids.is_other(&[PIN_GROUP, PIN_NEST_GROUP], g.pin_key(), key));\n    ids.local(true, taken, key)",
)
r(
    "    let mut ids = Ids::default();\n",
    "    let mut ids = Ids { live: visible.keys().cloned().collect(), ..Ids::default() };\n",
)
p.write_text(s)

t = pathlib.Path("crates/ardia-sync/src/adapters/pinned/shared_key_tests.rs")
t.write_text(t.read_text() + pathlib.Path("win-check/ids/trial.rs").read_text())
