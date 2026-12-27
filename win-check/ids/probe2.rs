
fn where_is(m: &Mac, name: &str) -> String {
    let s = m.store.snapshot();
    let tab = s.tabs.values().find(|t| t.url.contains(name) || t.pin_home().contains(name));
    let Some(t) = tab else {
        return "GONE".into();
    };
    let mut around: Vec<_> = s.groups.values().filter(|g| g.tab_ids.contains(&t.id)).collect();
    around.sort_by_key(|g| depth(&s.groups, g.id.as_str()));
    let path: Vec<&str> = around.iter().map(|g| g.name.as_str()).collect();
    let kind = match (t.pin.is_some(), path.is_empty()) {
        (true, true) => "loose pin",
        (false, true) => "ORDINARY TAB",
        (true, false) => "LOOSE AND in",
        (false, false) => "in",
    };
    format!("{kind} {}", path.join("/"))
}

#[test]
fn probe_unloaded_pages() {
    let now = ardia_state::store::now_ms();
    for scene in ["moved+new in New in Work", "only new in New in Work", "new in Work"] {
        for loaded in [true, false] {
            for removed_by in ["ungroup", "earlier ungroup"] {
                let ([stays, rejoins], folder) = two_computers();
                let ungroup = || {
                    let work = self::folder(&stays, "Work");
                    edit(&stays, Action::Ungroup { group: work });
                    stays.cycles(1);
                };
                rejoins.engine.stop(false);
                if removed_by == "earlier ungroup" {
                    change_next(&stays, &rejoins, now);
                    ungroup();
                    change_next(&rejoins, &stays, now);
                }
                let page = open(&rejoins, PLAN);
                match scene {
                    "new in Work" => {
                        let group = self::folder(&rejoins, "Work");
                        edit(&rejoins, Action::DropIntoGroup { group, tabs: vec![page.clone()] });
                    }
                    "only new in New in Work" => group(&rejoins, "New", vec![page.clone()]),
                    _ => group(&rejoins, "New", vec![tab_at(&rejoins, MAIL), page.clone()]),
                }
                if scene.ends_with("New in Work") {
                    nest(&rejoins, "New", "Work");
                }
                open(&rejoins, "https://front.example/");
                if !loaded {
                    edit(&rejoins, Action::SleepTabs { tabs: vec![page.clone()] });
                }
                let is_loaded = rejoins.store.snapshot().tabs[&page].page.has_page();
                if removed_by == "ungroup" {
                    change_next(&stays, &rejoins, now);
                    ungroup();
                    change_next(&rejoins, &stays, now);
                }
                let before = where_is(&rejoins, "plan");
                let (path, words) = (pstr(folder.path()), stays.words());
                rejoins.engine.enter_phrase(&path, &words).unwrap();
                settle(&[&rejoins, &stays]);
                println!("PROBE {scene} | {removed_by} | loaded {is_loaded} | before: {before} | here: {} | other: {}", where_is(&rejoins, "plan"), where_is(&stays, "plan"));
            }
        }
    }
}
