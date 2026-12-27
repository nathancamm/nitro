
#[test]
fn time_of_a_long_chain() {
    let m = mac("pc-time");
    open_win(&m.store, &default_profile(), Some(OTHER));
    let s = (*m.store.snapshot()).clone();
    for (folders, pages) in [(30, 300), (500, 50), (1000, 100), (2000, 200)] {
        let mut records = vec![(format!("{PIN_GROUP}level-0"), json!({"n": "Level 0", "pos": "a1"}))];
        for n in 1..folders {
            let folder = json!({"n": format!("Level {n}"), "p": format!("level-{}", n - 1), "pos": "a1"});
            records.push((format!("{PIN_NEST_GROUP}level-{n}"), folder));
        }
        for n in 0..pages {
            let page = json!({"u": format!("https://page-{n}.example/"), "ti": "Page", "pos": format!("a{n:05}"), "g": "level-0"});
            records.push((format!("{PIN_TAB}page-{n}"), page));
            let member = json!({"g": format!("level-{}", folders - 1), "pos": "a0"});
            records.push((format!("{PIN_NEST_TAB}page-{n}"), member));
        }
        let changed: Vec<String> = records.iter().map(|r| r.0.clone()).collect();
        let start = std::time::Instant::now();
        let after = synced(&s, &records, &changed);
        println!("TIME {folders} folders, {pages} pages: {:?}, {} folders shown", start.elapsed(), after.groups.len());
    }
}
