// SPDX-License-Identifier: GPL-3.0-or-later
//! Faults, places, and programs that are asked something.
use std::{
    env, fs,
    io::Read,
    os::unix::process::CommandExt,
    path::{Path, PathBuf},
    process::{Child, Command, Stdio},
    time::{Duration, Instant, SystemTime, UNIX_EPOCH},
};

/// A word of modules/store/PROTOCOL.md, and what the program said.
#[derive(Clone, Debug)]
pub struct Fault {
    pub word: String,
    pub detail: String,
}

pub fn fault<T>(word: &str, detail: impl ToString) -> Result<T, Fault> {
    Err(Fault { word: word.into(), detail: detail.to_string() })
}

pub fn sentence(word: &str) -> &'static str {
    match word {
        "offline" => "There is no connection.",
        "stale" => "Update first: the lists of the system are too old.",
        "locked" => "Another program is installing something. It goes on when that is done.",
        "password" => "Nothing was changed: the password was not given.",
        "refused" => "This computer does not let you install programs.",
        "space" => "There is not enough room on the disk.",
        "conflict" => "It cannot be together with another program that is installed.",
        "files" => "Files of another program are in its place.",
        "keys" => "The signature of the download is not right, so it was not installed.",
        "download" => "The download failed.",
        "build" => "It could not be built on this computer.",
        "changed" => "Its build file changed. Look at it again.",
        "unseen" => "Look at its build file first.",
        "protected" => "The system or Muda needs it, so it stays.",
        "needed" => "Other programs need it, so it stays.",
        "gone" => "This program is no longer offered.",
        "byhand" => "It was put there by hand, so the store does not know its files.",
        "missing" => "A part that is needed for this is not installed.",
        "rootcopy" => "The part for the administrator is not on this computer yet. Once, in a terminal: muda root-copy",
        "exists" => "There already is a file with this name.",
        "file" => "This file cannot be read.",
        "open" => "It was opened in the meantime, so it was not removed. Close it, then try again.",
        "busy" => "This is already being done.",
        "battery" => "The battery is too low. Plug it in first.",
        "news" => "There is news to read first, in Settings, Updates.",
        "request" => "The store asked for something it does not know.",
        _ => "It did not work.",
    }
}

pub fn home() -> PathBuf {
    env::var_os("HOME").map(PathBuf::from).unwrap_or_else(|| "/nonexistent".into())
}

fn xdg(name: &str, other: &str) -> PathBuf {
    env::var_os(name).map(PathBuf::from).filter(|p| p.is_absolute()).unwrap_or_else(|| home().join(other))
}

pub fn cache() -> PathBuf {
    xdg("XDG_CACHE_HOME", ".cache").join("muda/store")
}

pub fn state() -> PathBuf {
    xdg("XDG_STATE_HOME", ".local/state").join("muda")
}

pub fn data() -> PathBuf {
    xdg("XDG_DATA_HOME", ".local/share")
}

/// The modules lie beside build/plugins, where this program is.
pub fn modules() -> PathBuf {
    let here = env::current_exe().ok().and_then(|p| p.ancestors().nth(3).map(|p| p.join("modules")));
    env::var_os("MUDA_MODULES_ROOT").map(PathBuf::from).or(here).unwrap_or_default()
}

/// Keys and values of one part of a file such as .desktop
pub fn part<'a>(text: &'a str, name: &str) -> impl Iterator<Item = (&'a str, &'a str)> {
    let body = text.split(&format!("[{name}]")).nth(1).unwrap_or("");
    body.lines().skip(1).take_while(|l| !l.starts_with('[')).filter_map(|l| l.split_once('=')).map(|(key, value)| (key.trim(), value.trim()))
}

pub fn now() -> i64 {
    SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_secs() as i64)
}

pub fn mtime(path: impl AsRef<Path>) -> i64 {
    let at = |m: fs::Metadata| m.modified().ok()?.duration_since(UNIX_EPOCH).ok().map(|d| d.as_secs() as i64);
    fs::metadata(path).ok().and_then(at).unwrap_or(0)
}

/// Written beside and then moved, so that nobody reads half of it.
pub fn write(path: &Path, content: &[u8]) -> std::io::Result<()> {
    if let Some(folder) = path.parent() {
        fs::create_dir_all(folder)?;
    }
    let mut name = path.file_name().unwrap_or_default().to_os_string();
    name.push(format!(".{}", std::process::id()));
    let new = path.with_file_name(name);
    fs::write(&new, content)?;
    fs::rename(&new, path)
}

pub fn has(program: &str) -> bool {
    env::var_os("PATH").is_some_and(|all| env::split_paths(&all).any(|p| p.join(program).is_file()))
}

pub fn command(program: &str, args: &[&str]) -> Command {
    let mut c = Command::new(program);
    c.args(args).env("LC_ALL", "C.UTF-8").env_remove("LANGUAGE").stdin(Stdio::null());
    c
}

/// "es": of the system as it is set now. For programs of one user Flatpak asks the environment, and wants every language
/// when it finds only the C of `command`. The same in modules/flatpak_words.py
pub fn language() -> String {
    let said = fs::read_to_string("/etc/locale.conf").unwrap_or_default();
    let name = said.lines().find_map(|l| l.strip_prefix("LANG=")).unwrap_or("").trim_matches('"');
    let short = name.split(['_', '.', '@']).next().unwrap_or("");
    if matches!(short.len(), 2 | 3) && short != "C" { short.into() } else { "en".into() }
}

/// What pacman said, as one of our words: as `trouble` in muda-store-root.
pub fn pacman(said: &str) -> &'static str {
    let said = said.to_lowercase();
    let is = |all: &[&str]| all.iter().any(|w| said.contains(w));
    match () {
        () if is(&["breaks dependency"]) => "needed",
        () if is(&["unresolvable package conflicts", "are in conflict"]) => "conflict",
        () if is(&["target not found"]) => "gone",
        () if is(&["could not satisfy dependencies"]) => "conflict",
        () if is(&["unable to lock database"]) => "locked",
        () if is(&["signature", "keyring", "invalid or corrupted"]) => "keys",
        _ => "other",
    }
}

/// The sentence for a fault. One without a word of its own says what the program said last.
pub fn told(f: &Fault) -> String {
    let short = sentence(&f.word);
    if short != sentence("other") {
        return short.into();
    }
    let lines = || f.detail.lines().map(str::trim).filter(|l| !l.is_empty());
    let Some(line) = lines().rfind(|l| l.to_lowercase().starts_with("error")).or_else(|| lines().last()) else { return short.into() };
    let line: String = line.trim_start_matches("error:").trim_start_matches("Error:").chars().filter(|c| !c.is_control()).collect();
    let cut: String = line.trim().chars().take(160).collect();
    format!("{}: {cut}{}", short.trim_end_matches('.'), if line.trim().chars().count() > 160 { "…" } else { "" })
}

fn still_runs(child: &Child) -> bool {
    // WNOWAIT: its number, which is also that of its group, goes to nobody else before the last signal
    let mut said: libc::siginfo_t = unsafe { std::mem::zeroed() };
    let asked = unsafe { libc::waitid(libc::P_PID, child.id(), &mut said, libc::WEXITED | libc::WNOHANG | libc::WNOWAIT) };
    asked == 0 && unsafe { said.si_pid() } == 0
}

fn end_group(child: &mut Child) {
    let group = -(child.id() as libc::pid_t);
    unsafe { libc::kill(group, libc::SIGTERM) };
    let late = Instant::now() + Duration::from_secs(3);
    while still_runs(child) && Instant::now() < late {
        std::thread::sleep(Duration::from_millis(20));
    }
    unsafe { libc::kill(group, libc::SIGKILL) };
    let _ = child.wait();
}

/// (worked, output, faults); stopped when it takes longer than `secs`.
pub fn ask(program: &str, args: &[&str], secs: u64) -> (bool, String, String) {
    let mut c = command(program, args);
    let Ok(mut child) = c.stdout(Stdio::piped()).stderr(Stdio::piped()).process_group(0).spawn() else {
        return (false, String::new(), format!("{program} is not there"));
    };
    let read = |mut from: Box<dyn Read + Send>| {
        std::thread::spawn(move || {
            let mut all = Vec::new();
            let _ = from.read_to_end(&mut all);
            String::from_utf8_lossy(&all).into_owned()
        })
    };
    let (out, err) = (read(Box::new(child.stdout.take().unwrap())), read(Box::new(child.stderr.take().unwrap())));
    let end = Instant::now() + Duration::from_secs(secs);
    let good = loop {
        match child.try_wait() {
            Ok(Some(s)) => break s.success(),
            Ok(None) if Instant::now() < end => std::thread::sleep(Duration::from_millis(4)),
            _ => {
                end_group(&mut child);
                break false;
            }
        }
    };
    (good, out.join().unwrap_or_default(), err.join().unwrap_or_default())
}

/// Fetches a file over https and nothing else, no longer than `most` bytes.
pub fn fetch(url: &str, most: u64) -> Result<Vec<u8>, Fault> {
    if !url.starts_with("https://") {
        return fault("request", url);
    }
    let most = most.to_string();
    // No redirect, so that the address that was looked at is the one that is asked
    let args = ["-qfsS", "--proto", "=https", "--max-time", "60", "--connect-timeout", "10", "--max-filesize", &most, "-A", "store", "--", url];
    let done = command("curl", &args).output();
    let Ok(done) = done else { return fault("missing", "curl") };
    match done.status.code() {
        Some(0) => Ok(done.stdout),
        Some(5 | 6 | 7 | 28 | 35 | 52 | 55 | 56) => fault("offline", String::from_utf8_lossy(&done.stderr)),
        Some(22) => fault("gone", String::from_utf8_lossy(&done.stderr)),
        _ => fault("download", String::from_utf8_lossy(&done.stderr)),
    }
}

/// "133.5 MB" as bytes.
pub fn bytes(text: &str) -> u64 {
    let text = text.replace(['\u{a0}', ','], " ");
    let mut parts = text.split_whitespace();
    let number: f64 = parts.next().and_then(|n| n.parse().ok()).unwrap_or(0.0);
    let by = match parts.next().unwrap_or("") {
        "kB" => 1e3,
        "MB" => 1e6,
        "GB" => 1e9,
        "KiB" => 1024.0,
        "MiB" => 1024f64.powi(2),
        "GiB" => 1024f64.powi(3),
        _ => 1.0,
    };
    (number * by) as u64
}

/// Lower case, without the accents of the letters that people leave out when they search.
pub fn fold(text: &str) -> String {
    text.chars()
        .flat_map(char::to_lowercase)
        .map(|c| match c {
            'á' | 'à' | 'â' | 'ã' | 'ä' | 'å' => 'a',
            'é' | 'è' | 'ê' | 'ë' => 'e',
            'í' | 'ì' | 'î' | 'ï' => 'i',
            'ó' | 'ò' | 'ô' | 'õ' | 'ö' => 'o',
            'ú' | 'ù' | 'û' | 'ü' => 'u',
            'ç' => 'c',
            'ñ' => 'n',
            c => c,
        })
        .collect()
}
