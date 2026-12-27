import subprocess,sys
W="crates/ardia-sync-merge/src/scope/waits.rs"; S="crates/ardia-sync-merge/src/scope.rs"; T="crates/ardia-sync-merge/src/scope/turns.rs"; L="crates/ardia-sync/src/links/setup_wait.rs"; K="crates/ardia-sync/src/links.rs"; R="crates/ardia-sync/src/commits/replay.rs"; O="crates/ardia-sync/src/commits.rs"; B="crates/ardia-sync/src/lib.rs"; M="crates/ardia-mobile-sync/src/companion/state.rs"
MERGE=["-p","ardia-sync-merge","--lib","--","waits::"]; PAIR=["-p","ardia-sync","--lib","--","links::clock_tests"]; BACK=["-p","ardia-sync","--lib","--","settings_commit_tests::a_"]; PHONE=["-p","ardia-mobile-sync","--test","integration","--","a_corrected_clock_is_saved"]
RUN={W:MERGE,S:MERGE,T:MERGE,L:["-p","ardia-sync","--lib","--","clock"],K:PAIR,R:BACK,O:BACK,B:BACK,M:PHONE}
CASES=[
 ("nothing follows the clock",W,"            self.move_waits(moved);\n        }\n        self.runtime.clock","        }\n        self.runtime.clock"),
 ("damaged files don't follow",W,"self.damaged.values_mut().chain(pending)","pending"),
 ("downloading files don't follow",W,"self.damaged.values_mut().chain(pending)","self.damaged.values_mut()"),
 ("joining doesn't follow",W,"saved.chain(self.await_since.as_mut())","saved"),
 ("a jump while reading ends the wait",W,"        self.began.map_or(wall, |(at, passed)| {","        self.began.filter(|_| false).map_or(wall, |(at, passed)| {"),
 ("the correction is saved a round later",S,"    state.follow_clock(now(), through_sleep());\n    flush","    flush"),
 ("files are judged by the jumped clock",S,"        waits_now,\n        options.damaged_give_up,","        now,\n        options.damaged_give_up,"),
 ("going back forgets the correction",W,"        state.move_waits(live.map_or(0, |live| live.runtime.clock.unsaved));\n","        let _ = live;\n"),
 ("going back applies it twice",W,"            state.runtime.clock.unsaved = 0;\n",""),
 ("going back forgets the clock",T,"            state.runtime.clock = replaced.runtime.clock;\n",""),
 ("a setup time ahead of the clock stays",L,"        doc.setup_at = doc.setup_at.map(|at| at.min(latest));\n","        let _ = latest;\n"),
 ("the setup time moves after joining too",L,"    if doc.joining {\n        doc.setup_at = doc.setup_at.map(|at| at.saturating_add(moved));\n    }","    doc.setup_at = doc.setup_at.map(|at| at.saturating_add(moved));"),
 ("the setup time doesn't follow",L,"doc.setup_at.map(|at| at.saturating_add(moved))","doc.setup_at"),
 ("the setup time is moved a round later",K,"    move_setup(doc, app);\n    if !app.joined","    if !app.joined"),
 ("a jump after the sync ends the setup wait",L,"    let now = app.waits_now(clocks);\n","    let now = clocks.wall;\n"),
 ("the engine doesn't note what is saved",O,"                replay::note_saved(head, scopes, &mut live);\n",""),
 ("the engine goes back without the correction",B,"        restore_saved(scopes, (*head.scopes).clone());","        put_back(scopes, (*head.scopes).clone());"),
 ("going back forgets the setup time",R,"    if mine.setup_at != base.setup_at {","    if false {"),
 ("a phone doesn't save the correction",M,"                        js_json(&to_json(&s.damaged)),\n","                        s.damaged.len().to_string(),\n"),
]
bad=[n for n,f,a,b in CASES if open(f).read().count(a)!=1]
if bad or "--list" in sys.argv: print(bad or "all patterns match"); sys.exit(bool(bad))
for n,f,a,b in CASES:
    s=open(f).read(); open(f,"w").write(s.replace(a,b))
    r=subprocess.run(["cargo","test",*RUN[f]],capture_output=True,text=True); open(f,"w").write(s)
    failed=sorted({l.split()[1].split("::")[-1] for l in r.stdout.splitlines() if l.startswith("test ") and l.endswith("FAILED")})
    print(("CAUGHT  " if failed else "MISSED  " if "running " in r.stdout else "NOBUILD ")+n,failed,flush=True)
    if not failed: bad.append(n); print("\n".join(l for l in r.stderr.splitlines() if l.startswith("error"))[:400])
sys.exit(bool(bad))
