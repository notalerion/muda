// SPDX-License-Identifier: GPL-3.0-or-later
//! Drives that can be taken out, and what this computer is made of.
//!
//!   muda-core devices drives         JSON: { ok, drives: [{ id, name, usb, nodes, plugged, volumes: [{ device, label, fs, size, mount, locked, readOnly }] }] },
//!                                    nodes: its names in the log of the kernel; plugged: another number each time it is plugged in, or its card;
//!                                    readOnly: "drive" when it takes no writing itself, "fault" when the kernel took the right away after one, else empty
//!   muda-core devices mount DEVICE   mounts a file system for the user: { ok, path }; { ok: false, error, restart: true } when only the next start can read it
//!   muda-core devices photos DEVICE  whether a camera's folder is on it: { ok, photos }. What is not open is opened for reading only, and closed again
//!   muda-core devices unlock DEVICE  opens an encrypted drive, the password comes on stdin, and mounts it: { ok, path, wrong }
//!   muda-core devices eject ID       unmounts all of a drive and switches it off: { ok, error, holders: [{ name, writes, pids }] }, pids: the program, then those that started it
//!   muda-core devices free ID        answers { ok } once no program of this user has anything open on a drive; a line on stdin: look again, its end: stop
//!   muda-core devices phones         JSON: { ok, phones: [{ id, name, kind, address, place }] }, place: its folder in /sys, kind: files, apple or camera
//!   muda-core devices usb            JSON: { ok, devices: [{ id, name }] }: what is plugged in and can be taken out, without hubs and sticks for Wi-Fi or Bluetooth, id: vendor:product:serial
//!   muda-core devices undriven PATH...  which of these USB devices (DEVPATH of udev) get their driver only after a restart: { ok, boot, names }
//!   muda-core devices tree           JSON: { ok, computer, groups: [{ kind, devices: [{ name, driver, maker, place, bus }] }] }
//!
//! UDisks2 over D-Bus (busctl) and the udev database. It reads, mounts and unmounts; it never formats
//! or writes to a drive. The permission question, if there is one, is polkit's.

use crate::{bins, util, watch};
use rustix::fs::inotify::WatchFlags;
use rustix::process::{pidfd_open, Pid, PidfdFlags};
use serde_json::{json, Map, Value};
use std::collections::{BTreeMap, BTreeSet, HashMap};
use std::ffi::CString;
use std::fs;
use std::io::Read;
use std::os::fd::{AsRawFd, OwnedFd};
use std::path::{Path, PathBuf};
use std::process::{Command, ExitCode};
use std::time::Duration;

pub const U: &str = "org.freedesktop.UDisks2";
const ROOT: &str = "/org/freedesktop/UDisks2";
/// Where UDisks2 mounts for a user. What is mounted elsewhere belongs to the system or to somebody's own setup
pub const OURS: [&str; 2] = ["/run/media/", "/media/"];
/// A slow stick writes for a long time what a copy left in memory
const WRITING: u64 = 3600;
const FILES_CLOSE_IN_A_ROW: Duration = Duration::from_secs(1);

pub type Answer = Result<Value, String>;
/// By path: the interfaces without their common beginning, and their properties
pub type Objects = BTreeMap<String, Value>;

fn bus(path: &str, interface: &str, method: &str, args: &[&str]) -> Answer {
    bus_for(120, path, interface, method, args)
}

fn bus_for(seconds: u64, path: &str, interface: &str, method: &str, args: &[&str]) -> Answer {
    let mut ask = Command::new("busctl");
    ask.args(["--json=short", "--system", &format!("--timeout={seconds}"), "call", U, path, interface, method]).args(args);
    let done = util::run(&mut ask, None, Duration::from_secs(seconds + 30)).map_err(|e| e.to_string())?;
    if !done.status.success() {
        let said = util::text(done.stderr);
        let said = said.trim();
        let said = said.strip_prefix("Call failed: ").unwrap_or(said);
        return Err(if said.is_empty() { "UDisks2 does not answer".into() } else { said.into() });
    }
    if done.stdout.trim_ascii().is_empty() {
        return Ok(Value::Null);
    }
    let mut answer: Value = serde_json::from_slice(&done.stdout).map_err(|e| e.to_string())?;
    Ok(answer["data"].take())
}

/// A path comes as numbers with a zero at the end
pub fn text(value: &Value) -> String {
    match value {
        Value::Array(bytes) => {
            let bytes = bytes.iter().filter_map(|b| b.as_u64().map(|b| b as u8)).collect();
            util::text(bytes).trim_end_matches('\0').into()
        }
        Value::String(text) => text.clone(),
        _ => String::new(),
    }
}

pub fn objects() -> Result<Objects, String> {
    let mut found = bus(ROOT, "org.freedesktop.DBus.ObjectManager", "GetManagedObjects", &[])?;
    let Value::Object(all) = found[0].take() else { return Err("UDisks2 does not answer".into()) };
    let plain = |props: Value| match props {
        Value::Object(props) => props.into_iter().map(|(key, mut v)| (key, v["data"].take())).collect::<Map<_, _>>().into(),
        _ => json!({}),
    };
    let short = |name: String| name.strip_prefix(U).and_then(|n| n.strip_prefix('.')).map(String::from).unwrap_or(name);
    Ok(all
        .into_iter()
        .map(|(path, parts)| match parts {
            Value::Object(parts) => (path, parts.into_iter().map(|(name, props)| (short(name), plain(props))).collect::<Map<_, _>>().into()),
            _ => (path, json!({})),
        })
        .collect())
}

pub fn yes(value: &Value) -> bool {
    value.as_bool() == Some(true)
}

pub fn mounts(block: &Value) -> Vec<String> {
    block["Filesystem"]["MountPoints"].as_array().map(|all| all.iter().map(text).collect()).unwrap_or_default()
}

/// `ro` of a partition follows its disk, `ReadOnly` of UDisks2 does not: https://github.com/torvalds/linux/blob/v6.18/block/genhd.c, set_disk_ro_uevent
fn takes_no_writing(block: &Value) -> bool {
    let device = text(&block["Device"]);
    util::read(Path::new("/sys/class/block").join(device.trim_start_matches("/dev/")).join("ro")).trim() == "1"
}

/// https://github.com/torvalds/linux/blob/v6.18/Documentation/ABI/stable/sysfs-block, diskseq
fn plugged(nodes: &[String]) -> u64 {
    nodes.iter().find_map(|node| util::read(Path::new("/sys/class/block").join(node).join("diskseq")).trim().parse().ok()).unwrap_or(0)
}

fn drives(every: &Objects) -> Vec<Value> {
    let mut out = Vec::new();
    let faults = watch::forced_read_only(&bins::mounts());
    for (path, parts) in every {
        let drive = &parts["Drive"];
        let kind = drive["ConnectionBus"].as_str().unwrap_or("");
        if !drive.is_object() || !(yes(&drive["Removable"]) || matches!(kind, "usb" | "sdio")) {
            continue;
        }
        let (mut volumes, mut system, mut nodes) = (Vec::new(), false, Vec::new());
        let kernel_name = |block: &Value| text(&block["Device"]).trim_start_matches("/dev/").to_string();
        for (own, block) in every {
            let b = &block["Block"];
            if b["Drive"].as_str() != Some(path) {
                continue;
            }
            nodes.push(kernel_name(b));
            system |= yes(&b["HintSystem"]) || yes(&block["Swapspace"]["Active"]);
            if yes(&b["HintIgnore"]) {
                continue;
            }
            let mut locked = !block["Encrypted"].is_null();
            // Opened: the file system is on another device
            let clear = if locked { every.values().find(|o| o["Block"]["CryptoBackingDevice"].as_str() == Some(own)) } else { None };
            locked &= clear.is_none();
            nodes.extend(clear.map(|o| kernel_name(&o["Block"])));
            let protected = takes_no_writing(b);
            let block = clear.unwrap_or(block);
            let b = &block["Block"];
            if block["Filesystem"].is_null() && !locked {
                continue;
            }
            let mounts = mounts(block);
            system |= mounts.iter().any(|m| !OURS.iter().any(|ours| m.starts_with(ours)));
            let never_written = yes(&drive["Optical"]) || matches!(b["IdType"].as_str(), Some("iso9660" | "udf"));
            let read_only = if never_written {
                ""
            } else if protected {
                "drive"
            } else if mounts.iter().any(|m| faults.values().any(|place| place == m)) {
                "fault"
            } else {
                ""
            };
            volumes.push(json!({"device": text(&b["PreferredDevice"]), "label": b["IdLabel"], "fs": b["IdType"], "size": b["Size"],
                                "mount": mounts.first().map_or("", String::as_str), "locked": locked, "readOnly": read_only}));
        }
        // An empty card reader is not a drive to take out. Nor is the disk this system runs from
        if volumes.is_empty() || system {
            continue;
        }
        let name = format!("{} {}", text(&drive["Vendor"]), text(&drive["Model"]));
        let name = words(&name);
        out.push(json!({"id": path, "name": if name.is_empty() { "USB" } else { &name }, "usb": kind == "usb",
                        "plugged": plugged(&nodes), "nodes": nodes, "volumes": volumes}));
    }
    out
}

pub fn words(text: &str) -> String {
    text.split_whitespace().collect::<Vec<_>>().join(" ")
}

/// The password goes through a pipe: the arguments of a program can be read by everybody
fn unlock(device: &str, password: &[u8]) -> Answer {
    let every = objects()?;
    if !drives(&every).iter().any(|d| d["volumes"].as_array().is_some_and(|all| all.iter().any(|v| v["device"] == device && yes(&v["locked"])))) {
        return Err("This drive is not there any more".into());
    }
    let own = every.iter().find(|(_, o)| text(&o["Block"]["PreferredDevice"]) == device).map(|(path, _)| path.clone()).unwrap_or_default();
    let mut ask = Command::new("udisksctl");
    ask.env("LC_ALL", "C").args(["unlock", "--block-device", device, "--key-file", "/dev/stdin"]);
    let done = util::run(&mut ask, Some(password), Duration::from_secs(150)).map_err(|e| e.to_string())?;
    if !done.status.success() {
        let said = util::text(done.stderr);
        let wrong = ["passphrase", "No key available", "Operation not permitted"].iter().any(|w| said.contains(w));
        return Ok(json!({"ok": false, "wrong": wrong, "error": said.trim()}));
    }
    // What is inside is looked at only now, and that takes a moment
    for _ in 0..50 {
        let every = objects()?;
        if let Some((path, _)) = every.iter().find(|(_, o)| o["Block"]["CryptoBackingDevice"] == own && o["Filesystem"].is_object()) {
            let path = bus(path, &format!("{U}.Filesystem"), "Mount", &["a{sv}", "0"])?;
            return Ok(json!({"ok": true, "path": path[0]}));
        }
        std::thread::sleep(Duration::from_millis(100));
    }
    Err("There is no file system in it that can be opened".into())
}

#[derive(PartialEq)]
struct Holder {
    name: String,
    writes: bool,
    files: BTreeSet<PathBuf>,
}

fn holders_of_this_user(folders: &[String]) -> BTreeMap<i32, Holder> {
    let within = |at: &Path| folders.iter().any(|folder| at.starts_with(folder));
    let link = |path: &Path| fs::read_link(path).ok().filter(|to| within(to));
    let writable = |info: &Path| {
        let flags = util::read(info).lines().find_map(|l| l.strip_prefix("flags:")).map(|f| u32::from_str_radix(f.trim(), 8).unwrap_or(0));
        flags.unwrap_or(0) & 3 != 0
    };
    let mut found = BTreeMap::new();
    for process in util::sorted("/proc") {
        let Some(pid) = process.file_name().and_then(|n| n.to_str()?.parse::<i32>().ok()) else { continue };
        let open: Vec<_> = util::sorted(process.join("fd")).into_iter().filter_map(|fd| link(&fd).map(|to| (fd, to))).collect();
        let writes = open.iter().any(|(fd, _)| fd.file_name().is_some_and(|n| writable(&process.join("fdinfo").join(n))));
        let mapped = || util::read(process.join("maps")).lines().any(|l| l.find('/').is_some_and(|at| within(Path::new(&l[at..]))));
        if !open.is_empty() || link(&process.join("cwd")).is_some() || link(&process.join("root")).is_some() || mapped() {
            let name = util::read(process.join("comm")).trim().into();
            found.insert(pid, Holder { name, writes, files: open.into_iter().map(|(_, to)| to).collect() });
        }
    }
    found
}

fn parent(pid: &i32) -> Option<i32> {
    let stat = util::read(format!("/proc/{pid}/stat"));
    stat.rsplit_once(')')?.1.split_whitespace().nth(1)?.parse().ok().filter(|&p| p > 1)
}

fn told(found: &BTreeMap<i32, Holder>) -> Vec<Value> {
    let line = |pid| std::iter::successors(Some(pid), parent).collect::<Vec<i32>>();
    found.iter().map(|(&pid, h)| json!({"name": h.name, "writes": h.writes, "pids": line(pid)})).collect()
}

struct EndsAndCloses {
    notes: util::Notes,
    ends: Vec<OwnedFd>,
}

impl EndsAndCloses {
    fn of(found: &BTreeMap<i32, Holder>) -> Result<Self, String> {
        let notes = util::Notes::new();
        if notes.fd() < 0 {
            return Err("Too many programs listen to files already".into());
        }
        for file in found.values().flat_map(|h| &h.files) {
            notes.watch(file, WatchFlags::CLOSE);
        }
        let end = |&pid: &i32| pidfd_open(Pid::from_raw(pid)?, PidfdFlags::empty()).ok();
        Ok(Self { notes, ends: found.keys().filter_map(end).collect() })
    }

    fn wait_while_asked(&self) -> bool {
        let mut fds: Vec<_> = [0, self.notes.fd()]
            .into_iter()
            .chain(self.ends.iter().map(|e| e.as_raw_fd()))
            .map(|fd| libc::pollfd { fd, events: libc::POLLIN, revents: 0 })
            .collect();
        unsafe { libc::poll(fds.as_mut_ptr(), fds.len() as libc::nfds_t, -1) };
        std::thread::sleep(FILES_CLOSE_IN_A_ROW);
        self.notes.each(|_, _, _| {});
        let mut said = [0u8; 4096];
        fds[0].revents == 0 || unsafe { libc::read(0, said.as_mut_ptr().cast(), said.len()) } > 0
    }
}

fn free(drive: &str) -> Answer {
    let every = objects()?;
    let folders: Vec<_> = every.values().filter(|parts| drive_of(&every, parts) == drive).flat_map(mounts).collect();
    let mut found = holders_of_this_user(&folders);
    let mut letting = EndsAndCloses::of(&found)?;
    loop {
        let now = holders_of_this_user(&folders);
        if now.is_empty() {
            return Ok(json!({"ok": true}));
        }
        if now != found {
            letting = EndsAndCloses::of(&now)?;
            found = now;
            std::thread::sleep(FILES_CLOSE_IN_A_ROW);
        } else if !letting.wait_while_asked() {
            return Err("Nobody waits any more".into());
        }
    }
}

fn drive_of<'a>(every: &'a Objects, parts: &'a Value) -> &'a str {
    let own = &parts["Block"];
    let behind = own["CryptoBackingDevice"].as_str().and_then(|b| every.get(b)).map_or(own, |b| &b["Block"]);
    behind["Drive"].as_str().unwrap_or("")
}

fn block_of(device: &str) -> Result<String, String> {
    let fits = |c: char| c.is_alphanumeric() || "_./+:-".contains(c);
    if !device.strip_prefix("/dev/").is_some_and(|rest| !rest.is_empty() && rest.chars().all(fits)) {
        return Err("Not a drive".into());
    }
    let real = fs::canonicalize(device).unwrap_or_else(|_| device.into());
    let name = real.file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_default();
    let name: String = name.chars().map(|c| if c.is_ascii_alphanumeric() { c.into() } else { format!("_{:02x}", c as u32) }).collect();
    Ok(format!("{ROOT}/block_devices/{name}"))
}

fn mount(device: &str) -> Answer {
    match bus(&block_of(device)?, &format!("{U}.Filesystem"), "Mount", &["a{sv}", "0"]) {
        Ok(path) => Ok(json!({"ok": true, "path": path[0]})),
        Err(error) if error.contains("unknown filesystem type") && running_modules_gone() => Ok(json!({"ok": false, "restart": true, "error": error})),
        Err(error) => Err(error),
    }
}

fn photos(device: &str) -> Answer {
    let (block, files) = (block_of(device)?, format!("{U}.Filesystem"));
    let has = |folder: &str| fs::symlink_metadata(Path::new(folder).join("DCIM")).is_ok_and(|m| m.is_dir());
    let open = objects()?.get(&block).map(mounts).unwrap_or_default();
    if let Some(folder) = open.first() {
        return Ok(json!({"ok": true, "photos": has(folder)}));
    }
    let path = bus(&block, &files, "Mount", &["a{sv}", "1", "options", "s", "ro"])?;
    let found = has(path[0].as_str().unwrap_or(""));
    // `force` is a lazy unmount: https://storaged.org/doc/udisks2-api/latest/gdbus-org.freedesktop.UDisks2.Filesystem.html
    if bus(&block, &files, "Unmount", &["a{sv}", "0"]).is_err() {
        bus(&block, &files, "Unmount", &["a{sv}", "1", "force", "b", "true"])?;
    }
    Ok(json!({"ok": true, "photos": found}))
}

fn eject(drive: &str) -> Answer {
    let every = objects()?;
    // Only what the list offers, never the disk the system is on
    if !drives(&every).iter().any(|d| d["id"] == drive) {
        return Err("This drive is not there any more".into());
    }
    let call = |path: &str, part: &str, method: &str| bus_for(WRITING, path, &format!("{U}.{part}"), method, &["a{sv}", "0"]);
    for (path, parts) in every.iter().filter(|(_, parts)| drive_of(&every, parts) == drive) {
        for folder in mounts(parts) {
            if let Err(error) = call(path, "Filesystem", "Unmount") {
                return Ok(json!({"ok": false, "error": error, "holders": told(&holders_of_this_user(&[folder]))}));
            }
        }
    }
    for (path, parts) in &every {
        if parts["Block"]["Drive"] == drive && parts["Encrypted"]["CleartextDevice"].as_str().is_some_and(|c| c != "/") {
            call(path, "Encrypted", "Lock")?;
        }
    }
    // Some readers can do neither; unmounted is safe enough
    let has = &every[drive]["Drive"];
    if yes(&has["CanPowerOff"]) {
        call(drive, "Drive", "PowerOff")?;
    } else if yes(&has["Ejectable"]) {
        call(drive, "Drive", "Eject")?;
    }
    Ok(json!({"ok": true}))
}

const ADB: &str = "ff42";

type Properties<'a> = HashMap<&'a str, &'a str>;

fn udev(only: &[&str]) -> Result<String, String> {
    let done = util::run(Command::new("udevadm").args(["info", "--export-db"]).args(only), None, Duration::from_secs(30)).map_err(|e| e.to_string())?;
    Ok(util::text(done.stdout))
}

fn properties(part: &str) -> Properties<'_> {
    part.split('\n').filter_map(|line| line.strip_prefix("E: ")?.split_once('=')).collect()
}

fn gives_more_than_adb(interfaces: &str) -> bool {
    interfaces.split(':').any(|i| i.starts_with("06") || (i.starts_with("ff") && !i.starts_with(ADB)))
}

fn phone_kind(d: &Properties, cameras: bool) -> Option<&'static str> {
    let is = |key: &str| d.get(key) == Some(&"1");
    if is("USBMUX_SUPPORTED") {
        Some("apple")
    } else if is("ID_MTP_DEVICE") && gives_more_than_adb(d.get("ID_USB_INTERFACES").unwrap_or(&"")) {
        Some("files")
    } else if is("ID_GPHOTO2") && cameras {
        Some("camera")
    } else {
        None
    }
}

fn phone(d: &Properties, cameras: bool) -> Option<Value> {
    if d.get("DEVTYPE") != Some(&"usb_device") {
        return None;
    }
    let kind = phone_kind(d, cameras)?;
    let path = d.get("DEVPATH")?;
    let address = match kind {
        "apple" => "afc:/".into(),
        "camera" => "camera:/".into(),
        _ => format!("mtp:udi=/org/kde/solid/udev/sys{path}/"),
    };
    let name = words(&util::read(format!("/sys{path}/product")).replace('_', " "));
    Some(json!({"id": d.get("ID_SERIAL_SHORT").unwrap_or(path), "name": name, "kind": kind, "address": address, "place": format!("/sys{path}")}))
}

fn phones() -> Answer {
    let cameras = Path::new("/usr/lib/qt6/plugins/kf6/kio/kio_kamera.so").exists();
    let every = udev(&["--subsystem-match=usb"])?;
    let found: Vec<Value> = every.split("\n\n").filter_map(|part| phone(&properties(part), cameras)).collect();
    Ok(json!({"ok": true, "phones": found}))
}

const USB_HUB: &str = "09";
const USB_RADIO: &str = "e0";

fn is_radio_stick(place: &Path) -> bool {
    util::sorted(place).iter().any(|part| ["ieee80211", "bluetooth"].iter().any(|kind| part.join(kind).is_dir()))
}

fn usb_device(place: &Path) -> Option<Value> {
    let says = |name: &str| util::read(place.join(name)).trim().to_owned();
    let (vendor, product) = (says("idVendor"), says("idProduct"));
    if vendor.is_empty() || says("removable") == "fixed" || [USB_HUB, USB_RADIO].contains(&says("bDeviceClass").as_str()) || is_radio_stick(place) {
        return None;
    }
    let id = format!("{vendor}:{product}:{}", says("serial"));
    Some(json!({"id": id, "name": usb_name(place)}))
}

fn usb_name(place: &Path) -> String {
    let says = |name: &str| util::read(place.join(name)).trim().to_owned();
    let name = [says("product"), says("manufacturer")].into_iter().find(|n| !n.is_empty());
    words(&name.unwrap_or_else(|| format!("USB {}:{}", says("idVendor"), says("idProduct"))).replace('_', " "))
}

fn usb() -> Answer {
    let places = fs::read_dir("/sys/bus/usb/devices").map_err(|e| e.to_string())?;
    let mut found: Vec<Value> = places.flatten().filter_map(|entry| usb_device(&entry.path())).collect();
    found.sort_by_key(|d| text(&d["name"]));
    found.dedup_by(|a, b| a["id"] == b["id"]);
    Ok(json!({"ok": true, "devices": found}))
}

const MODULES: &str = "/usr/lib/modules";

fn running_modules_gone() -> bool {
    let release = util::read("/proc/sys/kernel/osrelease");
    let own = Path::new(MODULES).join(release.trim());
    !release.trim().is_empty() && Path::new(MODULES).is_dir() && !own.join("kernel").exists() && !own.join("pkgbase").exists()
}

fn usb_patterns(aliases: &str) -> Vec<CString> {
    let pattern = |line: &str| line.strip_prefix("alias ")?.split(' ').next().filter(|p| p.starts_with("usb:")).and_then(|p| CString::new(p).ok());
    aliases.lines().filter_map(pattern).collect()
}

fn known_to_an_installed_kernel(alias: &str, patterns: &[CString]) -> bool {
    let Ok(alias) = CString::new(alias) else { return false };
    patterns.iter().any(|p| unsafe { libc::fnmatch(p.as_ptr(), alias.as_ptr(), 0) } == 0)
}

fn undriven(places: &[&str]) -> Answer {
    if !running_modules_gone() {
        return Ok(json!({"ok": true, "boot": "", "names": []}));
    }
    let patterns: Vec<CString> = util::sorted(MODULES).iter().flat_map(|kernel| usb_patterns(&util::read(kernel.join("modules.alias")))).collect();
    let waits = |device: &Path| {
        let parts = util::sorted(device).into_iter().filter(|part| part.join("bInterfaceNumber").exists() && !part.join("driver").exists());
        parts.into_iter().any(|part| known_to_an_installed_kernel(util::read(part.join("modalias")).trim(), &patterns))
    };
    let devices = places.iter().filter(|place| place.starts_with("/devices/") && !place.contains("/../")).map(|place| PathBuf::from(format!("/sys{place}")));
    let names: Vec<String> = devices.filter(|device| waits(device)).map(|device| usb_name(&device)).collect();
    Ok(json!({"ok": true, "boot": util::read("/proc/sys/kernel/random/boot_id").trim(), "names": names}))
}

// ---- Device page ----

const ORDER: [&str; 16] = [
    "sound", "battery", "bluetooth", "camera", "disk", "display", "hid", "keyboard", "mouse", "monitor", "network", "printer", "processor", "storage",
    "system", "usb",
];

fn pci(class: &str) -> &'static str {
    if class.starts_with("0c03") {
        return "usb";
    }
    match class.get(..2) {
        Some("01") => "storage",
        Some("02" | "0d") => "network",
        Some("03") => "display",
        Some("04") => "sound",
        _ => "system",
    }
}

fn link_name(path: impl AsRef<Path>) -> Option<String> {
    Some(fs::canonicalize(path).ok()?.file_name()?.to_string_lossy().into_owned())
}

/// The driver of a device, or of the one it hangs on
fn driver_of(path: &str) -> String {
    let full = format!("/sys{path}");
    // Up to /sys/devices, which is none
    Path::new(&full).ancestors().take_while(|at| at.components().count() > 3).find_map(|at| link_name(at.join("driver"))).unwrap_or_default()
}

/// A USB device is run by the drivers of its parts
fn usb_driver(path: &str) -> String {
    let mut found: Vec<String> = util::sorted(format!("/sys{path}"))
        .into_iter()
        .filter(|p| p.file_name().is_some_and(|n| n.to_string_lossy().contains(':')))
        .filter_map(|p| link_name(p.join("driver")))
        .collect();
    found.sort();
    found.dedup();
    found.join(", ")
}

fn monitor_name(edid: &[u8]) -> String {
    let parts = (54..edid.len().min(126)).step_by(18).map(|at| &edid[at..edid.len().min(at + 18)]);
    let name = parts.into_iter().find_map(|part| part.strip_prefix(b"\0\0\0\xfc")).and_then(|part| part.get(1..)).unwrap_or(&[]);
    name.iter().map(|&b| if b < 128 { b as char } else { '\u{fffd}' }).collect::<String>().trim().into()
}

#[derive(Default)]
struct Groups(HashMap<&'static str, Vec<Value>>);

impl Groups {
    fn add(&mut self, kind: &'static str, name: &str, driver: &str, maker: &str, place: &str, bus: &str) {
        let name = words(&name.replace('_', " ").replace('"', ""));
        let entry = json!({"name": name, "driver": driver, "maker": maker, "place": place, "bus": bus});
        let group = self.0.entry(kind).or_default();
        if !name.is_empty() && !group.contains(&entry) {
            group.push(entry);
        }
    }
}

fn tree() -> Answer {
    let mut groups = Groups::default();
    for part in udev(&[])?.split("\n\n") {
        let d = properties(part);
        let of = |key: &str| d.get(key).copied().unwrap_or("");
        let first = |a: &str, b: &str| if of(a).is_empty() { of(b).to_string() } else { of(a).to_string() };
        let path = of("DEVPATH");
        let end = path.rsplit('/').next().unwrap_or("");
        let shown = path.contains("/virtual/");
        let name = first("ID_MODEL_FROM_DATABASE", "ID_MODEL");
        let maker = if of("ID_VENDOR_FROM_DATABASE").is_empty() { of("ID_VENDOR").replace('_', " ") } else { of("ID_VENDOR_FROM_DATABASE").into() };
        match of("SUBSYSTEM") {
            "pci" => {
                let class = format!("{:0>6}", of("PCI_CLASS")).to_lowercase();
                let name = if name.is_empty() { format!("PCI {}", of("PCI_ID")) } else { name };
                groups.add(pci(&class), &name, of("DRIVER"), &maker, of("PCI_SLOT_NAME"), "PCI");
            }
            "usb" if of("DEVTYPE") == "usb_device" => {
                let parts = of("ID_USB_INTERFACES");
                let kinds = [(":0701", "printer"), (":e00101:", "bluetooth"), (":0e01", "camera")];
                let kind = kinds.iter().find(|(code, _)| parts.contains(code)).map_or("usb", |(_, kind)| kind);
                let own = of("ID_MODEL");
                let number = own.len() == 4 && own.bytes().all(|b| matches!(b, b'0'..=b'9' | b'a'..=b'f'));
                groups.add(kind, if number { &name } else { own }, &usb_driver(path), &maker, end, "USB");
            }
            "block" if of("DEVTYPE") == "disk" && !shown => {
                groups.add("disk", &first("ID_MODEL", "DEVNAME"), &driver_of(path), "", of("DEVNAME"), of("ID_BUS"));
            }
            // uhid: Bluetooth
            "input" if d.contains_key("NAME") && (!shown || path.contains("/uhid/")) => {
                let any = |keys: &[&str]| keys.iter().any(|k| !of(k).is_empty());
                let kind = if any(&["ID_INPUT_MOUSE", "ID_INPUT_TOUCHPAD"]) {
                    "mouse"
                } else if any(&["ID_INPUT_KEYBOARD"]) {
                    "keyboard"
                } else if any(&["ID_INPUT_TABLET", "ID_INPUT_JOYSTICK", "ID_INPUT_TOUCHSCREEN"]) {
                    "hid"
                } else {
                    continue;
                };
                groups.add(kind, of("NAME"), &driver_of(path), "", end, of("ID_BUS"));
            }
            "net" if !shown && of("ID_PCI_CLASS_FROM_DATABASE").is_empty() => {
                let name = if name.is_empty() { of("INTERFACE").into() } else { name };
                groups.add("network", &name, &driver_of(path), &maker, of("INTERFACE"), of("ID_BUS"));
            }
            "power_supply" if of("POWER_SUPPLY_TYPE") == "Battery" => {
                let name = first("POWER_SUPPLY_MODEL_NAME", "POWER_SUPPLY_NAME");
                groups.add("battery", &name, &driver_of(path), of("POWER_SUPPLY_MANUFACTURER"), "", "");
            }
            _ => {}
        }
    }
    for card in util::sorted("/sys/class/drm") {
        let name = card.file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_default();
        let Some((_, place)) = name.strip_prefix("card").and_then(|n| n.split_once('-')) else { continue };
        let edid = fs::read(card.join("edid")).unwrap_or_default();
        if !edid.is_empty() {
            let name = monitor_name(&edid);
            groups.add("monitor", if name.is_empty() { place } else { &name }, "", "", place, "");
        }
    }
    let cpus = util::read("/proc/cpuinfo");
    let mut names: Vec<(&str, u32)> = Vec::new();
    for name in cpus.lines().filter_map(|l| l.split_once(':')).filter(|(k, _)| matches!(k.trim_end(), "model name" | "Model")).map(|(_, v)| v.trim_start()) {
        match names.iter_mut().find(|(n, _)| *n == name) {
            Some((_, count)) => *count += 1,
            None => names.push((name, 1)),
        }
    }
    let scaling = util::read("/sys/devices/system/cpu/cpufreq/policy0/scaling_driver");
    for (name, count) in names {
        let name = if count > 1 { format!("{name} ({count}×)") } else { name.into() };
        groups.add("processor", &name, scaling.trim(), "", "", "");
    }
    let id = |name: &str| util::read(format!("/sys/class/dmi/id/{name}")).trim().to_string();
    let computer = [id("sys_vendor"), id("product_name")].into_iter().filter(|s| !s.is_empty()).collect::<Vec<_>>().join(" ");
    let computer = if computer.is_empty() { util::read("/proc/sys/kernel/hostname").trim().into() } else { computer };
    let list: Vec<Value> = ORDER
        .iter()
        .filter_map(|&kind| {
            let mut devices = groups.0.remove(kind).filter(|g| !g.is_empty())?;
            devices.sort_by_cached_key(|d| d["name"].as_str().unwrap_or("").to_lowercase());
            Some(json!({"kind": kind, "devices": devices}))
        })
        .collect();
    Ok(json!({"ok": true, "computer": computer, "groups": list}))
}

pub fn main(args: &[String]) -> ExitCode {
    let args: Vec<&str> = args.iter().map(String::as_str).collect();
    let said = match args[..] {
        ["drives"] => objects().map(|every| json!({"ok": true, "drives": drives(&every)})),
        ["mount", device] => mount(device),
        ["photos", device] => photos(device),
        ["unlock", device] => {
            let mut password = Vec::new();
            std::io::stdin().read_to_end(&mut password).map_err(|e| e.to_string()).and_then(|_| unlock(device, &password))
        }
        ["eject", drive] => eject(drive),
        ["free", drive] => free(drive),
        ["phones"] => phones(),
        ["usb"] => usb(),
        ["undriven", ref places @ ..] => undriven(places),
        ["tree"] => tree(),
        _ => Err("usage: muda-core devices drives | mount DEVICE | photos DEVICE | unlock DEVICE | eject ID | free ID | phones | usb | undriven PATH... | tree".into()),
    };
    util::answer(said);
    ExitCode::SUCCESS
}
