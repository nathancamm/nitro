#!/usr/bin/env bash
set -uo pipefail
T=crates/ardia-app/src/plugins/v3/hot_reload/tests.rs
m() { cp $T /tmp/keep.rs; python3 - $T "$2" <<'Q'
import sys
p,call=sys.argv[1:3]; s=open(p).read(); s+='''
#[test]
fn measured_quit() {
    for busy in [false, true] {
        let data = tempfile::tempdir().unwrap();
        let config = tempfile::tempdir().unwrap();
        plugin(data.path(), json!({}));
        let dir = data.path().join("Plugins").join(PLUGIN);
        let engine = FakeEngine::with_profiles(&["Default"]);
        let manager = manager(data.path(), config.path(), &engine, false);
        let hot = HotReloader::start(&manager);
        manager.install_hot(Arc::clone(&hot));
        let (inside, seen) = (Arc::new(AtomicBool::new(false)), Arc::new(AtomicBool::new(false)));
        let (entered, _keep) = (Arc::clone(&seen), Arc::clone(&inside));
        let (release, held) = std::sync::mpsc::channel::<()>();
        let held = Mutex::new(held);
        let watcher = Arc::new(FolderWatcher::new(Box::new(move |_| {
            entered.store(true, Ordering::Release);
            if busy { let _ = held.lock().recv_timeout(Duration::from_secs(90)); }
        })));
        watcher.watch(vec![dir.to_string_lossy().into_owned()]);
        crate::folder_watch::write_until_seen(|n| std::fs::write(dir.join("main.ts"), n.to_string()).unwrap(), || seen.load(Ordering::Acquire), "a change");
        *hot.watcher.lock() = Some(watcher);
        let asked = Instant::now();
        CALL;
        println!("measured: watcher busy {busy}: the quit waited {:.2} s", asked.elapsed().as_secs_f32());
        drop(release);
    }
}
'''.replace('CALL',call); open(p,'w').write(s)
Q
  cargo test --locked -p ardia-app --lib -- measured_quit --nocapture > /tmp/m.txt 2>&1; echo "row: $1, $(uname | cut -c1-12):"; grep -oE "measured: .*" /tmp/m.txt | sed 's/^/row:   /'; grep -E "^error" -A8 /tmp/m.txt | head -20 | sed 's/^/row:   /'; cp /tmp/keep.rs $T; }
m "with the fix, 1 s left" 'manager.shutdown_by(Instant::now() + Duration::from_secs(1))'
B=$(cat probe-held/base); git fetch -q --depth 1 origin "$B" && git checkout -q "$B" -- crates && rm -f crates/ardia-app/src/coordinator/quit/extras.rs && ! grep -q shutdown_by crates/ardia-app/src/plugins/v3/manager_ops.rs && m "main" 'manager.shutdown()' || echo "row: NO BASE"
git checkout -q HEAD -- crates
