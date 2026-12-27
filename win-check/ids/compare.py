import pathlib

B = "crates/ardia-sync/src/adapters/pinned/"
p = pathlib.Path(B + "ids.rs")
s = p.read_text()
rule = "KEY_RULE.with(std::cell::Cell::get)"
a = "        held.pin_key() != key\n"
assert s.count(a) == 2
s = s.replace(a, f"        {rule} > 0\n            && held.pin_key() != key\n")
s += """
thread_local! {
    pub static KEY_RULE: std::cell::Cell<u8> = const { std::cell::Cell::new(1) };
}
"""
p.write_text(s)
t = pathlib.Path(B + "old_key_tests.rs")
t.write_text(t.read_text() + pathlib.Path("win-check/ids/compare.rs").read_text())
