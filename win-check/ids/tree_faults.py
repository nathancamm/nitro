import subprocess, sys
B = "crates/ardia-sync/src/adapters/pinned/"
C = [
    ("a ring is cut at another folder", "tree.rs", ".min_by_key(|i| key_of(path[*i]))", ".max_by_key(|i| key_of(path[*i]))"),
    ("deep folders are not folded", "tree.rs", "Some(above) if above.depth < MAX_GROUP_DEPTH => Node {", "Some(above) if above.depth < usize::MAX => Node {"),
    ("folders are folded one level too early", "tree.rs", "above.depth < MAX_GROUP_DEPTH", "above.depth + 1 < MAX_GROUP_DEPTH"),
    ("the outermost folder is the next one", "tree.rs", "        self.nodes.get(id).map(|node| node.root)\n", "        self.nodes.get(id).map(|node| node.parent.unwrap_or(node.root))\n"),
    ("a nested link to another root counts", "ids.rs", "root(inner).is_some() && root(inner) == root(outer)", "root(inner).is_some()"),
    ("the inner folder is not looked at", "ids.rs", "if has_one_root { inner } else { outer }", "if has_one_root { outer } else { outer }"),
    ("a removed parent still counts", "ids.rs", "parent.filter(|parent| live.contains(parent))", "parent.filter(|parent| live.contains(parent) || !parent.is_empty())"),
    ("a page may sit under another root", "apply.rs", "&& tree.root(&inner_id) == tree.root(g)", "&& tree.root(&inner_id).is_some()"),
    ("folders are placed without those around them", "apply.rs", "            at = parent;\n", "            break;\n"),
]
bad = [n for n, f, a, b in C if open(B + f).read().count(a) != 1]
if bad or "--list" in sys.argv:
    print(bad or f"{len(C)} patterns match"); sys.exit(bool(bad))
for n, f, a, b in C:
    s = open(B + f).read(); open(B + f, "w").write(s.replace(a, b))
    r = subprocess.run(["cargo", "test", "-p", "ardia-sync", "--lib", "--", "adapters::pinned", "join_claims"], capture_output=True, text=True)
    open(B + f, "w").write(s)
    hit = [x.split()[1].split("::")[-1] for x in r.stdout.splitlines() if x.startswith("test ") and x.endswith("FAILED")]
    print(("CAUGHT  " if hit else "MISSED  " if "running " in r.stdout else "NOBUILD ") + n, hit[:3], flush=True)
    if not hit:
        bad.append(n); print("\n".join(x for x in r.stderr.splitlines() if x.startswith("error"))[:300])
sys.exit(bool(bad))
