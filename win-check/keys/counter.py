import subprocess,sys
K="crates/ardia-state/src/actions/pin_keys/key_owners.rs"
CASES=[("nothing keeps the keys apart",K,"        self.keep_keys_apart(prev);\n",""),
 ("a loaded session is not looked at",K,"        self.keep_keys_apart(empty);\n",""),
 ("folders are left out",K,"            self.keep_group_keys_apart(prev);\n",""),
 ("tabs are left out",K,"        self.keep_tab_keys_apart(prev, same_groups);\n",""),
 ("the newcomer takes the key",K,"            copies.iter().any(|h| h.had_key),\n","            !copies.iter().any(|h| h.had_key),\n"),
 ("sync does not keep the pin's key",K,"had_key: !from_sync && was(t).is_some()","had_key: was(t).is_some()"),
 ("a shared Top App loses its key",K,"            copies.iter().any(|h| h.in_other_profiles),\n",""),
 ("copies of one pin are split",K,"let mut entries = vec![pins];","let mut entries: Vec<Vec<_>> = pins.into_iter().map(|h| vec![h]).collect();"),
 ("shared tabs are split",K,"    if open_is_shared {","    if false && open_is_shared {"),
 ("a used id is taken as a key",K,"own.filter(|id| !used.contains(&(profile.clone(), id.clone())));","own.filter(|_| true);"),
 ("a key given out is not noted",K,"    used.insert((profile.clone(), key.clone()));\n",""),
 ("pages that leave a folder are not looked at",K,"            ids.extend(members.symmetric_difference(&before).cloned());\n","            let _ = before;\n"),
 ("moved tabs are not looked at",K,"            None => t.pin_key.is_some() || prev.tabs.contains_key(&t.id),","            None => false,"),
 ("unpinned tabs are not looked at",K,"            Some(was) => was.pin.is_some() != t.pin.is_some(),","            Some(_) => false,"),
]
bad=[n for n,f,a,b in CASES if open(f).read().count(a)!=1]
if bad or "--list" in sys.argv: print(bad or "all patterns match"); sys.exit(bool(bad))
for n,f,a,b in CASES:
    s=open(f).read(); open(f,"w").write(s.replace(a,b)); failed=set(); built=False
    quick=["shared_keys","leftover_top_app_tab","shared_tabs","shared_ungroup"]
    for cmd in (["cargo","test","-p","ardia-state","--test","integration","--",*quick],["cargo","test","-p","ardia-sync","--lib","--","shared_key_tests"],["cargo","test","-p","ardia-state","--test","integration","--","action_sequences"]):
        r=subprocess.run(cmd,capture_output=True,text=True); built|="running " in r.stdout
        failed|={l.split()[1].split("::")[-1] for l in r.stdout.splitlines() if l.startswith("test ") and l.endswith("FAILED")}
        if failed or not built: break
    open(f,"w").write(s)
    print(("CAUGHT  " if failed else "MISSED  " if built else "NOBUILD ")+n,sorted(failed)[:3],flush=True)
    if not failed: bad.append(n); print("\n".join(l for l in r.stderr.splitlines() if l.startswith("error"))[:400])
sys.exit(bool(bad))
