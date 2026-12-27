import subprocess,sys
D="crates/ardia-mobile-store/src/downloads.rs"
CASES=[("another row's file opens", '        if is_anothers {', '        if is_anothers && false {'),
 ('both rows get the file', 'claim(row, file) > mine)', 'claim(row, file) > mine && false)'),
 ('a similar file goes by its time again', '.any(|row| record.file_name != name || ', '.any(|row| record.file_name != name && made_during(row, file) || '),
 ('the size does not count', 'let has_size = sizes_are_sure &&', 'let has_size = false && sizes_are_sure &&'),
 ('the time does not count among equal sizes', '        (has_size, during)\n    };', '        (has_size, during.filter(|_| !has_size))\n    };'),
 ('the oldest row wins', '(row.started_ms, row.id.clone())', '(-row.started_ms, row.id.clone())'),
 ('the row itself is not told apart at the same moment', '(row.started_ms, row.id.clone())', '(row.started_ms, String::new())'),
 ('a size that may be wrong counts', 'size.filter(|_| row.expected_bytes == size)', 'size'),
 ('a size of nothing counts', '.filter(|bytes| *bytes > 0)', '.filter(|bytes| *bytes >= 0)'),
 ("another row's unsure size is not asked for", 'sure_size(record).is_some() && same_name.all(|row| sure_size(row).is_some())', 'sure_size(record).is_some() && same_name.all(|_| true)'),
 ("the row's own unsure size is not asked for", 'sure_size(record).is_some() && same_name', 'same_name'),
 ('a tidied name goes by its time only', '} else if rank != (false, false) {', '} else if rank.1 {'),
 ('a numbered file goes by its size', 'let has_size = has_size && record.file_name == name;', ''),
 ('a similar file from the time is as good as one with the size', 'alike.retain(|(rank, _)| Some(*rank) == best);', 'alike.retain(|(rank, _)| best.is_some_and(|best| rank.1 >= best.1));'),
 ('the time does not choose among files with the size', 'alike.retain(|(rank, _)| Some(*rank) == best);', 'alike.retain(|(rank, _)| best.is_some_and(|best| rank.0 == best.0));'),
 ('the first exact file wins', 'named.iter().rev().max_by_key(|(rank, _)| *rank)', 'named.first()'),
 ('the size does not choose among exact files', 'named.iter().rev().max_by_key(|(rank, _)| *rank)', 'named.iter().rev().max_by_key(|(rank, _)| rank.1)'),
 ('the time does not choose among exact files', 'named.iter().rev().max_by_key(|(rank, _)| *rank)', 'named.iter().rev().max_by_key(|(rank, _)| rank.0)'),
 ('a file whose time changed is lost', 'named.iter().rev().max_by_key', 'named.iter().rev().filter(|(rank, _)| *rank != (false, false)).max_by_key'),
 ('failed rows count', ' && row.state == DownloadState::Finished);', ');'),
 ('several alike files open', '(None, [(_, index)])', '(None, [(_, index), ..])'),
 ('an alike file from another time opens', '} else if rank != (false, false) {', '} else {'),
]
bad=[n for n,a,b in CASES if open(D).read().count(a)!=1]
if bad or "--list" in sys.argv: print(bad or "all patterns match"); sys.exit(bool(bad))
for n,a,b in CASES:
    s=open(D).read(); open(D,"w").write(s.replace(a,b))
    r=subprocess.run(["cargo","test","-p","ardia-mobile-store","--lib","--","saved_file"],capture_output=True,text=True); open(D,"w").write(s)
    failed=sorted({l.split()[1].split("::")[-1] for l in r.stdout.splitlines() if l.startswith("test ") and l.endswith("FAILED")})
    print(("CAUGHT  " if failed else "MISSED  " if "running " in r.stdout else "NOBUILD ")+n,failed,flush=True)
    if not failed: bad.append(n); print("\n".join(l for l in r.stderr.splitlines() if l.startswith("error"))[:400])
sys.exit(bool(bad))
