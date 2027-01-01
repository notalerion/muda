// SPDX-License-Identifier: GPL-3.0-or-later
//! The program that is to go, when it is open at that moment. It is asked to close as the cross does, never ended.
// New: looked at shell/profiles/services/oldprograms.py (the file of the process) and programdata.py (who runs in which Flatpak)
use crate::{
    local::{self, Installed, Local},
    source::Source,
    util::ask,
};
use serde_json::Value;
use std::{
    collections::HashSet,
    fs,
    os::unix::{
        ffi::{OsStrExt, OsStringExt},
        fs::MetadataExt,
    },
    path::{Path, PathBuf},
    time::{Duration, Instant},
};

const CLOSES_AT_ONCE: Duration = Duration::from_secs(10);
const ASKS_FIRST: Duration = Duration::from_secs(120);
const SHOWN_AFTER: Duration = Duration::from_secs(2);
const LOOKS_EVERY: Duration = Duration::from_millis(300);
const RUN_SCRIPTS: [&str; 10] = ["python", "perl", "ruby", "node", "electron", "java", "gjs", "bash", "sh", "mono"];

pub enum What {
    Flatpak { id: String, root: PathBuf },
    Files(HashSet<PathBuf>),
}

pub struct Window {
    address: String,
    pid: u32,
    /// 0 has the keyboard, 1 had it before.
    turn: i64,
}

impl What {
    /// `along`: packages that go with it.
    pub fn of(source: Source, l: &Local, name: &str, one: &Installed, along: &[String]) -> What {
        if source == Source::Flathub {
            return What::Flatpak { id: name.into(), root: local::flatpak_root(one.mine) };
        }
        What::Files(std::iter::once(one).chain(along.iter().filter_map(|n| l.pkgs.get(n))).flat_map(local::files).collect())
    }

    fn holds(&self, process: &Path) -> bool {
        match self {
            What::Flatpak { id, root } => fs::read_to_string(process.join("root/.flatpak-info")).is_ok_and(|info| is_flatpak(&info, id, root)),
            What::Files(files) => is_outside_of_boxes(process) && runs_one_of(files, process),
        }
    }

    pub fn processes(&self) -> HashSet<u32> {
        let me = unsafe { libc::getuid() };
        let all = fs::read_dir("/proc").into_iter().flatten().flatten().filter_map(|f| Some((f.file_name().to_str()?.parse().ok()?, f.path())));
        all.filter(|(_, path)| fs::metadata(path).is_ok_and(|m| m.uid() == me) && self.holds(path)).map(|(pid, _)| pid).collect()
    }
}

fn is_flatpak(info: &str, id: &str, root: &Path) -> bool {
    let value = |key: &str| info.lines().find_map(|l| l.strip_prefix(key)?.strip_prefix('='));
    value("name") == Some(id) && value("app-path").is_none_or(|p| Path::new(p).starts_with(root))
}

fn is_outside_of_boxes(process: &Path) -> bool {
    let space = |p: &Path| fs::read_link(p.join("ns/mnt")).ok();
    space(process).is_some_and(|s| Some(s) == space(Path::new("/proc/self")))
}

fn runs_one_of(files: &HashSet<PathBuf>, process: &Path) -> bool {
    let Ok(exe) = fs::read_link(process.join("exe")) else { return false };
    let words = || fs::read(process.join("cmdline")).unwrap_or_default().split(|b| *b == 0).skip(1).map(|w| PathBuf::from(std::ffi::OsString::from_vec(w.to_vec()))).collect::<Vec<_>>();
    belongs(files, &exe, words)
}

fn belongs(files: &HashSet<PathBuf>, exe: &Path, words: impl Fn() -> Vec<PathBuf>) -> bool {
    // An update put another file in its place: https://man7.org/linux/man-pages/man5/proc_pid_exe.5.html
    let text = exe.to_string_lossy();
    let exe = Path::new(text.strip_suffix(" (deleted)").unwrap_or(&text));
    let name = exe.file_name().unwrap_or_default().to_string_lossy();
    let runs_scripts = RUN_SCRIPTS.contains(&name.trim_end_matches(|c: char| c.is_ascii_digit() || c == '.'));
    files.contains(exe) || runs_scripts && words().iter().find(|w| !w.as_os_str().as_bytes().starts_with(b"-")).is_some_and(|script| files.contains(script))
}

fn windows() -> Vec<Window> {
    let all: Value = serde_json::from_str(&ask("hyprctl", &["-j", "clients"], 5).1).unwrap_or_default();
    let is_address = |a: &str| a.strip_prefix("0x").is_some_and(|n| !n.is_empty() && n.chars().all(|c| c.is_ascii_hexdigit()));
    let read = |w: &Value| Some(Window { address: w["address"].as_str().filter(|a| is_address(a))?.into(), pid: w["pid"].as_u64()?.try_into().ok()?, turn: w["focusHistoryID"].as_i64()? });
    all.as_array().into_iter().flatten().filter_map(read).collect()
}

fn windows_of(processes: &HashSet<u32>) -> Vec<Window> {
    if processes.is_empty() { Vec::new() } else { windows().into_iter().filter(|w| processes.contains(&w.pid)).collect() }
}

/// "window", "hidden" when it runs and shows none, "" when it does not run.
pub fn state(what: &What) -> &'static str {
    let processes = what.processes();
    if processes.is_empty() {
        ""
    } else if windows_of(&processes).is_empty() {
        "hidden"
    } else {
        "window"
    }
}

fn tell(way: &str, window: &Window) {
    ask("hyprctl", &["eval", &format!("hl.dispatch(hl.dsp.{way}({{ window = \"address:{}\" }}))", window.address)], 5);
}

/// What is left of it, as `state` says it. What asks "Save?" keeps its window, comes to the front, and is waited for.
pub fn close(what: &What) -> &'static str {
    windows_of(&what.processes()).iter().for_each(|w| tell("window.close", w));
    let (begun, mut shown, mut last_window) = (Instant::now(), false, Instant::now());
    loop {
        let left = state(what);
        if left == "window" {
            last_window = Instant::now();
        }
        if left.is_empty() || begun.elapsed() > ASKS_FIRST || last_window.elapsed() > CLOSES_AT_ONCE {
            return left;
        }
        if left == "window" && !shown && begun.elapsed() > SHOWN_AFTER {
            shown = true;
            windows_of(&what.processes()).iter().min_by_key(|w| w.turn).into_iter().for_each(|w| tell("focus", w));
        }
        std::thread::sleep(LOOKS_EVERY);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_process_belongs_to_the_package_that_has_its_file_or_its_script() {
        let files: HashSet<PathBuf> = ["/usr/bin/bee", "/usr/lib/bee/app.asar"].map(PathBuf::from).into();
        let has = |exe: &str, words: &[&str]| belongs(&files, Path::new(exe), || words.iter().map(PathBuf::from).collect());
        assert!(has("/usr/bin/bee", &[]) && has("/usr/bin/bee (deleted)", &[]));
        assert!(has("/usr/lib/electron37/electron", &["/usr/lib/bee/app.asar"]) && has("/usr/bin/python3.14", &["-I", "/usr/bin/bee", "a"]));
        assert!(!has("/usr/lib/electron37/electron", &["/usr/lib/code/x", "/usr/lib/bee/app.asar"]));
        assert!(!has("/usr/bin/kate", &["/usr/bin/bee"]) && !has("/usr/bin/python3.14", &["/home/me/bee"]) && !has("/usr/bin/beehive", &[]));
    }

    #[test]
    fn a_flatpak_is_the_one_of_its_id_and_its_folder() {
        let info = "[Application]\nname=org.bee.Bee\n\n[Instance]\napp-path=/var/lib/flatpak/app/org.bee.Bee/x86_64/stable/1/files\n";
        assert!(is_flatpak(info, "org.bee.Bee", Path::new("/var/lib/flatpak")));
        assert!(!is_flatpak(info, "org.bee.Bee", Path::new("/home/me/.local/share/flatpak")) && !is_flatpak(info, "org.bee", Path::new("/var/lib/flatpak")));
    }
}
