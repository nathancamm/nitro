
#[test]
fn rules_apart_after_more_steps() {
    let rows = std::sync::Mutex::new(Vec::new());
    std::thread::scope(|scope| {
        for part in 0..8u64 {
            let rows = &rows;
            scope.spawn(move || {
                for seed in (9001..=11000).filter(|s| s % 8 == part) {
                    let runs = [0, 1].map(|rule| run(rule, 1, seed));
                    rows.lock().unwrap().push((seed, runs));
                }
            });
        }
    });
    let mut rows = rows.into_inner().unwrap();
    rows.sort_by_key(|r| r.0);
    let apart = |r: &Run| r.end.pins[0] != r.end.pins[1] || r.end.pins[1] != r.end.pins[2];
    let count = |f: &dyn Fn(bool, bool) -> bool| rows.iter().filter(|(_, r)| f(apart(&r[0]), apart(&r[1]))).count();
    println!("APART of {}: main {}, rule {}, both {}, only main {}, only rule {}", rows.len(), count(&|m, _| m), count(&|_, r| r), count(&|m, r| m && r), count(&|m, r| m && !r), count(&|m, r| !m && r));
    for (which, name) in [(1usize, "only rule"), (0, "only main")] {
        for (seed, r) in rows.iter().filter(|(_, r)| apart(&r[which]) && !apart(&r[1 - which])).take(7) {
            println!("APART {name} seed {seed}");
            for (m, pins) in ["A", "B", "C"].iter().zip(&r[which].end.pins) {
                println!("  {m} {pins:?}");
            }
            println!("  the other version: {:?}", r[1 - which].end.pins[0]);
            let steps: Vec<String> = steps_of(*seed).iter().filter(|s| !matches!(s.what, Do::Sync)).map(|s| format!("{}{} {:?} {} f{}", s.n, ["A", "B", "C"][s.mac], s.what, PAGES[s.page].trim_start_matches("https://").trim_end_matches(".example/"), s.folder)).collect();
            println!("  steps {}", steps.join(", "));
        }
    }
}
