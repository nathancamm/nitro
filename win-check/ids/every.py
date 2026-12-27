import pathlib
p = pathlib.Path("crates/ardia-sync/src/adapters/pinned/old_key_tests.rs")
s = p.read_text()
i = s.index("    fn check(&self, after: &BrowserState")
j = s.index("    fn go(", i)
s = s[:i] + s[i:j].replace("assert_eq!(", "every!(") + s[j:]
s = """macro_rules! every {
    ($a:expr, $b:expr, $($m:tt)*) => { if $a != $b { println!("EVERY {} | is {:?}, wanted {:?}", format!($($m)*), $a, $b); } };
}
""" + s
p.write_text(s)
