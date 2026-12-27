import pathlib

p = pathlib.Path("crates/ardia-sync/src/adapters/pinned/old_key_tests.rs")
s = p.read_text()


def r(a, b):
    global s
    assert s.count(a) == 1, (a, s.count(a))
    s = s.replace(a, b)


r(
    "fn settle(macs: &[&Mac]) {",
    '''fn tell(what: &str, m: &Mac) {
    let s = m.store.snapshot();
    let groups: Vec<String> = s.groups.values().map(|g| {
        let homes: Vec<&str> = g.tab_ids.iter().map(|t| s.tabs[t].pin_home()).collect();
        format!("{}[{} key {} pinned {}]{homes:?}", g.name, g.id, g.pin_key(), g.pinned)
    }).collect();
    let tabs: Vec<String> = s.tabs.values().filter(|t| !t.url.contains("other")).map(|t| {
        format!("{} key {} {} home {:?} {:?}", t.id, t.pin_key(), t.url, t.pinned_url, t.pin)
    }).collect();
    println!("TELL {what} {}\\n  {}\\n  {}", m.name, groups.join("\\n  "), tabs.join("\\n  "));
}

fn settle(macs: &[&Mac]) {''',
)
r("        for m in macs {\n            m.cycles(1);\n        }\n", '        for m in macs {\n            m.cycles(1);\n            tell("cycle", m);\n        }\n')
r("        edit(c, Action::DropIntoGroup { group, tabs });\n", '        tell("changed", c);\n        edit(c, Action::DropIntoGroup { group, tabs });\n        tell("dropped", c);\n')
r("        edit(c, Action::RemoveFromGroups { tabs });\n", '        edit(c, Action::RemoveFromGroups { tabs });\n        tell("removed", c);\n        println!("TELL ===== joins");\n')
p.write_text(s)
