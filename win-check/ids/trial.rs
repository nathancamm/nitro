
use super::apply::KEY_GUARD;

const CHANGED: &str = "https://changed.example/";
const DOCS: &str = "https://docs.example/";

fn pin_and_folder(m: &Mac, window: &WindowId) {
    let tab = open(m, window, MAIL);
    let pin = Some(TabPin::Row);
    edit(m, Action::SetPin { tab, pin });
    let tabs = vec![open(m, window, DOCS)];
    let name = "Work".to_owned();
    edit(m, Action::GroupTabs { tabs, name, pinned: true });
}

struct Three {
    macs: [Mac; 3],
    _folders: Vec<tempfile::TempDir>,
}

fn with_old_keys(change: bool) -> Three {
    let (first, second) = (tmp(), tmp());
    let macs = [mac("pc-a"), mac("pc-b"), mac("pc-c")];
    for m in &macs {
        let window = open_win(&m.store, &default_profile(), Some(OTHER));
        create_profile(&m.store, "Side");
        if m.name != "pc-c" {
            pin_and_folder(m, &window);
        }
    }
    let [a, b, c] = &macs;
    join(first.path(), b, &[c]);
    settle(&[b, c]);
    b.engine.stop(false);
    c.engine.stop(false);
    if change {
        let s = c.store.snapshot();
        let pin = s.tabs.values().find(|t| t.pin.is_some() && t.pin_home() == MAIL);
        let tab = pin.expect("Mail came to C").id.clone();
        let url = Some(CHANGED.to_owned());
        edit(c, Action::SetPinnedUrl { tab, url });
        let group = s.groups.values().find(|g| g.pinned).expect("the folder").id.clone();
        let patch = GroupPatch {
            name: Some("Team".into()),
            ..GroupPatch::default()
        };
        edit(c, Action::UpdateGroup { group, patch });
    }
    join(second.path(), a, &[b]);
    settle(&[a, b]);
    c.engine.enter_phrase(&pstr(second.path()), &a.words()).unwrap();
    settle(&[c, b, a]);
    settle(&[c, b, a]);
    Three {
        macs,
        _folders: vec![first, second],
    }
}

fn pins_of(s: &BrowserState) -> Vec<String> {
    let members = pinned_group_members(&s.groups);
    let of = default_profile();
    let mut seen = BTreeSet::new();
    let mut pins = Vec::new();
    for t in s.tabs.values().filter(|t| t.profile_id == of) {
        if (t.pin.is_some() || members.contains(&t.id)) && seen.insert(t.pin_key().to_owned()) {
            let folder = s.groups.values().filter(|g| g.pinned && g.tab_ids.contains(&t.id));
            let folder = folder.map(|g| g.name.clone()).max().unwrap_or_default();
            pins.push(format!("{folder}/{}", t.pin_home()));
        }
    }
    pins.sort();
    pins
}

fn twice(pins: &[String]) -> usize {
    pins.windows(2).filter(|w| w[0] == w[1]).count()
}

#[derive(Default)]
struct Sums {
    seeds: usize,
    broken: Vec<u64>,
    differ: Vec<u64>,
    moving: Vec<u64>,
    twice: usize,
    pins: usize,
    tabs: usize,
}

fn random(seed: u64, old_keys: Option<bool>, sums: &std::sync::Mutex<Sums>) {
    let mut steps = Steps(seed.wrapping_mul(0x9E37_79B9_7F4A_7C15));
    let three = with_old_keys(old_keys.unwrap_or(false));
    if old_keys.is_none() {
        return;
    }
    let macs = &three.macs;
    let all = [&macs[0], &macs[1], &macs[2]];
    sync_open_tabs(&macs[0]);
    settle(&all);
    for _ in 0..25 {
        let m = &macs[steps.next(3)];
        if steps.next(3) == 0 {
            m.cycles(1);
        } else {
            step(m, &mut steps);
        }
    }
    settle(&all);
    settle(&all);
    let look = || all.iter().map(|m| pins_of(&m.store.snapshot())).collect::<Vec<_>>();
    let now = look();
    settle(&all);
    let hidden = |m: &Mac| m.store.snapshot().persisted.parked_pins.contains_key(&default_profile());
    let mut sums = sums.lock().unwrap();
    sums.seeds += 1;
    if all.iter().any(|m| !shared_keys(&m.store.snapshot()).is_empty()) {
        sums.broken.push(seed);
    }
    if !all.iter().any(|m| hidden(m)) && (now[0] != now[1] || now[1] != now[2]) {
        sums.differ.push(seed);
    }
    if now != look() {
        sums.moving.push(seed);
    }
    sums.twice += now.iter().map(|p| twice(p)).sum::<usize>();
    sums.pins += now.iter().map(Vec::len).sum::<usize>();
    sums.tabs += all.iter().map(|m| m.store.snapshot().tabs.len()).sum::<usize>();
}

#[test]
fn trial_of_guards() {
    for (guard, name) in [(0, "today"), (1, "never reuse"), (2, "reuse if its record is gone")] {
        KEY_GUARD.with(|g| g.set(guard));
        for change in [true, false] {
            let three = with_old_keys(change);
            for m in &three.macs {
                println!("TRIAL {name} | changed on C {change} | {}: {:?}", m.name, pins_of(&m.store.snapshot()));
            }
        }
        for change in [true, false] {
            let sums = std::sync::Mutex::new(Sums::default());
            std::thread::scope(|scope| {
                for part in 0..8u64 {
                    let sums = &sums;
                    scope.spawn(move || {
                        KEY_GUARD.with(|g| g.set(guard));
                        for seed in (1..=600).filter(|s| s % 8 == part) {
                            random(seed, Some(change), sums);
                        }
                    });
                }
            });
            let mut s = sums.into_inner().unwrap();
            for list in [&mut s.broken, &mut s.differ, &mut s.moving] {
                list.sort_unstable();
            }
            println!(
                "TRIAL {name} | random, changed on C {change} | {} seeds | one key twice {} | pins differ {} {:?} | never at rest {} | pinned twice {} | pins {} | tabs {}",
                s.seeds, s.broken.len(), s.differ.len(), &s.differ[..s.differ.len().min(12)], s.moving.len(), s.twice, s.pins, s.tabs
            );
        }
    }
}
