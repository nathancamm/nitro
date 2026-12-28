const AGENT_FOLDERS: [&str; 2] = ["CLAUDE_CONFIG_DIR", "CODEX_HOME"];

pub fn without_shared_folders(environment: Vec<(String, String)>) -> Vec<(String, String)> {
    environment
        .into_iter()
        .filter(|(name, _)| !names_a_shared_folder(name))
        .collect()
}

fn names_a_shared_folder(name: &str) -> bool {
    (name.starts_with("XDG_") && name.ends_with("_HOME")) || AGENT_FOLDERS.contains(&name)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_program_with_its_own_home_is_told_of_no_folder_in_the_real_one() {
        let real = "/home/someone";
        let environment = [
            ("PATH", "/usr/bin"),
            ("XDG_CONFIG_HOME", "/home/someone/.config"),
            ("XDG_DATA_HOME", "/home/someone/.local/share"),
            ("XDG_STATE_HOME", "/home/someone/.local/state"),
            ("XDG_CACHE_HOME", "/home/someone/.cache"),
            ("CLAUDE_CONFIG_DIR", "/home/someone/.claude"),
            ("CODEX_HOME", "/home/someone/.codex"),
            ("XDG_RUNTIME_DIR", "/run/user/1000"),
        ]
        .map(|(name, value)| (name.to_owned(), value.to_owned()));
        let kept = without_shared_folders(environment.to_vec());
        assert!(kept.iter().all(|(_, value)| !value.starts_with(real)));
        let names: Vec<&str> = kept.iter().map(|(name, _)| name.as_str()).collect();
        assert_eq!(names, ["PATH", "XDG_RUNTIME_DIR"]);
    }
}
