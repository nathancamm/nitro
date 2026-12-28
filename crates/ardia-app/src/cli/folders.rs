use std::path::{Path, PathBuf};

use super::{DEV_BUNDLE_ID, LaunchConfig, platform, same_folder};

pub fn resolved_folder(path: &Path) -> PathBuf {
    if let Ok(real) = std::fs::canonicalize(path) {
        return real;
    }
    let absolute = std::path::absolute(path).unwrap_or_else(|_| path.to_path_buf());
    let Some(parent) = absolute.parent() else {
        return absolute;
    };
    let resolved = resolved_folder(parent);
    match absolute.components().next_back() {
        Some(std::path::Component::ParentDir) => {
            resolved.parent().unwrap_or(&resolved).to_path_buf()
        }
        Some(std::path::Component::Normal(name)) => {
            let joined = resolved.join(name);
            std::fs::canonicalize(&joined).unwrap_or(joined)
        }
        _ => resolved,
    }
}

pub const DEV_DATA_FOLDER: &str = ardia_platform::brand::DATA_FOLDER;

pub fn mac_data_folder(bundle_id: Option<&str>) -> String {
    let usable = |id: &&str| {
        !id.is_empty()
            && *id != DEV_BUNDLE_ID
            && !id.starts_with('.')
            && id
                .bytes()
                .all(|b| b.is_ascii_alphanumeric() || b == b'.' || b == b'-')
    };
    bundle_id
        .filter(usable)
        .map_or_else(|| DEV_DATA_FOLDER.to_owned(), str::to_owned)
}

pub fn default_data_dir(home: Option<&Path>, env: &dyn Fn(&str) -> Option<String>) -> PathBuf {
    let home = home
        .map(Path::to_path_buf)
        .unwrap_or_else(std::env::temp_dir);
    platform::default_data_dir(&home, env)
}

pub const LINUX_WEBUI_FOLDER: &str = ardia_platform::brand::LINUX_ID;
pub const ENGINE_STATE_FILE: &str = "Local State";

pub fn linux_webui_profile(
    home: Option<&Path>,
    env: &dyn Fn(&str) -> Option<String>,
) -> Option<PathBuf> {
    let config = env("XDG_CONFIG_HOME")
        .filter(|dir| dir.starts_with('/'))
        .map(PathBuf::from)
        .or_else(|| home.map(|home| home.join(".config")))?;
    let profile = config.join(LINUX_WEBUI_FOLDER);
    std::fs::symlink_metadata(profile.join(ENGINE_STATE_FILE))
        .is_ok_and(|meta| meta.file_type().is_file())
        .then_some(profile)
}

pub struct EngineFolderChoice<'a> {
    pub linux: bool,
    pub scratch: bool,
    pub data_dir_from_env: bool,
    pub named_engine_dir: Option<&'a Path>,
}

pub fn kept_engine_dir_for(
    choice: EngineFolderChoice<'_>,
    home: Option<&Path>,
    env: &dyn Fn(&str) -> Option<String>,
) -> Option<PathBuf> {
    if !choice.linux || choice.scratch || choice.data_dir_from_env {
        return None;
    }
    let earlier = linux_webui_profile(home, env)?;
    match choice.named_engine_dir {
        Some(named) if !same_folder(named, &earlier) => None,
        _ => Some(earlier),
    }
}

fn ardia_folders(home: Option<&Path>, env: &dyn Fn(&str) -> Option<String>) -> Vec<PathBuf> {
    let roots = |named: &str, usual: &str| {
        let named = env(named).filter(|dir| dir.starts_with('/'));
        let usual = home.map(|home| home.join(usual));
        [named.map(PathBuf::from), usual].into_iter().flatten()
    };
    let support = home.map(|home| home.join("Library/Application Support"));
    let mac = support
        .iter()
        .flat_map(|dir| ["com.ardia.browser", "Ardia", "Ardia GPUI"].map(|name| dir.join(name)));
    let data = roots("XDG_DATA_HOME", ".local/share")
        .flat_map(|dir| ["ardia-gpui", "ardia"].map(|name| dir.join(name)));
    let config = roots("XDG_CONFIG_HOME", ".config").map(|dir| dir.join("ardia"));
    mac.chain(data).chain(config).collect()
}

pub fn ardia_folder_refusal(
    config: &LaunchConfig,
    env: &dyn Fn(&str) -> Option<String>,
) -> Option<String> {
    let theirs = ardia_folders(platform::home(env).as_deref(), env);
    let engine = config.chromium_data_dir();
    [
        Some(&config.data_dir),
        Some(&engine),
        config.named_engine_dir.as_ref(),
    ]
    .into_iter()
    .flatten()
    .find(|folder| {
        resolved_folder(folder)
            .ancestors()
            .any(|at| theirs.iter().any(|ardia| same_folder(at, ardia)))
    })
    .map(|folder| {
        format!(
            "{} won't open {}: it belongs to Ardia",
            ardia_platform::brand::NAME,
            folder.display()
        )
    })
}

#[cfg(all(test, unix))]
mod tests;
