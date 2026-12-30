// SPDX-License-Identifier: GPL-3.0-or-later
//! Says it before the memory or a disk is full, and what was closed when it was.
//!
//!   muda-core watch    one line each time, until it is ended:
//!     { what: "memory", name, mb }   almost full; the program that uses most of it
//!     { what: "closed", name }       ended by the memory guard (os/system/usr/local/lib/muda/memory-guard)
//!     { what: "disk", mb }           little room where the files of the user are
//!
//! It sleeps in the kernel: programs that wait for memory wake it (PSI), and a clock every ten minutes for the disk.

use crate::util;
use serde_json::json;
use std::collections::HashMap;
use std::ffi::CString;
use std::io::Write;
use std::os::fd::AsRawFd;
use std::os::unix::ffi::OsStrExt;
use std::os::unix::fs::MetadataExt;
use std::path::Path;
use std::process::ExitCode;
use std::time::{Duration, Instant};

const CLOSED: &str = "/run/muda-memory";
const ROUND: Duration = Duration::from_secs(600);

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
    let me = unsafe { libc::getuid() };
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
    let path = CString::new(folder.as_os_str().as_bytes()).ok()?;
    let mut s: libc::statvfs = unsafe { std::mem::zeroed() };
    (unsafe { libc::statvfs(path.as_ptr(), &mut s) } == 0).then(|| {
        let mb = |blocks: u64| blocks * s.f_frsize / (1 << 20);
        (mb(s.f_bavail), 2048.min(mb(s.f_blocks) / 20))
    })
}

pub fn main() -> ExitCode {
    // Without PSI in the kernel only the disk is watched. 0.3 s of waiting within 2 s; without rights it has to be 2 s
    let pressure = std::fs::OpenOptions::new().read(true).write(true).open("/proc/pressure/memory").ok();
    let pressure = pressure.filter(|mut f| f.write_all(b"some 300000 2000000\0").is_ok());
    let notes = unsafe { libc::inotify_init1(libc::IN_CLOEXEC | libc::IN_NONBLOCK) };
    let folder = CString::new(CLOSED).unwrap();
    unsafe { libc::inotify_add_watch(notes, folder.as_ptr(), libc::IN_CLOSE_WRITE) };
    let list = format!("{CLOSED}/closed");
    let mut read = util::read(&list).lines().count();
    let mut fds = [
        libc::pollfd { fd: pressure.as_ref().map_or(-1, |f| f.as_raw_fd()), events: libc::POLLPRI, revents: 0 },
        libc::pollfd { fd: notes, events: libc::POLLIN, revents: 0 },
        // The shell has gone
        libc::pollfd { fd: 1, events: 0, revents: 0 },
    ];
    let mut warned: Option<Instant> = None;
    let (mut full, mut looked) = (false, None::<Instant>);
    loop {
        if looked.is_none_or(|t| t.elapsed() >= ROUND) {
            looked = Some(Instant::now());
            if let Some((free, little)) = room(&util::home()) {
                if free < little && !full && !say(json!({ "what": "disk", "mb": free })) {
                    return ExitCode::SUCCESS;
                }
                full = free < little || (full && free < little * 2);
            }
        }
        unsafe { libc::poll(fds.as_mut_ptr(), 3, ROUND.as_millis() as i32) };
        if fds[2].revents & (libc::POLLERR | libc::POLLHUP) != 0 {
            return ExitCode::SUCCESS;
        }
        if fds[1].revents != 0 {
            let mut buffer = [0u8; 4096];
            while unsafe { libc::read(notes, buffer.as_mut_ptr().cast(), buffer.len()) } > 0 {}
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
