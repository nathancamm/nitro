    #[test]
    fn probe_shows_what_is_left() {
        own_history_queue();
        let dir = tempfile::tempdir().unwrap();
        set_history_dir(Some(dir.path().to_path_buf()));
        let folder = history_folder("Default").unwrap();
        let file = |name: &str| folder.join(text::hex_upper(name));
        let save = |name: &str, ticket: u64| {
            saved_lists::queue_save(HistorySave {
                file: file(name),
                ticket,
                ..snapshot(&folder, "https://slept.example/")
            });
        };
        let settle = || history_queue().saved_by(std::time::Instant::now() + std::time::Duration::from_secs(5)).finished;
        let pause = || std::thread::sleep(std::time::Duration::from_millis(1500));
        println!("SHOW 1. Clearing recent data");
        refuse_history_worker(true);
        save("before", 1);
        pause();
        let cutoff = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).unwrap();
        pause();
        save("after", 2);
        refuse_history_worker(false);
        assert!(settle());
        assert!(file("before").exists() && file("after").exists());
        clear_default(Some(cutoff.as_secs_f64() * 1000.0));
        assert!(settle());
        for (name, about) in [("before", "saved before the cutoff, written after it"), ("after", "saved after the cutoff")] {
            println!("SHOW    {about}: {}", if file(name).exists() { "kept" } else { "removed" });
        }
        println!("SHOW ");
        println!("SHOW 2. Lists that can't be written at first, after quitting");
        let names = ["first", "second", "third"];
        for (ticket, name) in (3..).zip(names) {
            std::fs::create_dir_all(file(name).with_extension("partial")).unwrap();
            save(name, ticket);
        }
        assert!(settle());
        for name in ["first", "third"] {
            std::fs::remove_dir(file(name).with_extension("partial")).unwrap();
        }
        assert!(settle());
        for (name, about) in names.into_iter().zip(["can be written now", "still can't be written", "can be written now"]) {
            println!("SHOW    {name} ({about}): {}", if file(name).exists() { "on disk" } else { "not on disk" });
        }
        set_history_dir(None);
    }

