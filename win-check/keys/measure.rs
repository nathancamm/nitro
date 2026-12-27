
type Entries = BTreeSet<(String, String, String, bool)>;

fn entries(s: &BrowserState) -> Entries {
    let members = pinned_group_members(&s.groups);
    let of = default_profile();
    let tabs = s.tabs.values().filter(|t| t.profile_id == of && t.url.starts_with("https"));
    let tabs = tabs.map(|t| {
        let pinned = t.pin.is_some() || members.contains(&t.id);
        let url = if pinned { t.pin_home().to_owned() } else { t.url.clone() };
        ("tab".to_owned(), t.pin_key().to_owned(), url, pinned)
    });
    let groups = s.groups.values().filter(|g| g.profile_id == of);
    let groups = groups.map(|g| ("group".to_owned(), g.pin_key().to_owned(), g.name.clone(), g.pinned));
    let aside = s.persisted.parked_pins.get(&of);
    let aside_tabs = aside.into_iter().flat_map(|park| &park.tabs).map(|t| {
        let home = t.snapshot.pinned_url.as_ref().unwrap_or(&t.snapshot.url);
        ("tab".to_owned(), t.id.clone(), home.clone(), true)
    });
    let aside_groups = aside.into_iter().flat_map(|park| &park.groups);
    let aside_groups = aside_groups.map(|g| ("group".to_owned(), g.id.clone(), g.name.clone(), true));
    tabs.chain(groups).chain(aside_tabs).chain(aside_groups).collect()
}

struct Seen {
    seed: u64,
    broke: bool,
    left: bool,
    apart: bool,
    moving: bool,
    count: usize,
    tabs: usize,
    pages: usize,
    differs: String,
    lost: Vec<String>,
}

fn play(seed: u64) -> Seen {
    let mut steps = Steps(seed.wrapping_mul(0x9E37_79B9_7F4A_7C15));
    let (folder, macs) = (tmp(), [mac("pc-a"), mac("pc-b"), mac("pc-c")]);
    for m in &macs {
        let window = open_win(&m.store, &default_profile(), Some(OTHER));
        create_profile(&m.store, "Side");
        open(m, &window, MAIL);
        open_win(&m.store, &default_profile(), Some(OTHER));
    }
    join(folder.path(), &macs[0], &[&macs[1], &macs[2]]);
    sync_open_tabs(&macs[0]);
    let all = [&macs[0], &macs[1], &macs[2]];
    settle(&all);
    let mut broke = false;
    let (mut closed, mut opened) = (BTreeSet::new(), BTreeSet::new());
    for _ in 0..30 {
        let m = &macs[steps.next(3)];
        if steps.next(3) == 0 {
            m.cycles(1);
        } else {
            let before = m.store.snapshot();
            let done = step(m, &mut steps);
            let after = m.store.snapshot();
            if done.contains("CloseTabs") {
                let gone = before.tabs.values().filter(|t| !after.tabs.contains_key(&t.id));
                closed.extend(gone.map(|t| t.url.clone()));
            }
            let new = after.tabs.values().filter(|t| t.url.contains("page-"));
            opened.extend(new.map(|t| t.url.clone()));
        }
        broke |= !shared_keys(&m.store.snapshot()).is_empty();
    }
    settle(&all);
    settle(&all);
    let look = || -> Vec<Entries> { all.iter().map(|m| entries(&m.store.snapshot())).collect() };
    let now = look();
    let left = all.iter().any(|m| !shared_keys(&m.store.snapshot()).is_empty());
    settle(&all);
    let mut differs = String::new();
    let mut there: BTreeSet<String> = BTreeSet::new();
    for m in all {
        let s = m.store.snapshot();
        there.extend(s.tabs.values().map(|t| t.url.clone()));
        let aside = s.persisted.parked_pins.values().flat_map(|park| &park.tabs);
        there.extend(aside.map(|t| t.snapshot.url.clone()));
    }
    let lost: Vec<String> = opened.iter().filter(|u| !closed.contains(*u) && !there.contains(*u)).cloned().collect();
    for i in 1..3 {
        for (one, other) in [(0, i), (i, 0)] {
            for e in now[one].difference(&now[other]).take(4) {
                differs += &format!("\n    only {} (not {}): {e:?}", all[one].name, all[other].name);
            }
        }
    }
    Seen {
        differs,
        lost,
        seed,
        broke,
        left,
        apart: now[0] != now[1] || now[1] != now[2],
        moving: now != look(),
        count: now.iter().map(BTreeSet::len).sum(),
        tabs: all.iter().map(|m| m.store.snapshot().tabs.len()).sum(),
        pages: all.iter().map(|m| {
            let s = m.store.snapshot();
            let pages: BTreeSet<_> = s.tabs.values().map(|t| (t.profile_id.clone(), t.window_id.clone(), t.url.clone())).collect();
            pages.len()
        }).sum(),
    }
}

#[test]
fn measure_keys() {
    let total: u64 = std::env::var("KEY_SEEDS").unwrap().parse().unwrap();
    let results = std::sync::Mutex::new(Vec::new());
    std::thread::scope(|scope| {
        for part in 0..8u64 {
            let results = &results;
            scope.spawn(move || {
                for seed in (1..=total).filter(|s| s % 8 == part) {
                    let seen = play(seed);
                    results.lock().unwrap().push(seen);
                }
            });
        }
    });
    let mut r = results.into_inner().unwrap();
    r.sort_unstable_by_key(|x| x.seed);
    let show = |name: &str, f: &dyn Fn(&Seen) -> bool| {
        let seeds: Vec<u64> = r.iter().filter(|x| f(x)).map(|x| x.seed).collect();
        let first = &seeds[..seeds.len().min(80)];
        println!("MEASURED {name}: {} of {} {first:?}", seeds.len(), r.len());
    };
    show("broke on the way", &|x| x.broke);
    show("still broken after settling", &|x| x.left);
    show("computers differ", &|x| x.apart);
    show("never at rest", &|x| x.moving);
    show("a page nobody closed is gone everywhere", &|x| !x.lost.is_empty());
    for x in r.iter().filter(|x| x.apart).take(6) {
        println!("MEASURED seed {} differs{}", x.seed, x.differs);
    }
    println!("MEASURED entries {} tabs {} different pages {}", r.iter().map(|x| x.count).sum::<usize>(), r.iter().map(|x| x.tabs).sum::<usize>(), r.iter().map(|x| x.pages).sum::<usize>());
}
