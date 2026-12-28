use std::any::Any;
use std::sync::Arc;

use crate::cli::LaunchConfig;
pub(crate) use crate::control_peer::remember_own_executable;
use crate::coordinator::AppCoordinator;
use crate::hosted_desktop::StopBy;

pub(crate) const ENGINE_READS_ENV_DATA_DIR: bool = false;

pub(crate) fn save_before_the_session_ends(app: &Arc<AppCoordinator>) -> Option<Box<dyn Any>> {
    crate::platform::logout_announced::save_first(app.weak());
    crate::platform::session_end::save_first(app)
}

pub(crate) fn sync_native_messaging(config: &LaunchConfig) -> Option<StopBy> {
    crate::native_messaging::sync_at_launch(&config.chromium_data_dir())
        .map(|watch| Box::new(move |deadline| watch.stop_by(deadline)) as StopBy)
}

#[cfg(test)]
mod tests {
    use std::ffi::{OsStr, OsString};
    use std::os::unix::ffi::OsStringExt;
    use std::path::{Path, PathBuf};
    use std::process::{Child, Stdio};

    use ardia_telemetry::native_crash::dump_folder::{LINUX_FOLDER, linux_database};

    use crate::cli::same_folder;
    use crate::hosted_desktop::launch_config_with;

    const LAUNCHER: &str = include_str!("../../../../nitrous/linux/nitrous-launch");
    const UPSTREAM: &str = include_str!("../../../../scripts/linux/ardia-launch");
    const ENGINE: &str =
        "#!/usr/bin/env bash\nprintf '%s\\0' \"$BREAKPAD_DUMP_LOCATION\" \"$0\" \"$@\"\n";

    struct Machine {
        root: tempfile::TempDir,
    }

    impl Machine {
        fn new(keeps_the_earlier_profile: bool) -> Self {
            let root = tempfile::tempdir().unwrap();
            let machine = Self { root };
            for folder in [
                "lib",
                "everyday/Chromium",
                "scratch/Chromium",
                "other/Chromium",
            ] {
                std::fs::create_dir_all(machine.path(folder)).unwrap();
            }
            std::fs::create_dir_all(machine.path(".local/share")).unwrap();
            let installed = machine.path(".local/share/nitrous");
            std::os::unix::fs::symlink(machine.path("everyday"), installed).unwrap();
            if keeps_the_earlier_profile {
                std::fs::create_dir_all(machine.path(".local/share/ardia-gpui")).unwrap();
                std::fs::create_dir_all(machine.path(".config/ardia")).unwrap();
                std::fs::write(machine.path(".config/ardia/Local State"), "{}").unwrap();
            }
            std::fs::write(machine.path("lib/libardia_app.so"), "").unwrap();
            let settings = format!("{}/", machine.path("proc").display());
            let upstream = UPSTREAM.replace("/proc/sys/", &settings);
            for (name, body) in [
                ("ardia-launch", LAUNCHER),
                ("ardia-launch-upstream", upstream.as_str()),
                ("ardia", ENGINE),
            ] {
                let file = machine.path("lib").join(name);
                crate::control_peer::linux_tests::programs::write(&file, body);
            }
            machine
        }

        fn path(&self, inside: &str) -> PathBuf {
            self.root.path().join(inside)
        }

        fn named(&self, text: &str) -> String {
            text.replace("ROOT", self.root.path().to_str().unwrap())
        }

        fn launch(&self, args: &[String], data_dir: Option<&str>) -> Option<(PathBuf, PathBuf)> {
            let mut launch = std::process::Command::new(self.path("lib/ardia-launch"));
            launch.args(args).env_clear().env("HOME", self.root.path());
            launch.env("PATH", std::env::var_os("PATH").unwrap());
            launch.envs(data_dir.map(|dir| ("ARDIA_DATA_DIR", dir)));
            launch.stdout(Stdio::piped()).stderr(Stdio::piped());
            let output = crate::spawn::spawn(&mut launch)
                .and_then(Child::wait_with_output)
                .unwrap();
            if output.status.code() == Some(2) && output.stdout.is_empty() {
                return None;
            }
            assert!(output.status.success(), "{args:?} {output:?}");
            let mut said = output
                .stdout
                .split(|byte| *byte == 0)
                .map(|text| OsString::from_vec(text.to_vec()));
            let crashes = PathBuf::from(said.next().unwrap());
            let mut seen: Vec<OsString> = said.collect();
            seen.pop();
            let home = self.root.path().to_str().unwrap();
            let env = |name: &str| (name == "HOME").then(|| home.to_owned());
            let config = launch_config_with(seen, &env, super::ENGINE_READS_ENV_DATA_DIR);
            Some((crashes, config.chromium_data_dir()))
        }
    }

    const DATA_DIRS: [Option<&str>; 4] =
        [None, Some(""), Some("ROOT/everyday"), Some("ROOT/scratch")];
    const DATA_SWITCHES: [&[&str]; 10] = [
        &[],
        &["--data-dir=ROOT/other"],
        &["--data-dir", "ROOT/other"],
        &["--data-dir=ROOT/everyday/"],
        &["--data-dir", "ROOT/scratch"],
        &["--data-dir="],
        &["--data-dir"],
        &["-data-dir=ROOT/other"],
        &[" --data-dir=ROOT/other "],
        &["--data-dir=ROOT/.local/share/ardia-gpui"],
    ];
    const PROFILE_SWITCHES: [&[&str]; 7] = [
        &[],
        &["--user-data-dir=ROOT/everyday/Chromium"],
        &["--user-data-dir=ROOT/.config/ardia"],
        &["-user-data-dir=ROOT/.config/ardia"],
        &["--user-data-dir=ROOT/scratch/Chromium"],
        &["--user-data-dir=ROOT/other/Chromium"],
        &["--user-data-dir="],
    ];
    const MODES: [&[&str]; 4] = [
        &[],
        &["https://example.com/"],
        &["--headless"],
        &["--ardia-shell=webui"],
    ];

    fn check(machine: &Machine, data_dir: Option<&str>, switches: [&[&str]; 3]) {
        let data_dir = data_dir.map(|dir| machine.named(dir));
        let args: Vec<String> = switches.concat().iter().map(|a| machine.named(a)).collect();
        let given = switches.concat();
        let refused = given.iter().enumerate().any(|(at, switch)| {
            let names_no_folder = |next: &&str| next.starts_with('-') || next.contains("://");
            let unfinished = switch.ends_with('=')
                || *switch == "--data-dir" && given.get(at + 1).is_none_or(names_no_folder);
            unfinished || switch.contains("/ardia") || switch.ends_with("=webui")
        });
        let started = machine.launch(&args, data_dir.as_deref());
        let said = format!("{data_dir:?} {args:?}: {started:?}");
        assert_eq!(started.is_none(), refused, "{said}");
        let Some((crashes, profile)) = started else {
            return;
        };
        let hosts_the_app = !switches[2].contains(&"--headless");
        let read_by_the_app = crashes.file_name() == Some(OsStr::new(LINUX_FOLDER));
        assert_eq!(read_by_the_app, hosts_the_app, "{said}");
        if hosts_the_app {
            let database = linux_database(&profile, Some(&crashes), same_folder);
            assert!(database.is_some(), "{said}");
        }
        for ardia in [".config/ardia", ".local/share/ardia-gpui"] {
            let ardia = machine.path(ardia);
            assert!(
                !crashes.starts_with(&ardia) && !profile.starts_with(&ardia),
                "{said}"
            );
        }
    }

    #[test]
    fn nitrous_launcher_and_the_app_agree_on_the_crash_folder_and_never_open_ardias() {
        let machines = [Machine::new(false), Machine::new(true)];
        let mut cases = Vec::new();
        for machine in &machines {
            for data_dir in DATA_DIRS {
                for data in DATA_SWITCHES {
                    for profile in PROFILE_SWITCHES {
                        cases.extend(MODES.map(|mode| (machine, data_dir, [data, profile, mode])));
                    }
                }
            }
        }
        let workers = std::thread::available_parallelism().map_or(4, usize::from);
        std::thread::scope(|scope| {
            for share in cases.chunks(cases.len().div_ceil(workers)) {
                scope.spawn(move || {
                    for (machine, data_dir, switches) in share {
                        check(machine, *data_dir, *switches);
                    }
                });
            }
        });
    }
}
