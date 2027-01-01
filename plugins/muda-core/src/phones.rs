// SPDX-License-Identifier: GPL-3.0-or-later
//! The phones of KDE Connect, for as long as the shell wants to know.
//!
//!   muda-core phones    the state as one JSON line, again after every change:
//!     { ok, installed, running, name, devices: [{ id, name, type, here, paired, asks, waits, key, allowed, notes, battery, signal, media }], lacks, wall }
//!     and what has arrived: { came: { name, files, path, folder } }
//!
//! What one does with a phone is modules/near/phone.py.
// From: watch() of modules/near/phone.py, which kept 17 MB of Python for it

use crate::bus::{Arg, Bus, Refused};
use crate::util;
use serde_json::{json, Map, Value};
use std::collections::{BTreeMap, BTreeSet};
use std::os::unix::fs::MetadataExt;
use std::path::Path;
use std::process::{Command, ExitCode};
use std::time::{Duration, Instant, SystemTime};

const NAME: &str = "org.kde.kdeconnect";
const ROOT: &str = "/modules/kdeconnect";
const DAEMON: &str = "org.kde.kdeconnect.daemon";
const DEVICE: &str = "org.kde.kdeconnect.device";
const BUS: &str = "org.freedesktop.DBus";
/// Of all plug-ins, those that mean something to a person; true: on after pairing. The rest let the phone act on
/// this computer or read more than was asked for, so they wait for the user
const ALLOWED: &str = include_str!("../allowed.json");
const MOST_NOTES: usize = 60;
const LONGEST_NOTE: usize = 2000;
const CALM: Duration = Duration::from_millis(200);
const ALL_FILES_CAME: Duration = Duration::from_secs(1);
const ASK_AGAIN: Duration = Duration::from_secs(2);
const ASKED_AGAIN: u32 = 10;

struct Phones {
    bus: Bus,
    allowed: Map<String, Value>,
    wall: &'static str,
}

fn off(why: &Refused) -> bool {
    why.name.ends_with("ServiceUnknown") || why.name.ends_with("NameHasNoOwner")
}

fn device_path(id: &str) -> Result<String, Refused> {
    let plain = (1..=64).contains(&id.len()) && id.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'_' || b == b'-');
    if plain { Ok(format!("{ROOT}/devices/{}", id.replace('-', "_"))) } else { Err(Refused { name: String::new(), text: "gone".into() }) }
}

fn words(part: &Value, name: &str) -> String {
    part[name].as_str().unwrap_or_default().to_owned()
}

fn yes(part: &Value, name: &str) -> bool {
    part[name].as_bool().unwrap_or(false)
}

/// The firewall of the system that runs, if it is not Muda's own
fn wall() -> &'static str {
    let runs = |unit: &&str| util::run(Command::new("systemctl").args(["is-active", "--quiet", unit]), None, Duration::from_secs(5)).is_ok_and(|done| done.status.success());
    ["firewalld", "ufw"].into_iter().find(runs).unwrap_or("")
}

/// The path of a file that has just been written; nothing for a link. The other side can send any address as a link,
/// also one of a file that has been here for long
fn arrival(address: &str) -> Option<String> {
    let path = util::path_of(address).filter(|_| address.starts_with("file:///") && !address.to_lowercase().contains("%2f"))?;
    let file = std::fs::metadata(&path).ok().filter(std::fs::Metadata::is_file)?;
    let now = SystemTime::now().duration_since(SystemTime::UNIX_EPOCH).ok()?.as_secs();
    (now.abs_diff(file.ctime().unsigned_abs()) < 60).then_some(path)
}

impl Phones {
    fn ask(&self, path: &str, interface: &str, method: &str, args: &[Arg]) -> Result<Value, Refused> {
        self.bus.ask(NAME, path, interface, method, args).map(|said| said.into_iter().next().unwrap_or_default())
    }

    /// The properties of one part of a phone; null when it does not have it
    fn part(&self, path: &str, interface: &str) -> Value {
        self.ask(path, "org.freedesktop.DBus.Properties", "GetAll", &[Arg::Text(interface)]).unwrap_or_default()
    }

    fn of_the_bus(&self, method: &str, arg: &str) -> Value {
        self.bus.ask(BUS, "/org/freedesktop/DBus", BUS, method, &[Arg::Text(arg)]).ok().and_then(|said| said.into_iter().next()).unwrap_or_default()
    }

    fn ids(&self, only_paired: bool) -> Result<Vec<String>, Refused> {
        let found = self.ask(ROOT, DAEMON, "devices", &[Arg::Yes(false), Arg::Yes(only_paired)])?;
        Ok(found.as_array().into_iter().flatten().filter_map(|id| id.as_str().map(str::to_owned)).collect())
    }

    fn note(&self, path: &str, key: &str) -> Option<Value> {
        let p = self.part(&format!("{path}/notifications/{key}"), &format!("{DEVICE}.notifications.notification"));
        let text = Some(words(&p, "text")).filter(|t| !t.is_empty()).unwrap_or_else(|| words(&p, "ticker"));
        let (title, icon) = (words(&p, "title"), words(&p, "iconPath"));
        let icon = if icon.starts_with('/') && Path::new(&icon).is_file() { icon } else { String::new() };
        (!title.is_empty() || !text.is_empty()).then(|| {
            json!({ "id": key, "app": words(&p, "appName"), "title": title, "text": text.chars().take(LONGEST_NOTE).collect::<String>(), "icon": icon,
                    "answers": !words(&p, "replyId").is_empty(), "closes": yes(&p, "dismissable"), "silent": yes(&p, "silent") })
        })
    }

    fn device(&self, id: &str) -> Result<Option<Value>, Refused> {
        let path = device_path(id)?;
        let p = self.part(&path, DEVICE);
        if p.as_object().is_none_or(Map::is_empty) {
            return Ok(None);
        }
        let state = p["pairState"].as_i64().unwrap_or(0);
        let (paired, here) = (state == 3, yes(&p, "isReachable"));
        let key = if matches!(state, 1 | 2) { words(&p, "verificationKey") } else { String::new() };
        let mut d = json!({ "id": id, "name": words(&p, "name"), "type": p["type"].as_str().unwrap_or("phone"), "here": here, "paired": paired, "asks": state == 2,
                            "waits": state == 1, "key": key, "allowed": {}, "notes": [], "battery": null, "signal": null, "media": null });
        if !paired {
            return Ok(Some(d));
        }
        let known: Vec<&str> = p["supportedPlugins"].as_array().into_iter().flatten().filter_map(Value::as_str).collect();
        for plugin in self.allowed.keys() {
            let full = format!("kdeconnect_{plugin}");
            if known.contains(&full.as_str()) {
                d["allowed"][plugin] = self.ask(&path, DEVICE, "isPluginEnabled", &[Arg::Text(&full)])?;
            }
        }
        if !here {
            return Ok(Some(d));
        }
        let part = |plugin: &str| if yes(&d["allowed"], plugin) { self.part(&format!("{path}/{plugin}"), &format!("{DEVICE}.{plugin}")) } else { Value::Null };
        let (b, c, m) = (part("battery"), part("connectivity_report"), part("mprisremote"));
        let notes = if yes(&d["allowed"], "notifications") { self.ask(&format!("{path}/notifications"), &format!("{DEVICE}.notifications"), "activeNotifications", &[]).unwrap_or_default() } else { Value::Null };
        d["notes"] = notes.as_array().into_iter().flatten().filter_map(Value::as_str).take(MOST_NOTES).filter_map(|key| self.note(&path, key)).collect();
        if let Some(level) = b["charge"].as_i64().filter(|level| *level >= 0) {
            d["battery"] = json!({ "level": level, "charging": yes(&b, "isCharging") });
        }
        if let Some(bars) = c["cellularNetworkStrength"].as_i64().filter(|bars| *bars >= 0 && !words(&c, "cellularNetworkType").is_empty()) {
            d["signal"] = json!({ "type": c["cellularNetworkType"], "bars": bars });
        }
        if !words(&m, "title").is_empty() {
            let art = Some(words(&m, "localAlbumArtUrl")).filter(|a| a.starts_with("file://")).unwrap_or_default();
            d["media"] = json!({ "title": m["title"], "artist": words(&m, "artist"), "player": words(&m, "player"), "playing": yes(&m, "isPlaying"), "art": art });
        }
        Ok(Some(d))
    }

    fn all(&self) -> Result<(Value, Vec<Value>), Refused> {
        let name = self.ask(ROOT, DAEMON, "announcedName", &[])?;
        let mut found = vec![];
        for id in self.ids(false)? {
            found.extend(self.device(&id)?.filter(|d| yes(d, "paired") || yes(d, "here")));
        }
        found.sort_by_key(|d| (!yes(d, "paired"), !yes(d, "here"), words(d, "name").to_lowercase()));
        Ok((name, found))
    }

    fn state(&self) -> Value {
        let on = self.of_the_bus("NameHasOwner", NAME) == true;
        let installed = util::which("kdeconnectd").is_some() || Path::new("/usr/lib/kdeconnectd").exists();
        let lacks: Vec<_> = ["sshfs", "scrcpy", "qrencode"].into_iter().filter(|p| util::which(p).is_none()).collect();
        let (running, (name, devices)) = match on.then(|| self.all()) {
            None => (false, (json!(""), vec![])),
            Some(Ok(found)) => (true, found),
            Some(Err(why)) => (!off(&why), (json!(""), vec![])),
        };
        json!({ "ok": true, "installed": installed, "running": running, "name": name, "devices": devices, "lacks": lacks, "wall": self.wall })
    }

    /// A phone that was paired just now: what lets it act on this computer is off until the user wants it. False when not all of it is off
    fn careful(&self, id: &str) -> bool {
        let Ok(path) = device_path(id) else { return false };
        let refused = self.allowed.iter().filter(|(_, on)| **on == false).filter(|(plugin, _)| {
            self.ask(&path, DEVICE, "setPluginEnabled", &[Arg::Text(&format!("kdeconnect_{plugin}")), Arg::Yes(false)]).is_err()
        });
        refused.count() == 0
    }
}

#[derive(Default)]
struct Seen {
    last: Value,
    /// Nothing until KDE Connect has answered once: a slow answer must not make every phone look new
    paired: Option<BTreeSet<String>>,
    unsure: u32,
}

impl Seen {
    /// Says the state when it is another one; the answer is when to look again by itself
    fn look(&mut self, phones: &Phones) -> Option<Instant> {
        let here: Option<BTreeSet<String>> = phones.ids(true).ok().map(|ids| ids.into_iter().collect());
        let mut open_still = BTreeSet::new();
        if let Some(here) = &here {
            let before = self.paired.as_ref().unwrap_or(here);
            open_still = here.difference(before).filter(|id| !phones.careful(id)).cloned().collect();
            self.paired = Some(here.difference(&open_still).cloned().collect());
        }
        let now = phones.state();
        let unsure = now["running"] == true && (here.is_none() || !open_still.is_empty());
        self.unsure = if unsure { self.unsure + 1 } else { 0 };
        if now != self.last {
            println!("{now}");
            self.last = now;
        }
        (1..=ASKED_AGAIN).contains(&self.unsure).then(|| Instant::now() + ASK_AGAIN)
    }
}

fn tell(phones: &Phones, path: &str, files: &[String]) {
    let name = words(&phones.part(path.trim_end_matches("/share"), DEVICE), "name");
    let folder = Path::new(&files[0]).parent().map(|p| p.to_string_lossy().into_owned());
    println!("{}", json!({ "came": { "name": name, "files": files.len(), "path": files[0], "folder": folder } }));
}

pub fn main() -> ExitCode {
    let (Some(bus), Ok(allowed)) = (Bus::of_the_user(), serde_json::from_str(ALLOWED)) else { return ExitCode::FAILURE };
    let phones = Phones { bus, allowed, wall: wall() };
    for which in [format!("type='signal',sender='{NAME}'"), format!("type='signal',sender='{BUS}',member='NameOwnerChanged',arg0='{NAME}'")] {
        if phones.bus.ask(BUS, "/org/freedesktop/DBus", BUS, "AddMatch", &[Arg::Text(&which)]).is_err() {
            return ExitCode::FAILURE;
        }
    }
    let mut seen = Seen::default();
    let mut look_at = Some(Instant::now());
    let mut came: BTreeMap<String, (Vec<String>, Instant)> = BTreeMap::new();
    loop {
        loop {
            let Ok(heard) = phones.bus.heard() else { return ExitCode::SUCCESS };
            let Some(heard) = heard else { break };
            look_at.get_or_insert_with(|| Instant::now() + CALM);
            // Anybody may send a signal to this program alone
            if heard.member() != "shareReceived" || phones.of_the_bus("GetNameOwner", NAME) != heard.sender() {
                continue;
            }
            if let Some(file) = heard.all().first().and_then(Value::as_str).and_then(arrival) {
                let (files, until) = came.entry(heard.path()).or_insert_with(|| (vec![], Instant::now()));
                files.push(file);
                *until = Instant::now() + ALL_FILES_CAME;
            }
        }
        let now = Instant::now();
        let (whole, still): (BTreeMap<_, _>, BTreeMap<_, _>) = std::mem::take(&mut came).into_iter().partition(|(_, (_, until))| *until <= now);
        came = still;
        whole.iter().for_each(|(path, (files, _))| tell(&phones, path, files));
        let looks = look_at.is_some_and(|at| at <= now);
        if looks {
            look_at = seen.look(&phones);
        }
        if looks || !whole.is_empty() {
            continue; // what came while it asked lies here already, poll would not wake for it
        }
        let next = came.values().map(|(_, until)| *until).chain(look_at).min();
        let patience = next.map_or(-1, |at| at.saturating_duration_since(now).as_millis() as i32 + 1);
        // The second: the shell has gone
        let mut fds = [libc::pollfd { fd: phones.bus.fd(), events: libc::POLLIN, revents: 0 }, libc::pollfd { fd: 1, events: 0, revents: 0 }];
        unsafe { libc::poll(fds.as_mut_ptr(), 2, patience) };
        if fds[1].revents & (libc::POLLERR | libc::POLLHUP) != 0 {
            return ExitCode::SUCCESS;
        }
    }
}
