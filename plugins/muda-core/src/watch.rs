// SPDX-License-Identifier: GPL-3.0-or-later
//! Says it before the memory or a disk is full, what was closed when it was, and that a camera was opened or closed.
//!
//!   muda-core watch    one line each time, until it is ended:
//!     { what: "memory", name, mb }   almost full; the program that uses most of it
//!     { what: "closed", name }       ended by the memory guard (os/system/usr/local/lib/muda/memory-guard)
//!     { what: "disk", mb }           little room where the files of the user are
//!     { what: "readonly", place }   the kernel found a fault in a file system and lets it only be read from now on
//!     { what: "work", awake, asleep, programs: { name: load } }   answer to the line "look" on stdin: who worked since the
//!                                    line before, for the battery; "begin" is not answered. Without these lines nothing is counted
//!     { what: "bins", drives: [{ place, count, full }] }   drives with deleted files of this user on them, each time that changes;
//!                                    full: less than a twentieth of it is free. A drive is read when it comes and when its bin changes
//!     { what: "camera" }             some program opened or closed one; who has it now is for others to look up
//!
//! It sleeps in the kernel: programs that wait for memory wake it (PSI), and a clock every ten minutes for the disks: how
//! full one is the kernel knows without reading it.

use crate::util::{self, Notes};
use crate::{bins, monitor};
use rustix::fs::inotify::{ReadFlags, WatchFlags};
use serde_json::json;
use std::collections::{BTreeMap, BTreeSet, HashMap};
use std::ffi::OsStr;
use std::io::Write;
use std::os::fd::AsRawFd;
use std::os::unix::ffi::OsStrExt;
use std::os::unix::fs::MetadataExt;
use std::path::Path;
use std::process::ExitCode;
use std::time::{Duration, Instant};

const CLOSED: &str = "/run/muda-memory";
const ROUND: Duration = Duration::from_secs(600);
const SETTLED: Duration = Duration::from_secs(1);

fn say(line: serde_json::Value) -> bool {
    let mut out = std::io::stdout();
    writeln!(out, "{line}").and_then(|()| out.flush()).is_ok()
}

/// Lines such as "MemTotal:  1234 kB", in kB
fn field(text: &str, name: &str) -> u64 {
    text.lines().find_map(|l| l.strip_prefix(name)?.strip_prefix(':')?.split_whitespace().next()?.parse().ok()).unwrap_or(0)
}

/// Under a tenth of the memory, and most of the way to where the guard starts (the same sums as there)
fn low() -> bool {
    let memory = util::read("/proc/meminfo");
    if field(&memory, "MemAvailable") * 10 > field(&memory, "MemTotal") {
        return false;
    }
    let (mut zram, mut disk) = (0, 0);
    for line in util::read("/proc/swaps").lines().skip(1) {
        let mut parts = line.split_whitespace();
        let (name, size) = (parts.next().unwrap_or(""), parts.nth(1).and_then(|s| s.parse::<u64>().ok()).unwrap_or(0));
        *(if name.starts_with("/dev/zram") { &mut zram } else { &mut disk }) += size;
    }
    let guard = zram / 10 + disk * 3 / 4;
    field(&memory, "SwapFree") <= guard + (zram + disk - guard) * 2 / 5
}

/// The program of this user with most memory, all its processes together; not the desktop itself
fn largest() -> (String, u64) {
    let me = bins::me();
    let mut all: HashMap<String, u64> = HashMap::new();
    for entry in std::fs::read_dir("/proc").into_iter().flatten().flatten() {
        let path = entry.path();
        if !entry.file_name().as_bytes()[0].is_ascii_digit() || entry.metadata().map_or(true, |m| m.uid() != me) {
            continue;
        }
        let status = util::read(path.join("status"));
        let mut name = util::read(path.join("comm")).trim().to_owned();
        if matches!(name.as_str(), "Isolated Web Co" | "Web Content" | "Isolated Servic" | "WebExtensions" | "Privileged Cont") {
            name = "firefox".into();
        }
        if !matches!(name.as_str(), "qs" | "Hyprland" | "Xwayland") {
            *all.entry(name).or_default() += field(&status, "RssAnon") + field(&status, "VmSwap");
        }
    }
    all.into_iter().max_by_key(|(_, kb)| *kb).unwrap_or_default()
}

/// Room for this user on the disk of a folder, in MB, and what counts as little: 2 GB, or a twentieth of a small one
fn room(folder: &Path) -> Option<(u64, u64)> {
    let disk = rustix::fs::statvfs(folder).ok()?;
    let mb = |blocks: u64| blocks * disk.f_frsize / (1 << 20);
    Some((mb(disk.f_bavail), 2048.min(mb(disk.f_blocks) / 20)))
}

/// The kernel took the right to write away, not the one who opened it: that one asked for "rw", or ext4 says so itself.
/// https://man7.org/linux/man-pages/man5/proc_pid_mountinfo.5.html, `emergency_ro` in fs/ext4/super.c
pub fn forced_read_only(mounts: &[bins::Mount]) -> BTreeMap<String, String> {
    const ONLY_AFTER_A_FAULT: [&str; 5] = ["btrfs", "vfat", "msdos", "exfat", "jfs"];
    let meant = |source: &str| mounts.iter().any(|m| m.source == source && bins::has(&m.asked, "ro"));
    let mut forced: BTreeMap<String, String> = BTreeMap::new();
    for m in mounts.iter().filter(|m| m.source.starts_with("/dev/")) {
        if bins::has(&m.state, "emergency_ro") || (ONLY_AFTER_A_FAULT.contains(&m.kind.as_str()) && bins::has(&m.state, "ro") && !meant(&m.source)) {
            let place = m.place.to_string_lossy().into_owned();
            let known = forced.entry(m.source.clone()).or_insert_with(|| place.clone());
            if place.len() < known.len() {
                *known = place;
            }
        }
    }
    forced
}

struct Drives {
    mounts: Option<std::fs::File>,
    known: BTreeMap<bins::Drive, (usize, bool)>,
    watched: HashMap<i32, (bins::Drive, bool)>,
    changed: BTreeSet<bins::Drive>,
    look_at: Option<Instant>,
    said: String,
}

impl Drives {
    fn new() -> Self {
        let mounts = std::fs::File::open("/proc/self/mountinfo").ok();
        let mut drives = Self { mounts, known: BTreeMap::new(), watched: HashMap::new(), changed: BTreeSet::new(), look_at: None, said: "[]".into() };
        drives.plugged();
        drives
    }

    fn soon(&mut self) {
        self.look_at.get_or_insert_with(|| Instant::now() + SETTLED);
    }

    fn plugged(&mut self) {
        let home = std::fs::metadata(util::home()).map_or(0, |m| m.dev());
        let now: BTreeSet<_> = bins::drives(&bins::mounts())
            .into_iter()
            .filter(|d| std::fs::metadata(&d.place).is_ok_and(|m| m.dev() != home) && (rustix::fs::access(&d.place, rustix::fs::Access::WRITE_OK).is_ok() || !bins::on_drive(&d.place).is_empty()))
            .collect();
        self.known.retain(|drive, _| now.contains(drive));
        self.watched.retain(|_, (drive, _)| now.contains(drive));
        self.changed.retain(|drive| now.contains(drive));
        self.changed.extend(now.into_iter().filter(|d| !self.known.contains_key(d)));
        self.soon();
    }

    fn watch(&mut self, notes: &Notes, drive: &bins::Drive) {
        let mut add = |path: &Path, top: bool| {
            let what = WatchFlags::CREATE | WatchFlags::DELETE | WatchFlags::MOVE | WatchFlags::ONLYDIR | WatchFlags::DONT_FOLLOW;
            if let Some(wd) = notes.watch(path, what) {
                self.watched.insert(wd, (drive.clone(), top));
            }
        };
        add(&drive.place, true);
        let own = format!(".Trash-{}", bins::me());
        add(&drive.place.join(&own), false);
        for bin in bins::on_drive(&drive.place) {
            add(&bin.path.join("files"), false);
        }
    }

    fn hear(&mut self, wd: i32, name: &[u8]) {
        if let Some((drive, _)) = self.watched.get(&wd).filter(|(_, top)| !top || name.starts_with(b".Trash")) {
            self.changed.insert(drive.clone());
            self.soon();
        }
    }

    fn patience(&self) -> Duration {
        self.look_at.map_or(ROUND, |at| at.saturating_duration_since(Instant::now()) + Duration::from_millis(1))
    }

    fn look(&mut self, notes: &Notes) {
        if self.look_at.is_none_or(|at| at > Instant::now()) {
            return;
        }
        self.look_at = None;
        for drive in std::mem::take(&mut self.changed) {
            self.watch(notes, &drive);
            let count = bins::on_drive(&drive.place).iter().map(bins::Bin::count).sum();
            self.known.insert(drive, (count, false));
        }
        self.tell();
    }

    fn tell(&mut self) {
        for (drive, (count, full)) in &mut self.known {
            *full = *count > 0 && rustix::fs::statvfs(&drive.place).is_ok_and(|d| d.f_bavail * 20 < d.f_blocks);
        }
        let drives: Vec<_> = self.known.iter().filter(|(_, (count, _))| *count > 0).map(|(d, (count, full))| json!({ "place": d.place.to_string_lossy(), "count": count, "full": full })).collect();
        let line = json!(drives).to_string();
        if line != self.said {
            say(json!({ "what": "bins", "drives": drives }));
            self.said = line;
        }
    }
}

/// PipeWire does not tell of a program that opens a camera itself
fn watch_if_camera(notes: &Notes, name: &[u8]) {
    if name.strip_prefix(b"video").is_some_and(|n| !n.is_empty() && n.iter().all(u8::is_ascii_digit)) {
        notes.watch(Path::new("/dev").join(OsStr::from_bytes(name)), WatchFlags::OPEN | WatchFlags::CLOSE);
    }
}

pub fn main() -> ExitCode {
    // Without PSI in the kernel only the disk is watched. 0.3 s of waiting within 2 s; without rights it has to be 2 s
    let pressure = std::fs::OpenOptions::new().read(true).write(true).open("/proc/pressure/memory").ok();
    let pressure = pressure.filter(|mut f| f.write_all(b"some 300000 2000000\0").is_ok());
    let notes = Notes::new();
    let guard = notes.watch(CLOSED, WatchFlags::CLOSE_WRITE);
    let devices = notes.watch("/dev", WatchFlags::CREATE | WatchFlags::ATTRIB);
    for entry in std::fs::read_dir("/dev").into_iter().flatten().flatten() {
        watch_if_camera(&notes, entry.file_name().as_bytes());
    }
    let list = format!("{CLOSED}/closed");
    let mut read = util::read(&list).lines().count();
    let mut drives = Drives::new();
    let mut fds = [
        libc::pollfd { fd: pressure.as_ref().map_or(-1, |f| f.as_raw_fd()), events: libc::POLLPRI, revents: 0 },
        libc::pollfd { fd: notes.fd(), events: libc::POLLIN, revents: 0 },
        // The shell has gone
        libc::pollfd { fd: 1, events: 0, revents: 0 },
        libc::pollfd { fd: 0, events: libc::POLLIN, revents: 0 },
        // The kernel says that something was mounted or taken away, https://man7.org/linux/man-pages/man5/proc_pid_mounts.5.html
        libc::pollfd { fd: drives.mounts.as_ref().map_or(-1, |f| f.as_raw_fd()), events: libc::POLLPRI, revents: 0 },
    ];
    let mut work = monitor::Work::default();
    let mut warned: Option<Instant> = None;
    let (mut full, mut looked) = (false, None::<Instant>);
    let mut forced = BTreeMap::new();
    loop {
        if looked.is_none_or(|t| t.elapsed() >= ROUND) {
            looked = Some(Instant::now());
            if let Some((free, little)) = room(&util::home()) {
                if free < little && !full && !say(json!({ "what": "disk", "mb": free })) {
                    return ExitCode::SUCCESS;
                }
                full = free < little || (full && free < little * 2);
            }
            let now = forced_read_only(&bins::mounts());
            for (_, place) in now.iter().filter(|(source, _)| !forced.contains_key(*source)) {
                say(json!({ "what": "readonly", "place": place }));
            }
            forced = now;
            drives.tell();
        }
        let patience = drives.patience().min(ROUND);
        unsafe { libc::poll(fds.as_mut_ptr(), fds.len() as libc::nfds_t, patience.as_millis() as i32) };
        if fds[2].revents & (libc::POLLERR | libc::POLLHUP) != 0 {
            return ExitCode::SUCCESS;
        }
        let (mut closed, mut turned) = (false, false);
        notes.each(|wd, what, name| {
            drives.hear(wd, name);
            if Some(wd) == devices {
                watch_if_camera(&notes, name);
            }
            closed |= Some(wd) == guard;
            turned |= Some(wd) != guard && what.intersects(ReadFlags::OPEN | ReadFlags::CLOSE_WRITE | ReadFlags::CLOSE_NOWRITE);
        });
        if fds[4].revents != 0 {
            drives.plugged();
        }
        drives.look(&notes);
        if turned {
            say(json!({ "what": "camera" }));
        }
        if fds[3].revents != 0 {
            let mut asked = [0u8; 256];
            let many = unsafe { libc::read(0, asked.as_mut_ptr().cast(), asked.len()) };
            if many <= 0 {
                fds[3].fd = -1;
            } else {
                let said = work.since_last_look();
                if let Some(said) = said.filter(|_| asked.starts_with(b"look")) {
                    say(said);
                }
            }
        }
        if closed {
            let text = util::read(&list);
            let count = text.lines().count();
            // The guard started again: a new list
            for name in text.lines().skip(if count < read { 0 } else { read }) {
                say(json!({ "what": "closed", "name": name }));
            }
            read = count;
        }
        if fds[0].revents & libc::POLLERR != 0 {
            fds[0].fd = -1;
        } else if fds[0].revents != 0 && warned.is_none_or(|t| t.elapsed() >= ROUND) && low() {
            warned = Some(Instant::now());
            let (name, kb) = largest();
            say(json!({ "what": "memory", "name": name, "mb": kb / 1024 }));
        }
    }
}
