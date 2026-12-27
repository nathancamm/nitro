
#[test]
fn probe_new_pages() {
    let now = ardia_state::store::now_ms();
    for scene in ["moved+new in New in Work", "only new in New in Work", "new in Work", "moved+new in New at the top"] {
        for ungrouped in [false, true] {
            let ([stays, rejoins], folder) = two_computers();
            rejoins.engine.stop(false);
            let page = open(&rejoins, PLAN);
            match scene {
                "new in Work" => {
                    let group = self::folder(&rejoins, "Work");
                    edit(&rejoins, Action::DropIntoGroup { group, tabs: vec![page] });
                }
                "only new in New in Work" => group(&rejoins, "New", vec![page]),
                _ => group(&rejoins, "New", vec![tab_at(&rejoins, MAIL), page]),
            }
            if scene.ends_with("New in Work") {
                nest(&rejoins, "New", "Work");
            }
            if ungrouped {
                change_next(&stays, &rejoins, now);
                let work = self::folder(&stays, "Work");
                edit(&stays, Action::Ungroup { group: work });
                stays.cycles(1);
                change_next(&rejoins, &stays, now);
            }
            let own = pins(&rejoins.store.snapshot());
            let (path, words) = (pstr(folder.path()), stays.words());
            rejoins.engine.enter_phrase(&path, &words).unwrap();
            settle(&[&rejoins, &stays]);
            println!("PROBE {scene}, Work ungrouped elsewhere {ungrouped}: before {own:?}");
            for m in [&rejoins, &stays] {
                let s = m.store.snapshot();
                let plan: Vec<String> = s.tabs.values().filter(|t| t.url.contains("plan") || t.pin_home().contains("plan")).map(|t| format!("open, pin {:?}, loaded {}", t.pin.is_some(), t.page.has_page())).collect();
                println!("PROBE    {}: pins {:?} | PLAN {plan:?}", m.name, pins(&s));
            }
        }
    }
}
