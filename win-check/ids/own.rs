
#[test]
fn own_folder_under_an_ungrouped_one() {
    const SECOND: &str = "https://second.example/";
    let now = ardia_state::store::now_ms();
    for brings_it_back in [false, true] {
        for second_is_first in [false, true] {
            let ([stays, rejoins], folder) = two_computers();
            let tab = open(&stays, SECOND);
            let pin = Some(TabPin::Row);
            edit(&stays, Action::SetPin { tab, pin });
            settle(&[&stays, &rejoins]);
            rejoins.engine.stop(false);
            group(&rejoins, "New", vec![tab_at(&rejoins, MAIL)]);
            nest(&rejoins, "New", "Work");
            change_next(&stays, &rejoins, now);
            let work = self::folder(&stays, "Work");
            edit(&stays, Action::Ungroup { group: work });
            stays.cycles(1);
            change_next(&rejoins, &stays, now);
            if brings_it_back {
                let tabs = vec![tab_at(&rejoins, SECOND)];
                let group = self::folder(&rejoins, "Work");
                edit(&rejoins, Action::DropIntoGroup { group, tabs });
            }
            if second_is_first {
                let order = Action::MoveTabs {
                    tabs: vec![tab_at(&rejoins, SECOND)],
                    window: window(&rejoins),
                    before: Some(tab_at(&rejoins, DOCS)),
                };
                edit(&rejoins, order);
            }
            let own = pins(&rejoins.store.snapshot());
            let found = meet(&rejoins, &stays, &folder);
            println!("OWN back {brings_it_back} second first {second_is_first}: here before {own:?} | both after {found:?}");
            settle(&[&stays, &rejoins]);
            for m in [&stays, &rejoins] {
                assert_eq!(pins(&m.store.snapshot()), found, "it changes again");
            }
        }
    }
}
