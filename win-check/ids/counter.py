import subprocess
import sys

I = "crates/ardia-sync/src/adapters/pinned/ids.rs"
CASES = [
    ("a tab with another pin is reused", " || ids.is_another_pin(t, key);", ";"),
    ("a folder that is another one is reused", " || ids.is_another_folder(s, g, key)", ""),
    ("a removed pin still counts", "            && !self.was_removed(&[PIN_TAB], held.pin_key())\n", ""),
    ("a removed folder still counts", "            && !self.was_removed(&folders, held.pin_key())\n", ""),
    ("a pin that was never synced counts as removed", "        names().any(|name| self.records.known(&name))\n            && !names()", "        !names()"),
    ("a moved folder counts as removed", "&& !names().any(|name| self.visible.contains_key(&name))", "&& names().any(|name| self.records.known(&name) && !self.visible.contains_key(&name))"),
    ("the same address is another pin", "            && !self.is_at(key, held.pin_home())\n", ""),
    ("new-tab addresses are compared as they are", "app_new_tab_address(page.to_owned())", "page.to_owned()"),
    ("the saved address isn't looked at", ".filter(|_| is_in_folder)", ".filter(|_| false)"),
    ("a leftover saved address counts outside a folder", ".filter(|_| is_in_folder)", ""),
    ("the folder's name doesn't count", '            && self.name_of(key) != Some(held.name.as_str())\n', ""),
    ("the top record's name counts for a nested folder", "[PIN_NEST_GROUP, PIN_GROUP]\n", "[PIN_GROUP, PIN_NEST_GROUP]\n"),
    ("the nested record's name counts for a folder at the top", "let is_nested = self.chain_from(Some(folder)).len() > 1;", "let is_nested = true;"),
    ("a removed folder still makes a page a member", "!self.folders_around(key).is_empty()", 'self.arrives_with(&[PIN_TAB], key, "g").is_some()'),
    ("a page in common doesn't count", "            && !self.shares_a_page(s, held, key)\n", ""),
    ("pages of nested folders don't count", "if has_one_root { inner } else { outer }", "outer"),
    ("a nested link to another root counts", "inner.last() == outer.last()", "!inner.is_empty()"),
    ("the folders in between don't count", "            chain.push(key);\n", "            chain.push(key);\n            break;\n"),
    ("a chain of folders has no end", "if chain.len() > MAX_GROUP_DEPTH {", "if false && chain.len() > MAX_GROUP_DEPTH {"),
    ("the deepest allowed folder is cut off", "if chain.len() > MAX_GROUP_DEPTH {", "if chain.len() >= MAX_GROUP_DEPTH {"),
    ("a ring of folders ends elsewhere", "chain[start..].iter().min()", "chain[start..].iter().max()"),
    ("a removed parent still counts", "            at = at.filter(is_live);\n", ""),
]
bad = [n for n, a, b in CASES if open(I).read().count(a) != 1]
if bad or "--list" in sys.argv:
    print(bad or "all patterns match")
    sys.exit(bool(bad))
for n, a, b in CASES:
    s = open(I).read()
    open(I, "w").write(s.replace(a, b))
    r = subprocess.run(["cargo", "test", "-p", "ardia-sync", "--lib", "--", "old_key_tests", "last_pin_tests", "join_claims_tests", "shared_key_tests"], capture_output=True, text=True)
    open(I, "w").write(s)
    failed = sorted({x.split()[1].split("::")[-1] for x in r.stdout.splitlines() if x.startswith("test ") and x.endswith("FAILED")})
    print(("CAUGHT  " if failed else "MISSED  " if "running " in r.stdout else "NOBUILD ") + n, failed[:3], flush=True)
    if not failed:
        bad.append(n)
        print("\n".join(x for x in r.stderr.splitlines() if x.startswith("error"))[:400])
sys.exit(bool(bad))
