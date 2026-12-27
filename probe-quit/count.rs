
#[test]
fn probe_counts_the_orders_that_go_wrong() {
    const STEPS: [Step; 5] = [Step::AsksAgain, Step::Cancels, Step::Reads, Step::LosesEvents, Step::Saves];
    std::panic::set_hook(Box::new(|_| {}));
    let mut why: std::collections::BTreeMap<String, (usize, Vec<Step>)> = Default::default();
    let mut good = 0;
    for order in 0..STEPS.len().pow(5) {
        let mut left = order;
        let mut order: Vec<Step> = (0..5).map(|_| { let step = STEPS[left % 5]; left /= 5; step }).collect();
        order.extend([Step::Saves, Step::Reads, Step::Reads]);
        let ran = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| {
            let mut quit = Agreed::to_quit_with_a_download();
            for step in &order { quit.take(*step, &order); }
            quit.ends(&order);
        }));
        match ran {
            Ok(()) => good += 1,
            Err(problem) => {
                let text = problem.downcast_ref::<String>().cloned().unwrap_or_default();
                let text = text.lines().next().unwrap_or_default().rsplit("]: ").next().unwrap_or_default().to_owned();
                why.entry(text).or_insert((0, order)).0 += 1;
            }
        }
    }
    let _ = std::panic::take_hook();
    println!("SHOW {good} of 3125 orders end right");
    for (text, (count, order)) in why { println!("SHOW   {count}: {text} (first: {order:?})"); }
    for (name, order) in [
        ("asked again, saved, then read", vec![Step::AsksAgain, Step::Saves, Step::Reads]),
        ("asked again, events lost while saving, saved", vec![Step::AsksAgain, Step::LosesEvents, Step::Saves]),
        ("cancelled, asked again, saved, then read", vec![Step::Cancels, Step::AsksAgain, Step::Saves, Step::Reads]),
    ] {
        let (app, mock) = quitting_app();
        mock.emit(system_quit_attempt("terminateRequested", "1"));
        app.pump();
        download_questions(&app);
        let id = app.quit_attempt.lock().unwrap().id;
        let mut quit = Agreed { id, app, mock, newest: 1, open: Some(1), stands: true, saved: false, asked: 0, answered: 0 };
        assert!(quit.app.system_quit.lock().app_decided(quit.id, true).is_some());
        quit.app.mark_quit_handed(quit.id);
        quit.app.hold_for_quit();
        quit.stands = false;
        let mut asked = 0;
        for step in &order {
            match step {
                Step::AsksAgain => { quit.newest += 1; let n = quit.newest.to_string(); quit.mock.emit(system_quit_attempt("terminateRequested", &n)); }
                Step::Cancels => quit.mock.emit(EngineEvent::QuitCancelled),
                Step::Reads => { quit.app.pump(); }
                Step::LosesEvents => { drop(quit.app.feed.take_counted()); quit.app.resync(); }
                Step::Saves => quit.app.answer_saved_quit(quit.id),
            }
            asked += download_questions(&quit.app).len();
        }
        println!("SHOW {name}: asked about downloads again {asked} times, answers {:?}", terminate_attempts(&quit.mock));
    }
}
