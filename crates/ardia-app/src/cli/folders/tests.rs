use std::os::unix::fs::symlink;
use std::path::{Path, PathBuf};

use super::{ardia_folder_refusal, mac_data_folder};
use crate::cli::{CliOutcome, LaunchConfig, RELEASE_BUNDLE_ID, parse};
use crate::plugins::{folders::config_dir_for, programs::places_for};

const THEIRS: [&str; 6] = [
    "Library/Application Support/com.ardia.browser",
    "Library/Application Support/Ardia",
    "Library/Application Support/Ardia GPUI",
    ".local/share/ardia-gpui",
    ".local/share/ardia",
    ".config/ardia",
];

struct Machine {
    root: tempfile::TempDir,
    xdg: bool,
}

impl Machine {
    fn new() -> Self {
        let machine = Self {
            root: tempfile::tempdir().unwrap(),
            xdg: false,
        };
        for folder in THEIRS {
            std::fs::create_dir_all(machine.home().join(folder)).unwrap();
        }
        machine
    }

    fn home(&self) -> PathBuf {
        self.root.path().canonicalize().unwrap().join("home")
    }

    fn launch(&self, args: &[String], data_dir: Option<&Path>) -> (LaunchConfig, Option<String>) {
        let home = self.home();
        let env = |name: &str| match name {
            "HOME" => Some(home.display().to_string()),
            "ARDIA_DATA_DIR" => data_dir.map(|dir| dir.display().to_string()),
            "XDG_DATA_HOME" if self.xdg => Some(home.join("elsewhere").display().to_string()),
            "XDG_CONFIG_HOME" if self.xdg => Some(home.join("settings").display().to_string()),
            _ => None,
        };
        let args = std::iter::once("ardia".to_owned()).chain(args.iter().cloned());
        let CliOutcome::Run(config) = parse(args.map(std::ffi::OsString::from), &env) else {
            panic!("the command line parses");
        };
        let refusal = ardia_folder_refusal(&config, &env);
        (*config, refusal)
    }

    fn refuses(&self, folder: &Path) -> bool {
        let named = |switch: &str| vec![format!("{switch}={}", folder.display())];
        let answers = [
            self.launch(&[], Some(folder)).1,
            self.launch(&named("--data-dir"), None).1,
            self.launch(&named("--user-data-dir"), None).1,
            self.launch(&named("-user-data-dir"), None).1,
        ];
        let refused = answers.iter().flatten().count();
        assert!(
            refused == 0 || refused == answers.len(),
            "every way to name {} gets the same answer: {answers:?}",
            folder.display()
        );
        refused > 0
    }
}

#[test]
fn an_ardia_folder_is_refused_however_a_launch_names_it() {
    let machine = Machine::new();
    let home = machine.home();
    for theirs in THEIRS {
        assert!(machine.refuses(&home.join(theirs)), "{theirs}");
        assert!(
            machine.refuses(&home.join(theirs).join("Chromium/new")),
            "{theirs}"
        );
        let around = home.join(theirs).join("../nowhere/..");
        let name = Path::new(theirs).file_name().unwrap();
        assert!(machine.refuses(&around.join(name)), "{theirs}");
        std::fs::remove_dir_all(home.join(theirs)).unwrap();
        assert!(
            machine.refuses(&home.join(theirs)),
            "{theirs} isn't made for Ardia either"
        );
    }
}

#[test]
fn a_link_to_an_ardia_folder_is_refused_from_either_side() {
    let machine = Machine::new();
    let home = machine.home();
    symlink(home.join(THEIRS[0]), home.join("innocent")).unwrap();
    assert!(machine.refuses(&home.join("innocent")));
    assert!(machine.refuses(&home.join("innocent/deeper")));

    let engine_only = home.join("scratch");
    std::fs::create_dir_all(&engine_only).unwrap();
    symlink(home.join(THEIRS[0]), engine_only.join("Chromium")).unwrap();
    assert!(machine.launch(&[], Some(&engine_only)).1.is_some());

    let moved = home.join("other disk/profile");
    std::fs::create_dir_all(&moved).unwrap();
    std::fs::remove_dir(home.join(THEIRS[3])).unwrap();
    symlink(&moved, home.join(THEIRS[3])).unwrap();
    assert!(machine.refuses(&moved));
}

#[test]
fn another_letter_case_is_the_same_folder_only_on_a_mac() {
    let machine = Machine::new();
    let home = machine.home();
    let same = ardia_platform::OsKind::current().is_mac();
    for present in [true, false] {
        if !present {
            std::fs::remove_dir_all(home.join("Library")).unwrap();
        }
        for folder in [
            "library/application support/COM.ardia.Browser",
            "Library/Application Support/ARDIA/x",
        ] {
            assert_eq!(machine.refuses(&home.join(folder)), same, "{folder}");
        }
    }
}

#[test]
fn a_moved_xdg_home_guards_both_the_named_and_the_usual_folders() {
    let mut machine = Machine::new();
    machine.xdg = true;
    let home = machine.home();
    for theirs in [
        "elsewhere/ardia-gpui",
        "settings/ardia",
        THEIRS[3],
        THEIRS[5],
    ] {
        assert!(machine.refuses(&home.join(theirs)), "{theirs}");
    }
}

#[test]
fn nitrous_own_and_unrelated_folders_open() {
    let machine = Machine::new();
    let home = machine.home();
    let (everyday, refusal) = machine.launch(&[], None);
    assert_eq!(refusal, None);
    assert!(!everyday.scratch);
    for folder in [
        everyday.data_dir,
        home.join("scratch"),
        home.join("Library/Application Support"),
        home.join("Library/Application Support/Ardia Notes"),
        home.join(".config/ardia-notes"),
    ] {
        assert!(!machine.refuses(&folder), "{}", folder.display());
    }
}

#[test]
fn an_everyday_launch_keeps_everything_in_nitrous_own_folders() {
    let machine = Machine::new();
    let home = machine.home();
    let (config, _) = machine.launch(&[], None);
    let own = &config.data_dir;
    std::fs::create_dir_all(own).unwrap();
    let places = places_for(own, config.scratch, Some(&home), None).unwrap();
    for path in [
        config.chromium_data_dir(),
        config_dir_for(own, config.scratch),
        places.store,
        places.bin_dir,
    ] {
        assert!(path.starts_with(own), "{}", path.display());
        assert!(!machine.refuses(&path), "{}", path.display());
    }
    let cache =
        crate::adopt::cache_root(&|name| (name == "HOME").then(|| home.display().to_string()));
    let cache = cache
        .unwrap()
        .strip_prefix(&home)
        .unwrap()
        .display()
        .to_string();
    assert!(cache.to_lowercase().contains("nitrous"), "{cache}");
}

#[test]
fn a_build_stamped_with_ardias_release_id_is_refused_its_default_folder() {
    let machine = Machine::new();
    let support = machine.home().join("Library/Application Support");
    assert!(machine.refuses(&support.join(mac_data_folder(Some(RELEASE_BUNDLE_ID)))));
    assert!(!machine.refuses(&support.join(mac_data_folder(None))));
}
