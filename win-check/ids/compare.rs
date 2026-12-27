
use super::ids::KEY_RULE;

struct Dice(u64);

impl Dice {
    fn next(&mut self, below: usize) -> usize {
        self.0 ^= self.0 << 13;
        self.0 ^= self.0 >> 7;
        self.0 ^= self.0 << 17;
        usize::try_from(self.0 % below as u64).unwrap()
    }
}

#[derive(Clone, Debug)]
enum Do {
    Sync,
    Pin,
    Unpin,
    Group,
    Leave,
    Ungroup,
    Rename,
    Address,
    Open,
    Close,
    Window,
    Rejoin,
    Nest,
}

#[derive(Clone, Debug)]
struct Step {
    mac: usize,
    what: Do,
    page: usize,
    folder: usize,
    n: usize,
}

fn steps_of(seed: u64) -> Vec<Step> {
    steps_from(seed.wrapping_mul(0x9E37_79B9_7F4A_7C15), 24, 0)
}

fn away_of(seed: u64) -> Vec<Step> {
    steps_from(seed.wrapping_mul(0xD1B5_4A32_D192_ED03), 6, 100)
}

fn steps_from(start: u64, count: usize, first: usize) -> Vec<Step> {
    let mut dice = Dice(start);
    (first..first + count)
        .map(|n| Step {
            mac: dice.next(3),
            what: match dice.next(25) {
                0..=6 => Do::Sync,
                7 | 8 => Do::Pin,
                9 | 10 => Do::Unpin,
                11 | 12 => Do::Group,
                13 => Do::Leave,
                14 => Do::Ungroup,
                15 => Do::Rename,
                16 | 17 => Do::Address,
                18 => Do::Open,
                19 => Do::Close,
                20 => Do::Window,
                21 => Do::Rejoin,
                _ => Do::Nest,
            },
            page: dice.next(6),
            folder: dice.next(3),
            n,
        })
        .collect()
}

const PAGES: [&str; 6] = [
    MAIL,
    DOCS,
    CHANGED,
    "https://one.example/",
    "https://two.example/",
    "https://three.example/",
];

fn dispatch(m: &Mac, action: Action) {
    let before = m.store.snapshot();
    if m.store.dispatch(action).is_ok() {
        m.engine.note_pin_choices(&before, &m.store.snapshot());
    }
}

fn play(macs: &[Mac; 3], path: Option<&str>, step: &Step) {
    let m = &macs[step.mac];
    let s = m.store.snapshot();
    let profile = default_profile();
    let window = s.main_window_for(Some(&profile)).cloned();
    let listed = window.iter().flat_map(|w| s.windows[w].tab_ids.iter());
    let page = PAGES[step.page];
    let of_page = |t: &&TabId| {
        let t = &s.tabs[*t];
        t.profile_id == profile && (t.pin_home() == page || t.url == page)
    };
    let members = pinned_group_members(&s.groups);
    let is_pin = |t: &&TabId| s.tabs[*t].pin.is_some() || members.contains(*t);
    let pin = listed.clone().find(|t| of_page(t) && is_pin(t));
    let tab = pin.or_else(|| listed.clone().find(of_page)).cloned();
    let folders: Vec<_> = s
        .groups
        .values()
        .filter(|g| g.pinned && Some(&g.window_id) == window.as_ref())
        .collect();
    let mut names: Vec<_> = folders.iter().map(|g| (g.name.clone(), g.id.clone())).collect();
    names.sort();
    let folder = names.get(step.folder).map(|(_, id)| id.clone());
    match (&step.what, tab, folder) {
        (Do::Sync, ..) => {
            if path.is_some() {
                m.cycles(1);
            }
        }
        (Do::Pin, Some(tab), _) => dispatch(m, Action::SetPin { tab, pin: Some(TabPin::Row) }),
        (Do::Unpin, Some(tab), _) => dispatch(m, Action::SetPin { tab, pin: None }),
        (Do::Group, Some(tab), Some(group)) => {
            dispatch(m, Action::DropIntoGroup { group, tabs: vec![tab] });
        }
        (Do::Group, Some(tab), None) => {
            let name = format!("Folder {}", step.n);
            dispatch(m, Action::GroupTabs { tabs: vec![tab], name, pinned: true });
        }
        (Do::Leave, Some(tab), _) => dispatch(m, Action::RemoveFromGroups { tabs: vec![tab] }),
        (Do::Nest, _, Some(group)) => {
            let parent = names.get(step.page).map(|(_, id)| id.clone());
            let parent = parent.filter(|parent| *parent != group);
            dispatch(m, Action::MoveGroup { group, before: None, pinned: true, parent });
        }
        (Do::Ungroup, _, Some(group)) => dispatch(m, Action::Ungroup { group }),
        (Do::Rename, _, Some(group)) => {
            let patch = GroupPatch {
                name: Some(format!("Name {}", step.n)),
                ..GroupPatch::default()
            };
            dispatch(m, Action::UpdateGroup { group, patch });
        }
        (Do::Address, Some(tab), _) => {
            let url = Some(format!("https://new-{}.example/", step.n));
            dispatch(m, Action::SetPinnedUrl { tab, url });
        }
        (Do::Open, None, _) => {
            if let Some(window) = window {
                open(m, &window, page);
            }
        }
        (Do::Close, Some(tab), _) => {
            dispatch(m, Action::CloseTabs { tabs: vec![tab], last_closes_window: false });
        }
        (Do::Window, ..) => {
            if s.windows.len() < 3 {
                open_win(&m.store, &profile, Some(OTHER));
            }
        }
        (Do::Rejoin, ..) => {
            let Some(path) = path else { return };
            let from = &macs[(step.mac + 1) % 3];
            let words = from.words();
            m.engine.stop(false);
            if step.page > 1 {
                let s = m.store.snapshot();
                let mut pinned = s.tabs.values().filter(|t| t.pin.is_some());
                if let Some(t) = pinned.next() {
                    let tab = t.id.clone();
                    let url = Some(format!("https://away-{}.example/", step.n));
                    dispatch(m, Action::SetPinnedUrl { tab, url });
                }
            }
            let _ = m.engine.enter_phrase(path, &words);
        }
        _ => {}
    }
}

#[derive(Clone, Debug, PartialEq)]
struct End {
    pins: [Vec<String>; 3],
    keys_twice: usize,
    restless: bool,
}

fn everything(s: &BrowserState) -> Vec<String> {
    let mut all = pins(s);
    if let Some(park) = s.persisted.parked_pins.get(&default_profile()) {
        for t in &park.tabs {
            let home = t.snapshot.pinned_url.as_ref().unwrap_or(&t.snapshot.url);
            let mut groups = park.groups.iter();
            let folder = groups.find(|g| Some(&g.id) == t.group_id.as_ref());
            all.push(format!("{} {home}", folder.map_or("", |g| g.name.as_str())));
        }
    }
    all.sort();
    all
}

struct Run {
    folders_lost: Vec<String>,
    joined: [Vec<String>; 3],
    lost: Vec<String>,
    twice: Vec<String>,
    end: End,
}

fn end_of(macs: &[Mac; 3]) -> End {
    let [a, b, c] = macs;
    settle(&[a, b, c]);
    let look = || macs.each_ref().map(|m| everything(&m.store.snapshot()));
    let pins = look();
    settle(&[a, b, c]);
    let mut keys_twice = 0;
    for m in macs {
        let s = m.store.snapshot();
        let mut seen = BTreeSet::new();
        let tabs = s.tabs.values();
        keys_twice += tabs.filter(|t| !seen.insert((&t.profile_id, &t.window_id, t.pin_key()))).count();
    }
    let restless = look() != pins;
    End { pins, keys_twice, restless }
}

fn run(rule: u8, start: usize, seed: u64) -> Run {
    KEY_RULE.with(|r| r.set(rule));
    let before = std::cell::RefCell::new([Vec::new(), Vec::new(), Vec::new()]);
    let all = third_computer_joins(|macs| {
        match start {
            1 => change_mail_and_work(&macs[2]),
            2 => move_mail_into_a_folder(&macs[2]),
            _ => {
                for step in away_of(seed) {
                    play(macs, None, &step);
                }
            }
        }
        *before.borrow_mut() = macs.each_ref().map(|m| everything(&m.store.snapshot()));
    });
    let joined = end_of(&all.macs).pins;
    let before = before.into_inner();
    let had: BTreeSet<&str> = before.iter().flat_map(|p| homes(p)).collect();
    let most = |home: &str| before.iter().map(|p| homes(p).iter().filter(|h| **h == home).count()).max().unwrap();
    let is = homes(&joined[0]);
    let lost = had.iter().filter(|h| !is.contains(h)).map(|h| (*h).to_owned()).collect();
    let folders = |p: &[String]| -> BTreeSet<String> { p.iter().map(|p| p.rsplit_once(' ').unwrap().0.to_owned()).collect() };
    let had_folders: BTreeSet<String> = before.iter().flat_map(|p| folders(p)).collect();
    let folders_lost = had_folders.difference(&folders(&joined[0])).cloned().collect();
    let now = |home: &str| is.iter().filter(|h| **h == home).count();
    let twice = had.iter().filter(|h| now(h) > most(h)).map(|h| (*h).to_owned()).collect();
    let path = pstr(all._folders[1].path());
    for step in steps_of(seed) {
        play(&all.macs, Some(&path), &step);
    }
    let [a, b, c] = &all.macs;
    settle(&[a, b, c]);
    let end = end_of(&all.macs);
    Run { folders_lost, joined, lost, twice, end }
}

fn homes(pins: &[String]) -> Vec<&str> {
    let mut homes: Vec<&str> = pins.iter().map(|p| p.rsplit(' ').next().unwrap()).collect();
    homes.sort_unstable();
    homes
}

#[test]
fn compare_rules_step_by_step() {
    let total: u64 = std::env::var("KEY_SEEDS").unwrap().parse().unwrap();
    let rules = [(0u8, "today"), (0, "today again"), (1, "the rule")];
    for (start, name) in [(0, "random steps while away"), (2, "C moved"), (1, "C changed")] {
        let rows = std::sync::Mutex::new(Vec::new());
        std::thread::scope(|scope| {
            for part in 0..8u64 {
                let rows = &rows;
                scope.spawn(move || {
                    for seed in (9001..=9000 + total).filter(|s| s % 8 == part) {
                        let runs = rules.map(|(rule, _)| run(rule, start, seed));
                        rows.lock().unwrap().push((seed, runs));
                    }
                });
            }
        });
        let mut rows = rows.into_inner().unwrap();
        rows.sort_by_key(|r| r.0);
        for (i, (_, rule)) in rules.iter().enumerate() {
            let count = |f: &dyn Fn(&Run, &Run) -> bool| {
                let seeds: Vec<u64> = rows.iter().filter(|(_, r)| f(&r[i], &r[0])).map(|r| r.0).collect();
                (seeds.len(), seeds.into_iter().take(9).collect::<Vec<_>>())
            };
            let apart = |e: &End| e.pins[0] != e.pins[1] || e.pins[1] != e.pins[2];
            println!("COMPARE {name} | {rule} | {} sequences | after joining: a pin lost {:?} | pinned twice {:?} | not alike {:?} | other than today {:?}",
                rows.len(), count(&|r, _| !r.lost.is_empty()), count(&|r, _| !r.twice.is_empty()),
                count(&|r, _| r.joined[0] != r.joined[1] || r.joined[1] != r.joined[2]), count(&|r, t| r.joined != t.joined));
            println!("COMPARE {name} | {rule} | after joining: a folder lost {:?} | lost, but not today {:?} | twice, but not today {:?} | a folder lost, but not today {:?}",
                count(&|r, _| !r.folders_lost.is_empty()), count(&|r, t| r.lost.iter().any(|x| !t.lost.contains(x))),
                count(&|r, t| r.twice.iter().any(|x| !t.twice.contains(x))), count(&|r, t| r.folders_lost.iter().any(|x| !t.folders_lost.contains(x))));
            println!("COMPARE {name} | {rule} | after 24 more steps: other than today though alike after joining {:?} | not alike {:?} | key twice {:?} | restless {:?}",
                count(&|r, t| r.joined == t.joined && r.end.pins != t.end.pins), count(&|r, _| apart(&r.end)),
                count(&|r, _| r.end.keys_twice > 0), count(&|r, _| r.end.restless));
        }
        let last = rules.len() - 1;
        let bad = |r: &[Run; 3]| {
            let (now, was) = (&r[last], &r[0]);
            now.lost.iter().any(|x| !was.lost.contains(x)) || now.twice.iter().any(|x| !was.twice.contains(x)) || now.folders_lost.iter().any(|x| !was.folders_lost.contains(x)) || (now.joined == was.joined && now.end.pins != was.end.pins)
        };
        for (seed, r) in rows.iter().filter(|(_, r)| bad(r)).take(if start == 0 { 6 } else { 0 }) {
            println!("CASE {name} seed {seed} lost {:?} twice {:?}\n  today {:?} -> {:?}\n  rule  {:?} -> {:?}", r[last].lost, r[last].twice, r[0].joined[0], r[0].end.pins[0], r[last].joined[0], r[last].end.pins[0]);
            if start == 0 {
                for s in away_of(*seed) {
                    println!("    {} {:?} page {} folder {} n {}", s.mac, s.what, PAGES[s.page], s.folder, s.n);
                }
            }
        }
    }
}

#[test]
fn compare_rules_two_computers() {
    for browsed in [false, true] {
        let folder = tmp();
        let path = pstr(folder.path());
        let [a, b] = [mac("pc-one"), mac("pc-two")];
        pin_and_folder(&a);
        pin_and_folder(&b);
        if browsed {
            let tab = pinned_tab(&b, DOCS);
            let update = ardia_state::actions::PageUpdate { url: Some(CHANGED.into()), ..Default::default() };
            b.store.dispatch(Action::UpdatePage { tab, update }).unwrap();
        }
        change_docs(&b);
        let before = pins(&b.store.snapshot());
        a.engine.turn_on(&path).unwrap();
        a.cycles(2);
        b.engine.enter_phrase(&path, &a.words()).unwrap();
        settle(&[&b, &a]);
        println!("COMPARE two computers, page opened at the new address {browsed}: joins with {before:?}, then {:?} and {:?}", pins(&a.store.snapshot()), pins(&b.store.snapshot()));
    }
}
