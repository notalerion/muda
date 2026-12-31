// SPDX-License-Identifier: GPL-3.0-or-later
//! Old disks: which there are, opened so that nothing can be written to them, and closed again.
//!
//! `ro` is not enough. ext4 clears its list of deleted files that were still open even with `ro,noload`, btrfs replays its log.
//! So the partition is opened for reading and handed on as a loop device that is read only for the kernel itself.
// New: looked at devices.rs (mounts so that one can write), udisksctl (its loop-setup opens the file as the user, who may not) and the notes of ext4 and btrfs on `noload` and `rescue`

use super::bus::{Bus, Refused};
use crate::devices::{self, mounts, text, yes, Objects};
use serde_json::{json, Value};
use std::io::Read;
use std::os::fd::OwnedFd;
use std::path::PathBuf;
use std::sync::mpsc;
use std::time::Duration;

const NOT_FOR_FILES: [&str; 3] = ["c12a7328-f81f-11d2-ba4b-00a0c93ec93b", "e3c9e316-0b5c-4db8-817d-f92df00215ae", "de94bba4-06d1-4d40-a16a-bfd50179d6ac"];
const UNCHANGED_WHEN_RO: [&str; 2] = ["vfat", "exfat"];
const ANSWER: Duration = Duration::from_secs(20);
const TYPING: u64 = 180;

pub struct Why(pub &'static str, pub String);

impl From<String> for Why {
    fn from(text: String) -> Why {
        Why("udisks", text)
    }
}

fn why(kind: &'static str) -> impl Fn(Refused) -> Why {
    move |r| if r.is("NotAuthorized") { Why("permission", r.text) } else { Why(kind, r.text) }
}

fn of_the_system(object: &Value) -> bool {
    let block = &object["Block"];
    yes(&object["Swapspace"]["Active"])
        || mounts(object).iter().any(|m| !devices::OURS.iter().any(|ours| m.starts_with(ours)))
        || block["Configuration"].as_array().is_some_and(|c| c.iter().any(|entry| entry[0] == "fstab" || entry[0] == "crypttab"))
}

fn clear_of<'a>(every: &'a Objects, own: &str) -> Option<(&'a String, &'a Value)> {
    every.iter().find(|(_, o)| o["Block"]["CryptoBackingDevice"].as_str() == Some(own))
}

fn offered(every: &Objects) -> Vec<(&String, Value)> {
    let taken: Vec<&str> = every.values().filter(|o| of_the_system(o)).filter_map(|o| o["Block"]["IdUUID"].as_str()).filter(|id| !id.is_empty()).collect();
    let mut out = Vec::new();
    for (path, object) in every {
        let block = &object["Block"];
        let kind = block["IdType"].as_str().unwrap_or("");
        let part = object["Partition"]["Type"].as_str().unwrap_or("").to_lowercase();
        let device = text(&block["PreferredDevice"]);
        let made = object["Loop"].is_object() || device.starts_with("/dev/zram") || block["CryptoBackingDevice"].as_str().is_some_and(|b| b != "/");
        if !block.is_object() || made || yes(&block["HintIgnore"]) || NOT_FOR_FILES.contains(&part.as_str()) || block["Size"].as_u64().unwrap_or(0) == 0 {
            continue;
        }
        let bitlocker = kind == "BitLocker";
        let encrypted = object["Encrypted"].is_object();
        if !object["Filesystem"].is_object() && !encrypted && !bitlocker || of_the_system(object) || block["IdUUID"].as_str().is_some_and(|id| taken.contains(&id)) {
            continue;
        }
        let clear = clear_of(every, path);
        if clear.is_some_and(|(_, o)| of_the_system(o) || !o["Filesystem"].is_object() || o["Block"]["IdUUID"].as_str().is_some_and(|id| taken.contains(&id))) {
            continue;
        }
        let drive = block["Drive"].as_str().and_then(|d| every.get(d)).map_or(&Value::Null, |d| &d["Drive"]);
        let label = clear.map_or(block, |(_, o)| &o["Block"])["IdLabel"].as_str().unwrap_or("");
        out.push((path, json!({
            "id": path, "device": device, "label": label, "drive": devices::words(&format!("{} {}", text(&drive["Vendor"]), text(&drive["Model"]))),
            "fs": kind, "size": block["Size"], "outside": yes(&drive["Removable"]) || drive["ConnectionBus"] == "usb",
            "state": if bitlocker { "bitlocker" } else if encrypted && clear.is_none() { "locked" } else { "" },
        })));
    }
    out
}

pub fn list() -> Result<Vec<Value>, String> {
    Ok(offered(&devices::objects()?).into_iter().map(|(_, v)| v).collect())
}

#[derive(Default)]
pub struct Opened {
    pub folder: PathBuf,
    pub label: String,
    pub device: String,
    file_system: String,
    lent: Option<String>,
    unlocked: Option<String>,
}

fn answers(file: &OwnedFd) -> Result<(), Why> {
    let mut disk = std::fs::File::from(file.try_clone().map_err(|e| Why("udisks", e.to_string()))?);
    let (said, heard) = mpsc::channel();
    std::thread::spawn(move || {
        let mut start = vec![0; 1 << 20];
        let _ = said.send(disk.read_exact(&mut start));
    });
    match heard.recv_timeout(ANSWER) {
        Err(_) => Err(Why("silent", String::new())),
        Ok(Err(e)) if e.kind() != std::io::ErrorKind::UnexpectedEof => Err(Why("broken", e.to_string())),
        Ok(_) => Ok(()),
    }
}

fn options(fs: &str) -> &'static [&'static str] {
    match fs {
        "ext3" | "ext4" => &["ro,noload"],
        "btrfs" => &["ro,rescue=nologreplay", "ro"],
        "xfs" => &["ro,norecovery", "ro"],
        _ => &["ro"],
    }
}

fn mount(bus: &Bus, block: &str, fs: &str) -> Result<PathBuf, Why> {
    let mut last = Why("mount", String::new());
    for options in options(fs) {
        match bus.mount(block, options) {
            Ok(folder) => return Ok(folder.into()),
            Err(r) if r.is("NotAuthorized") => return Err(Why("permission", r.text)),
            Err(r) => last = Why(if fs == "ntfs" { "windows" } else { "unclean" }, r.text),
        }
    }
    Err(last)
}

fn wait_for_files(block: &str) -> Result<Objects, Why> {
    for _ in 0..80 {
        let every = devices::objects()?;
        if every.get(block).is_some_and(|o| o["Filesystem"].is_object()) {
            return Ok(every);
        }
        std::thread::sleep(Duration::from_millis(100));
    }
    Err(Why("nothing", String::new()))
}

impl Opened {
    pub fn open(&mut self, id: &str, password: &str) -> Result<(), Why> {
        let mut every = devices::objects()?;
        let (_, shown) = offered(&every).into_iter().find(|(path, _)| *path == id).ok_or(Why("away", String::new()))?;
        if shown["state"] == "bitlocker" {
            return Err(Why("bitlocker", String::new()));
        }
        self.device = shown["device"].as_str().unwrap_or("").into();
        self.label = [&shown["label"], &shown["drive"]].iter().filter_map(|v| v.as_str()).find(|v| !v.is_empty()).unwrap_or("USB").into();
        let bus = Bus::open(TYPING).map_err(why("udisks"))?;
        let mut block = id.to_string();
        if shown["state"] == "locked" {
            if password.is_empty() {
                return Err(Why("locked", String::new()));
            }
            block = bus.unlock_to_read(id, password).map_err(|r| if r.is("NotAuthorized") { Why("permission", r.text) } else { Why("wrong", r.text) })?;
            self.unlocked = Some(id.into());
            every = wait_for_files(&block)?;
        } else if let Some((clear, _)) = clear_of(&every, id) {
            block = clear.clone();
        }
        let object = every[&block].clone();
        let fs = object["Block"]["IdType"].as_str().unwrap_or("").to_string();
        if !mounts(&object).is_empty() {
            bus.unmount(&block, false).map_err(why("busy"))?;
        }
        if !yes(&object["Block"]["ReadOnly"]) && !UNCHANGED_WHEN_RO.contains(&fs.as_str()) {
            let file = bus.open_to_read(&block).map_err(why("udisks"))?;
            answers(&file)?;
            block = bus.loop_to_read(&file).map_err(why("udisks"))?;
            self.lent = Some(block.clone());
            let every = wait_for_files(&block)?;
            if !yes(&every[&block]["Block"]["ReadOnly"]) {
                return Err(Why("unclean", "the loop device can be written to".into()));
            }
        }
        self.folder = mount(&bus, &block, &fs)?;
        self.file_system = block;
        Ok(())
    }

    pub fn close(&mut self) {
        let Ok(bus) = Bus::open(60) else { return };
        let mounted = std::mem::take(&mut self.file_system);
        if !mounted.is_empty() && bus.unmount(&mounted, false).is_err() {
            let _ = bus.unmount(&mounted, true);
        }
        if let Some(lent) = self.lent.take() {
            let _ = bus.end_loop(&lent);
        }
        if let Some(own) = self.unlocked.take() {
            let _ = bus.lock(&own);
        }
    }
}
