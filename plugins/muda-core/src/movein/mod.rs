// SPDX-License-Identifier: GPL-3.0-or-later
//! The things of another computer: from an old disk, a folder, or a file that Muda saved there.
//!
//!   muda-core movein      stays open for one page. One JSON object a line on stdin, answers and events on stdout.
//!
//!   {"do":"sources"}                                   sources { list: [{ id, device, label, drive, fs, size, outside, state }] }
//!   {"do":"open","device":ID | "path":P,"password":W}  homes { homes, name } | file { words, pictures, wifi, room } | refused { why, text }
//!   {"do":"look","home":N}                             kinds { list: [{ id, files, bytes, new, cloud, counted, free, from }] }, again while it counts
//!   {"do":"take","home":N,"kinds":[ID]}                progress { bytes, now }, then taken { end, kinds, wallpaper }
//!   {"do":"pictures"}                                  pictures { paths, left }
//!   {"do":"wifi","use":[N],"helper":PY}                wifi { results }
//!   {"do":"save","to":P,"words":W,"pictures":{NAME:PATH},"wifi":BOOL,"password":W,"helper":PY}   saved { path, left } | refused
//!   {"do":"stop"} {"do":"close"}                       closed
//!
//! The end of stdin closes everything. The work is in a process of its own, so that a shell that is killed leaves no disk mounted.
// New: looked at modules/care/backup.py (its own copies only), Mission Center's importer and KDE Backup (none reads a foreign home)

mod bus;
mod copy;
mod dconf;
mod disk;
mod home;
mod pack;
mod tree;

use crate::util;
use copy::{Copier, End};
use disk::{Opened, Why};
use home::{Amount, Home, FOLDERS};
use pack::Pack;
use serde_json::{json, Map, Value};
use std::collections::BTreeMap;
use std::ffi::OsStr;
use std::io::{BufRead, Read, Write};
use std::os::unix::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::{Command, ExitCode};
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering::Relaxed};
use std::sync::{mpsc, Arc, Mutex};
use std::time::{Duration, Instant};
use tree::Tree;

const SILENT: u64 = 20_000;
const TICK: Duration = Duration::from_millis(250);

static READING_SINCE: AtomicU64 = AtomicU64::new(0);

fn now() -> u64 {
    let mut at: libc::timespec = unsafe { std::mem::zeroed() };
    unsafe { libc::clock_gettime(libc::CLOCK_MONOTONIC, &mut at) };
    at.tv_sec as u64 * 1000 + at.tv_nsec as u64 / 1_000_000
}

pub fn pulse() {
    READING_SINCE.store(now(), Relaxed);
}

pub fn rest() {
    READING_SINCE.store(0, Relaxed);
}

#[derive(Default)]
pub struct Shared {
    job: AtomicU64,
    stopped_up_to: AtomicU64,
    pub bytes: AtomicU64,
    copying: AtomicBool,
    file: Mutex<String>,
    source: Mutex<PathBuf>,
    so_far: Mutex<Value>,
}

impl Shared {
    pub fn stopped(&self) -> bool {
        self.job.load(Relaxed) <= self.stopped_up_to.load(Relaxed)
    }

    pub fn say_now(&self, name: &str) {
        *self.file.lock().unwrap() = name.chars().filter(|c| !c.is_control()).take(120).collect();
    }

    pub fn there(&self) -> bool {
        self.source.lock().unwrap().exists()
    }
}

fn say(event: &str, mut more: Value) {
    more["event"] = event.into();
    let mut out = std::io::stdout().lock();
    let _ = writeln!(out, "{more}").and_then(|_| out.flush());
}

fn refuse(why: &str, text: &str) {
    say("refused", json!({"why": why, "text": text}));
}

fn free(folder: &Path) -> u64 {
    let there = folder.ancestors().find(|p| p.is_dir()).unwrap_or(Path::new("/"));
    util::disk(there).map_or(0, |disk| disk.f_bavail * disk.f_frsize)
}

fn folder_here(index: usize) -> PathBuf {
    let own = util::read(util::xdg("XDG_CONFIG_HOME", ".config").join("user-dirs.dirs"));
    let usual = ["Desktop", "Documents", "Downloads", "Music", "Pictures", "Videos"];
    util::home().join(home::named(&own, index).unwrap_or_else(|| usual[index].into()))
}

fn wallpapers_here() -> PathBuf {
    folder_here(4).join("Wallpapers")
}

fn picture_kind(start: &[u8]) -> Option<&'static str> {
    let brand = start.get(4..12).unwrap_or(&[]);
    match start {
        [0xFF, 0xD8, 0xFF, ..] => Some("jpg"),
        [0x89, b'P', b'N', b'G', ..] => Some("png"),
        [b'G', b'I', b'F', b'8', ..] => Some("gif"),
        [0xFF, 0x0A, ..] | [0, 0, 0, 0x0C, b'J', b'X', b'L', b' ', ..] => Some("jxl"),
        [0x1A, 0x45, 0xDF, 0xA3, ..] => Some("webm"),
        _ if start.starts_with(b"RIFF") && start.get(8..12) == Some(b"WEBP") => Some("webp"),
        _ if brand == b"ftypavif" => Some("avif"),
        _ if brand.starts_with(b"ftyp") => Some("mp4"),
        _ => None,
    }
}

fn read_picture(file: std::fs::File) -> Option<(Vec<u8>, &'static str)> {
    let mut all = Vec::new();
    file.take(pack::MOST / 2 + 1).read_to_end(&mut all).ok()?;
    let kind = picture_kind(&all)?;
    (all.len() as u64 <= pack::MOST / 2).then_some((all, kind))
}

struct Session {
    shared: Arc<Shared>,
    disk: Arc<Mutex<Opened>>,
    tree: Option<Tree>,
    homes: Vec<Home>,
    file: Option<Pack>,
}

fn string<'a>(ask: &'a Value, key: &str) -> &'a str {
    ask[key].as_str().unwrap_or("")
}

fn network(helper: &str, ask: &Value) -> Result<Value, String> {
    let mut python = Command::new("python3");
    let done = util::run(python.arg(helper), Some(ask.to_string().as_bytes()), Duration::from_secs(300)).map_err(|e| e.to_string())?;
    let last = util::text(done.stdout);
    let said: Value = last.lines().last().and_then(|l| serde_json::from_str(l).ok()).unwrap_or(Value::Null);
    if said["nets"].is_array() { Ok(said) } else { Err(said["kind"].as_str().unwrap_or("other").into()) }
}

fn from_base64(text: &str) -> Option<Vec<u8>> {
    let body = text.trim_end_matches('=');
    if text.len() % 4 != 0 || text.len() - body.len() > 2 {
        return None;
    }
    let (mut out, mut bits, mut held) = (Vec::new(), 0u32, 0);
    for byte in body.bytes() {
        let six = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/".iter().position(|b| *b == byte)?;
        bits = bits << 6 | six as u32;
        held += 6;
        if held >= 8 {
            held -= 8;
            out.push((bits >> held) as u8);
        }
    }
    Some(out)
}

fn name_on_air(ssid: &[u8]) -> String {
    let name = String::from_utf8_lossy(ssid);
    let last = name.chars().count().saturating_sub(1);
    let hidden = |at: usize, c: char| c.escape_debug().to_string().starts_with("\\u") || c.is_control() || c.is_whitespace() && (c != ' ' || at == 0 || at == last);
    name.chars().enumerate().map(|(at, c)| if hidden(at, c) { c.escape_unicode().to_string() } else { c.to_string() }).collect()
}

fn shown_network(net: &Value) -> Value {
    let ssid = from_base64(string(net, "ssid")).unwrap_or_default();
    json!({"name": name_on_air(&ssid), "open": matches!(string(net, "key"), "none" | "owe")})
}

fn known_network(net: &Value) -> bool {
    let long = string(net, "psk").len();
    let fits = match string(net, "key") {
        "none" | "owe" => long == 0,
        "wpa-psk" => (8..=64).contains(&long),
        "sae" => (1..=128).contains(&long),
        _ => false,
    };
    fits && from_base64(string(net, "ssid")).is_some_and(|ssid| (1..=32).contains(&ssid.len()))
}

fn programs() -> Vec<Value> {
    let lines = |program: &str, args: &[&str]| {
        let done = util::run(Command::new(program).args(args), None, Duration::from_secs(60));
        done.map(|d| util::text(d.stdout)).unwrap_or_default().lines().map(String::from).collect::<Vec<_>>()
    };
    let wanted = lines("pacman", &["-Qqe"]);
    let shown: Vec<String> = util::sorted("/usr/share/applications").into_iter().map(|p| p.to_string_lossy().into_owned()).filter(|p| p.ends_with(".desktop")).collect();
    let args: Vec<&str> = std::iter::once("-Qqo").chain(shown.iter().map(String::as_str)).collect();
    let mut with_window = lines("pacman", &args);
    with_window.sort();
    with_window.dedup();
    let system = with_window.into_iter().filter(|p| wanted.contains(p)).map(|p| json!({"source": "system", "id": p}));
    let flatpak = lines("flatpak", &["list", "--app", "--columns=application"]).into_iter().filter(|l| l.contains('.')).map(|p| json!({"source": "flatpak", "id": p}));
    system.chain(flatpak).collect()
}

fn where_programs_are(list: &Value) -> Vec<Value> {
    let plain = |id: &str| (1..=128).contains(&id.len()) && id.bytes().all(|b| b.is_ascii_alphanumeric() || b"@._+-".contains(&b)) && !id.starts_with('-');
    let names = |args: &[&str]| util::run(Command::new("pacman").args(args), None, Duration::from_secs(60)).map(|d| util::text(d.stdout)).unwrap_or_default();
    let (here, offered) = (names(&["-Qq"]), names(&["-Slq"]));
    let (here, offered): (Vec<&str>, Vec<&str>) = (here.lines().collect(), offered.lines().collect());
    let flatpak = util::run(Command::new("flatpak").args(["list", "--app", "--columns=application"]), None, Duration::from_secs(60)).ok().map(|d| util::text(d.stdout));
    let state = |source: &str, id: &str| match source {
        "system" if here.contains(&id) => "here",
        "system" if offered.contains(&id) => "store",
        "flatpak" => flatpak.as_ref().map_or("missing", |all| if all.lines().any(|l| l == id) { "here" } else { "store" }),
        _ => "missing",
    };
    list.as_array().into_iter().flatten().take(2000).filter(|p| plain(string(p, "id"))).map(|p| json!({"id": p["id"], "state": state(string(p, "source"), string(p, "id"))})).collect()
}

impl Session {
    fn close(&mut self) {
        self.tree = None;
        self.homes.clear();
        self.file = None;
        rest();
        self.disk.lock().unwrap().close();
    }

    fn open(&mut self, ask: &Value) {
        self.close();
        let path = PathBuf::from(string(ask, "path"));
        if path.is_file() {
            return self.open_file(&path, string(ask, "password"));
        }
        let mut name = path.file_name().map_or_else(String::new, |n| n.to_string_lossy().into_owned());
        let mut folder = path;
        let device = string(ask, "device");
        if !device.is_empty() {
            let mut disk = self.disk.lock().unwrap();
            if let Err(Why(why, text)) = disk.open(device, string(ask, "password")) {
                disk.close();
                return refuse(why, &text);
            }
            folder = disk.folder.clone();
            name = disk.label.clone();
        }
        *self.shared.source.lock().unwrap() = if device.is_empty() { folder.clone() } else { self.disk.lock().unwrap().device.clone().into() };
        match Tree::new(&folder) {
            Ok(tree) => {
                self.homes = home::homes(&tree, &name);
                rest();
                self.tree = Some(tree);
                say("homes", json!({"homes": home::told(&self.homes), "name": name}));
            }
            Err(e) => {
                self.close();
                refuse("unreadable", &e.to_string());
            }
        }
    }

    fn open_file(&mut self, path: &Path, password: &str) {
        match pack::open(path, password) {
            Err(why) => refuse(why, ""),
            Ok(mut found) => {
                let nets: Vec<Value> = found.words["wifi"].as_array().into_iter().flatten().take(500).filter(|n| known_network(n)).cloned().collect();
                found.words["wifi"] = nets.into();
                let mut words = found.words.clone();
                words["wifi"] = found.words["wifi"].as_array().into_iter().flatten().map(shown_network).collect();
                words["programs"] = where_programs_are(&found.words["programs"]).into();
                let size: usize = found.pictures.values().map(Vec::len).sum();
                say("file", json!({"words": words, "pictures": found.pictures.len(), "bytes": size, "free": free(&wallpapers_here())}));
                self.file = Some(found);
            }
        }
    }

    fn look(&self, ask: &Value) {
        let (Some(tree), Some(home)) = (&self.tree, ask["home"].as_u64().and_then(|n| self.homes.get(n as usize))) else { return refuse("away", "") };
        let mut kinds: Vec<Value> = Vec::new();
        for (index, id) in FOLDERS.iter().enumerate() {
            let places = home::places(tree, home, index);
            if !places.is_empty() {
                kinds.push(json!({"id": id, "files": 0, "bytes": 0, "new": 0, "cloud": 0, "counted": false, "free": free(&folder_here(index))}));
            }
        }
        for (n, (system, path)) in home::wallpapers(tree, home).into_iter().enumerate() {
            let bytes = tree.file(&path).and_then(|f| f.metadata()).map_or(0, |m| m.len());
            kinds.push(json!({"id": format!("wallpaper:{n}"), "files": 1, "bytes": bytes, "new": bytes, "cloud": 0, "counted": true, "free": free(&wallpapers_here()), "from": system}));
        }
        say("kinds", json!({"list": kinds}));
        for (index, id) in FOLDERS.iter().enumerate() {
            let Some(kind) = kinds.iter_mut().find(|k| k["id"] == *id) else { continue };
            let mut sum = Amount::default();
            for place in home::places(tree, home, index) {
                home::count(tree, &place, &folder_here(index), 128, &|| self.shared.stopped(), &mut sum);
            }
            if self.shared.stopped() {
                break;
            }
            for (key, value) in [("files", sum.files), ("bytes", sum.bytes), ("new", sum.new), ("cloud", sum.cloud)] {
                kind[key] = value.into();
            }
            kind["counted"] = true.into();
            say("kinds", json!({"list": kinds}));
        }
        rest();
    }

    fn take(&mut self, ask: &Value) {
        let (Some(tree), Some(home)) = (&self.tree, ask["home"].as_u64().and_then(|n| self.homes.get(n as usize))) else { return refuse("away", "") };
        let wanted: Vec<&str> = ask["kinds"].as_array().into_iter().flatten().filter_map(Value::as_str).collect();
        self.shared.bytes.store(0, Relaxed);
        *self.shared.so_far.lock().unwrap() = json!({});
        self.shared.copying.store(true, Relaxed);
        let mut told = Map::new();
        let mut wallpaper = String::new();
        let mut end = Ok(());
        let papers = home::wallpapers(tree, home);
        for id in wanted.iter().filter_map(|k| k.strip_prefix("wallpaper:")) {
            let Some((_, path)) = id.parse().ok().and_then(|n: usize| papers.get(n)) else { continue };
            let mut copier = Copier::new(&self.shared, &home.name);
            let brought = tree.file(path).ok().and_then(read_picture).and_then(|(bytes, kind)| {
                let stem = path.file_stem().unwrap_or(OsStr::new("Wallpaper")).to_string_lossy();
                let stem = if stem == "TranscodedWallpaper" { "Windows wallpaper".into() } else { stem };
                copier.bring_one(&bytes, &wallpapers_here(), OsStr::new(&format!("{stem}.{kind}"))).ok()
            });
            match brought {
                Some(path) => wallpaper = path.to_string_lossy().into_owned(),
                None => copier.report.failed.add(path.to_string_lossy()),
            }
            told.insert(format!("wallpaper:{id}"), copier.report.told());
        }
        for (index, id) in FOLDERS.iter().enumerate().filter(|(_, id)| wanted.contains(id)) {
            let places = home::places(tree, home, index);
            if places.is_empty() {
                continue;
            }
            let mut copier = Copier::new(&self.shared, &home.name);
            let to = folder_here(index);
            if end.is_ok() {
                if let Err(e) = std::fs::create_dir_all(&to) {
                    copier.report.failed.add(format!("{}: {e}", to.display()));
                } else {
                    end = places.iter().try_for_each(|place| {
                        let done = copier.bring(tree, place, &to, 0);
                        copier.give_names();
                        done
                    });
                }
            }
            told.insert((*id).into(), copier.report.told());
            *self.shared.so_far.lock().unwrap() = told.clone().into();
        }
        rest();
        self.shared.copying.store(false, Relaxed);
        self.close();
        say("taken", json!({"end": end_name(end.err()), "kinds": told, "wallpaper": wallpaper}));
    }

    fn pictures(&self) {
        let Some(file) = &self.file else { return refuse("away", "") };
        let mut paths = Map::new();
        let mut left = Vec::new();
        for (name, bytes) in &file.pictures {
            let own = file.words["pictures"][name].as_str().unwrap_or("Wallpaper");
            let stem: String = Path::new(own).file_stem().unwrap_or_default().to_string_lossy().chars().filter(|c| !c.is_control()).collect();
            let stem = stem.trim_start_matches('.');
            let shown = if stem.is_empty() { "Wallpaper" } else { stem };
            let mut copier = Copier::new(&self.shared, string(&file.words, "name"));
            let brought = picture_kind(bytes).and_then(|kind| copier.bring_one(bytes, &wallpapers_here(), OsStr::new(&format!("{shown}.{kind}"))).ok());
            match brought {
                Some(path) => {
                    paths.insert(name.clone(), path.to_string_lossy().into());
                }
                None => left.push(json!(shown)),
            }
        }
        rest();
        say("pictures", json!({"paths": paths, "left": left}));
    }

    fn wifi(&self, ask: &Value) {
        let all = self.file.as_ref().map_or(&Value::Null, |f| &f.words["wifi"]);
        let nets: Vec<&Value> = ask["use"].as_array().into_iter().flatten().filter_map(|n| all.get(n.as_u64()? as usize)).collect();
        match network(string(ask, "helper"), &json!({"do": "bring", "nets": nets})) {
            Ok(said) => say("wifi", json!({"results": said["nets"]})),
            Err(why) => say("wifi", json!({"results": [], "why": why})),
        }
    }

    fn save(&self, ask: &Value) {
        let mut words = ask["words"].clone();
        let password = string(ask, "password");
        let mut left: Vec<Value> = Vec::new();
        words["kind"] = "muda-move".into();
        words["version"] = pack::VERSION.into();
        words["programs"] = programs().into();
        words["wifi"] = json!([]);
        if ask["wifi"] == true {
            if password.is_empty() {
                return refuse("password", "");
            }
            match network(string(ask, "helper"), &json!({"do": "keep"})) {
                Ok(said) => {
                    words["wifi"] = said["nets"].clone();
                    left.extend(said["left"].as_array().cloned().unwrap_or_default());
                }
                Err(why) => return refuse("wifi", &why),
            }
        }
        let mut pictures = BTreeMap::new();
        for (name, path) in ask["pictures"].as_object().into_iter().flatten() {
            let path = Path::new(path.as_str().unwrap_or(""));
            let shown = path.file_name().unwrap_or_default().to_string_lossy();
            let sum: usize = pictures.values().map(Vec::len).sum();
            match std::fs::File::open(path).ok().and_then(read_picture) {
                Some((bytes, _)) if sum + bytes.len() < pack::MOST as usize - (16 << 20) && pack::ending(name).is_some() => {
                    words["pictures"][name] = shown.into();
                    pictures.insert(name.clone(), bytes);
                }
                _ => left.push(json!(shown)),
            }
        }
        match pack::save(&Pack { words, pictures }, password, Path::new(string(ask, "to"))) {
            Ok(path) => say("saved", json!({"path": path.to_string_lossy(), "left": left})),
            Err(why) => refuse(why, ""),
        }
    }

    fn work(&mut self, ask: &Value) {
        match string(ask, "do") {
            "sources" => match disk::list() {
                Ok(list) => say("sources", json!({"list": list})),
                Err(text) => say("sources", json!({"list": [], "error": text})),
            },
            "open" => self.open(ask),
            "look" => self.look(ask),
            "take" => self.take(ask),
            "pictures" => self.pictures(),
            "wifi" => self.wifi(ask),
            "save" => self.save(ask),
            "close" => {
                self.close();
                say("closed", json!({}));
            }
            _ => refuse("unknown", ""),
        }
    }
}

fn end_name(end: Option<End>) -> &'static str {
    match end {
        None => "done",
        Some(End::Stopped) => "stopped",
        Some(End::Gone) => "gone",
        Some(End::Full) => "full",
    }
}

fn alone() -> Option<std::fs::File> {
    let file = std::fs::File::create(util::xdg("XDG_RUNTIME_DIR", ".cache").join("muda-move.lock")).ok()?;
    let until = Instant::now() + Duration::from_secs(10);
    while file.try_lock().is_err() {
        if Instant::now() > until {
            return None;
        }
        std::thread::sleep(Duration::from_millis(200));
    }
    Some(file)
}

fn serve() -> ExitCode {
    unsafe {
        libc::prctl(libc::PR_SET_DUMPABLE, 0);
        libc::signal(libc::SIGPIPE, libc::SIG_IGN);
        libc::signal(libc::SIGTERM, libc::SIG_IGN);
        libc::signal(libc::SIGHUP, libc::SIG_IGN);
    }
    let Some(_alone) = alone() else {
        refuse("running", "");
        return ExitCode::FAILURE;
    };
    let shared = Arc::new(Shared::default());
    let disk = Arc::new(Mutex::new(Opened::default()));
    let (jobs, todo) = mpsc::channel::<(u64, Value)>();
    let (done, ended) = mpsc::channel::<()>();
    let mut session = Session { shared: shared.clone(), disk: disk.clone(), tree: None, homes: Vec::new(), file: None };
    std::thread::spawn(move || {
        for (number, ask) in todo {
            session.shared.job.store(number, Relaxed);
            session.work(&ask);
        }
        session.close();
        let _ = done.send(());
    });
    let (heard, lines) = mpsc::channel::<Value>();
    std::thread::spawn(move || {
        for line in std::io::stdin().lock().lines().map_while(Result::ok) {
            if let Ok(ask) = serde_json::from_str(&line) {
                let _ = heard.send(ask);
            }
        }
    });
    let mut shown = u64::MAX;
    let mut asked = 0;
    loop {
        match lines.recv_timeout(TICK) {
            Ok(ask) => {
                if matches!(string(&ask, "do"), "stop" | "close" | "open" | "take") {
                    shared.stopped_up_to.store(asked, Relaxed);
                }
                if ask["do"] != "stop" {
                    asked += 1;
                    let _ = jobs.send((asked, ask));
                }
            }
            Err(mpsc::RecvTimeoutError::Disconnected) => break,
            Err(mpsc::RecvTimeoutError::Timeout) => {}
        }
        let since = READING_SINCE.load(Relaxed);
        if since != 0 && now().saturating_sub(since) > SILENT {
            say("taken", json!({"end": "silent", "kinds": *shared.so_far.lock().unwrap(), "wallpaper": ""}));
            disk.lock().unwrap().close();
            std::process::exit(1);
        }
        let bytes = shared.bytes.load(Relaxed);
        if shared.copying.load(Relaxed) && bytes != shown {
            shown = bytes;
            say("progress", json!({"bytes": bytes, "now": *shared.file.lock().unwrap()}));
        }
    }
    shared.stopped_up_to.store(u64::MAX, Relaxed);
    drop(jobs);
    if ended.recv_timeout(Duration::from_secs(200)).is_err() {
        disk.lock().unwrap().close();
    }
    ExitCode::SUCCESS
}

pub fn main(args: &[String]) -> ExitCode {
    if args.first().is_some_and(|a| a == "serve") {
        return serve();
    }
    let Ok(own) = std::env::current_exe() else { return ExitCode::FAILURE };
    let ended = Command::new(own).args(["movein", "serve"]).process_group(0).status();
    if ended.is_ok_and(|s| s.success()) { ExitCode::SUCCESS } else { ExitCode::FAILURE }
}
