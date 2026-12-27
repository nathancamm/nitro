
const SITE: &str = "http://127.0.0.1:47321";

fn titled(m: &Mac, tab: &TabId, url: &str, title: &str) {
    let update = ardia_state::actions::PageUpdate {
        url: Some(url.to_owned()),
        title: Some(title.to_owned()),
        ..Default::default()
    };
    let tab = tab.clone();
    m.store.dispatch(Action::UpdatePage { tab, update }).unwrap();
}

fn saved(m: &Mac, to: &std::path::Path) {
    m.engine.shutdown();
    let done = std::process::Command::new("cp").arg("-a").arg(m.data.path()).arg(to).status();
    assert!(done.unwrap().success());
    let session = m.store.snapshot().to_session_value().to_string();
    std::fs::write(to.join("session.json"), session).unwrap();
}

#[test]
fn seed_three_computers() {
    let root = std::path::PathBuf::from(std::env::var("SEED_ROOT").unwrap());
    let folders = ["first", "second"].map(|name| {
        let folder = root.join(name);
        std::fs::create_dir_all(&folder).unwrap();
        pstr(&folder)
    });
    let [first, second] = &folders;
    let page = |name: &str| format!("{SITE}/{name}");
    let macs = [mac("Computer A"), mac("Computer B"), mac("Computer C")];
    let [a, b, c] = &macs;
    for m in &macs {
        let window = open_win(&m.store, &default_profile(), Some(&page("notes")));
        let notes = m.store.snapshot().windows[&window].tab_ids[0].clone();
        titled(m, &notes, &page("notes"), "Notes");
        if m.name == "Computer C" {
            continue;
        }
        let mail = open(m, &window, &page("mail"));
        titled(m, &mail, &page("mail"), "Mail");
        edit(m, Action::SetPin { tab: mail, pin: Some(TabPin::Row) });
        let docs = open(m, &window, &page("docs"));
        titled(m, &docs, &page("docs"), "Docs");
        edit(m, Action::GroupTabs { tabs: vec![docs], name: "Work".into(), pinned: true });
        edit(m, Action::ActivateTab { tab: notes });
    }
    b.engine.turn_on(first).unwrap();
    b.cycles(2);
    c.engine.enter_phrase(first, &b.words()).unwrap();
    settle(&[c, b]);
    b.engine.stop(false);
    c.engine.stop(false);
    let tab = pinned_tab(c, &page("mail"));
    titled(c, &tab, &page("calendar"), "Calendar");
    edit(c, Action::SetPinnedUrl { tab, url: Some(page("calendar")) });
    let s = c.store.snapshot();
    let group = s.groups.values().find(|g| g.pinned).unwrap().id.clone();
    let patch = GroupPatch { name: Some("Team".into()), ..GroupPatch::default() };
    edit(c, Action::UpdateGroup { group, patch });
    a.engine.turn_on(second).unwrap();
    a.cycles(2);
    b.engine.enter_phrase(second, &a.words()).unwrap();
    settle(&[b, a]);
    c.engine.enter_phrase(second, &a.words()).unwrap();
    for m in &macs {
        println!("SEED {} {:?}", m.name, pins(&m.store.snapshot()));
        saved(m, &root.join(m.name.rsplit(' ').next().unwrap()));
    }
}
