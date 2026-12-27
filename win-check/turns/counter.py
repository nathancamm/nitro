import subprocess,sys
T="crates/ardia-sync-merge/src/scope/turns.rs"; S="crates/ardia-sync-merge/src/scope.rs"
CASES=[
 ("nobody waits",S,"!state.may_write_snapshot(device, now, options)","!compaction_due(state, now, options)"),
 ("the last writer isn't first",T,"place(device) + devices.len() - first.map_or(0, place)","place(device)"),
 ("no limit",T,".min(MOST_TURNS)",""),
 ("a new snapshot keeps the old wait",T,"            .filter(|w| w.behind == behind)\n",""),
 ("the wait starts at every look",T,".map_or(clock, |w| w.since)",".map_or(clock, |_| clock)"),
 ("a reload forgets the wait",T,"replaced.and_then(|old| old.runtime.snapshot_wait.take())","replaced.and(None)"),
 ("the engine's reload forgets the wait","crates/ardia-sync/src/lib.rs","        put_back(scopes, (*head.scopes).clone());","        *scopes = (*head.scopes).clone();"),
 ("a turn is a minute too short",T,"const TURN: Millis = 2 * 60_000;","const TURN: Millis = 60_000;"),
]
bad=[n for n,f,a,b in CASES if open(f).read().count(a)!=1]
if bad or "--list" in sys.argv: print(bad or "all patterns match"); sys.exit(bool(bad))
for n,f,a,b in CASES:
    s=open(f).read(); open(f,"w").write(s.replace(a,b))
    r=subprocess.run(["cargo","test","-p","ardia-sync","--lib","--","going_back_to_the_saved_state"] if "ardia-sync/" in f else ["cargo","test","-p","ardia-sync-merge","--lib","--","turns"],capture_output=True,text=True); open(f,"w").write(s)
    failed=sorted({l.split()[1].split("::")[-1] for l in r.stdout.splitlines() if l.startswith("test ") and l.endswith("FAILED")})
    print(("CAUGHT  " if failed else "MISSED  " if "running " in r.stdout else "NOBUILD ")+n,failed,flush=True)
    if not failed: bad.append(n); print("\n".join(l for l in r.stderr.splitlines() if l.startswith("error"))[:400])
sys.exit(bool(bad))
