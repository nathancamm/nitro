import subprocess,sys
R="crates/ardia-sync-merge/src/title_rest.rs"; K="crates/ardia-sync/src/adapters/tabs.rs"; P="crates/ardia-mobile-sync/src/companion/adapters.rs"; Y="crates/ardia-mobile-sync/src/companion/cycle.rs"
RUN={R:["-p","ardia-sync-merge","--lib","--","title_rest"],K:["-p","ardia-sync","--lib","--","keeps_changing_its_title"]}
PHONE=["-p","ardia-mobile-sync","--test","integration","--","title_"]
CASES=[
 ("titles never rest",R,"            list.clone_from(told);\n",""),
 ("one resting title holds back another",R,"titles.iter().all(rests)","titles.iter().any(rests)"),
 ("the wait isn't noted",R,"            self.waits = true;\n",""),
 ("the desktop stops looking while a title waits",K,"(!waits).then(|| self.cx.view.state_token())","{ let _ = waits; Some(self.cx.view.state_token()) }"),
 ("the desktop forgets when a title went out",K,"titles.sent(sends, now)","titles.sent(Vec::new(), now)"),
 ("a page is held back too",R," || pages(&tabs) != pages(&told_tabs)",""),
 ("tabs with one page share a wait",R,"            *copy += 1;\n",""),
 ("the phone forgets when a title went out",P,".sent(titles, now)",".sent(Vec::new(), now)"),
 ("a failed save loses the wait",P,"let (rests, scope) = (Arc::clone(&self.titles), self.scope.clone());","let (rests, scope) = (Titles::new(Mutex::new(self.titles.lock().clone())), self.scope.clone());"),
]
bad=[n for n,f,a,b in CASES if open(f).read().count(a)!=1]
if bad or "--list" in sys.argv: print(bad or "all patterns match"); sys.exit(bool(bad))
for n,f,a,b in CASES:
    s=open(f).read(); open(f,"w").write(s.replace(a,b))
    r=subprocess.run(["cargo","test",*RUN.get(f,PHONE)],capture_output=True,text=True); open(f,"w").write(s)
    failed=sorted({l.split()[1].split("::")[-1] for l in r.stdout.splitlines() if l.startswith("test ") and l.endswith("FAILED")})
    print(("CAUGHT  " if failed else "MISSED  " if "running " in r.stdout else "NOBUILD ")+n,failed,flush=True)
    if not failed: bad.append(n); print("\n".join(l for l in r.stderr.splitlines() if l.startswith("error"))[:400])
sys.exit(bool(bad))
