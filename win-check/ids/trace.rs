
fn tell(name: &str, m: &Mac) {
    let s = m.store.snapshot();
    let folder = |t: &TabId| s.groups.values().filter(|g| g.tab_ids.contains(t)).map(|g| format!("{}[{} key {} pinned {}]", g.name, g.id, g.pin_key(), g.pinned)).collect::<Vec<_>>().join("+");
    println!("TRACE {name} windows {} parked {:?} choices {:?}", s.windows.len(), s.persisted.parked_pins.get(&default_profile()).map(|p| p.tabs.len()), super::choices(&s, &default_profile()));
    for t in s.tabs.values().filter(|t| !t.url.contains("other.")) {
        println!("TRACE   tab {} key {} pin {} home {:?} url {} in {}", t.id, t.pin_key(), t.pin.is_some(), t.pinned_url, t.url, folder(&t.id));
    }
    let inner = m.engine.inner.lock();
    for (scope, state) in &inner.scopes {
        for (k, r) in state.records.iter().filter(|(k, _)| k.starts_with("pin:t:") || k.starts_with("pin:g:") || k.starts_with("pinn:")) {
            println!("TRACE   record {} {k} {} by {:?} at {} base {}", &scope[..scope.len().min(8)], r.v, r.o, r.h, state.base.get(k).is_some_and(|b| *b == r.v.to_string()));
        }
    }
}

#[test]
fn trace_examples() {
    KEY_RULE.with(|r| r.set(1));
    for seed in [9700u64, 10102, 9034] {
        println!("TRACE ===== seed {seed}");
        let all = third_computer_joins(|macs| change_mail_and_work(&macs[2]));
        let path = pstr(all._folders[1].path());
        end_of(&all.macs);
        for step in steps_of(seed) {
            play(&all.macs, Some(&path), &step);
            for (n, m) in ["A", "B", "C"].iter().zip(&all.macs) {
                let s = m.store.snapshot();
                let inner = m.engine.inner.lock();
                let nested: Vec<String> = inner.scopes.values().flat_map(|st| st.records.iter().filter(|(k, _)| k.starts_with("pinn:")).map(|(k, r)| format!("{k}={} base {:?}", r.v, st.base.get(k))).collect::<Vec<_>>()).collect();
                println!("TRACE    {n} places {:?} nested {nested:?}", super::choices(&s, &default_profile()).keys().collect::<Vec<_>>());
            }
            println!("TRACE step {} {} {:?} {}: {:?} | {:?} | {:?}", step.n, ["A", "B", "C"][step.mac], step.what, PAGES[step.page], pins(&all.macs[0].store.snapshot()), pins(&all.macs[1].store.snapshot()), pins(&all.macs[2].store.snapshot()));
        }
        for (n, m) in ["A", "B", "C"].iter().zip(&all.macs) {
            tell(&format!("before settling {n}"), m);
        }
        let [a, b, c] = &all.macs;
        settle(&[a, b, c]);
        for (n, m) in ["A", "B", "C"].iter().zip(&all.macs) {
            tell(&format!("after settling {n}"), m);
        }
    }
}
