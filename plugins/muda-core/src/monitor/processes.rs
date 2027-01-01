// SPDX-License-Identifier: GPL-3.0-or-later
//! Every process with what it uses, and the tasks that the window shows.

use super::hypr::Window;
use crate::util;
use serde::Serialize;
use std::collections::{BTreeMap, HashMap, HashSet};
use std::ffi::CStr;
use std::fmt::Write as _;
use std::fs::{self, File};
use std::io::Read;
use std::os::unix::fs::MetadataExt;
use std::rc::Rc;
use std::time::Instant;

// Without these the session, its sound or its shell is gone: the window asks first
const HIDDEN: i32 = 0;
const CRITICAL: [&str; 21] = [
    "hyprland", "start-hyprland", "quickshell", "qs", "xwayland", "systemd", "(sd-pam)", "dbus-broker", "dbus-broker-launch", "dbus-broker-lau",
    "dbus-daemon", "pipewire", "pipewire-pulse", "wireplumber", "sddm-helper", "greetd", "login", "uwsm", "xdg-desktop-portal", "xdg-desktop-por",
    "polkitd",
];
const INTERPRETERS: [&str; 8] = ["python", "perl", "ruby", "node", "bash", "sh", "zsh", "electron"];

pub struct Stat {
    pub comm: String,
    pub state: u8,
    pub parent: i32,
    pub ticks: u64,
    ticks_of_ended_children: u64,
    pub start: u64,
}

/// Reads small files of /proc again and again without asking for new memory
#[derive(Default)]
pub struct Reader {
    path: String,
    data: Vec<u8>,
}

impl Reader {
    pub fn read(&mut self, pid: i32, name: &str) -> &[u8] {
        self.path.clear();
        let _ = write!(self.path, "/proc/{pid}/{name}");
        self.data.clear();
        if let Ok(mut file) = File::open(&self.path) {
            let mut part = [0u8; 8192];
            while let Ok(many @ 1..) = file.read(&mut part) {
                self.data.extend_from_slice(&part[..many]);
            }
        }
        &self.data
    }

    fn stat(&mut self, pid: i32) -> Option<Stat> {
        let text = String::from_utf8_lossy(self.read(pid, "stat"));
        let end = text.rfind(')')?;
        let mut rest = text.get(end + 2..)?.split_ascii_whitespace();
        let state = rest.next()?.as_bytes()[0];
        let parent = rest.next()?.parse().ok()?;
        let ticks = rest.nth(9)?.parse::<u64>().ok()? + rest.next()?.parse::<u64>().ok()?;
        let ended = rest.next()?.parse::<u64>().ok()? + rest.next()?.parse::<u64>().ok()?;
        let start = rest.nth(4)?.parse().ok()?;
        Some(Stat { comm: text[text.find('(')? + 1..end].to_owned(), state, parent, ticks, ticks_of_ended_children: ended, start })
    }
}

pub fn stat(pid: i32) -> Option<Stat> {
    Reader::default().stat(pid)
}

fn numbers(data: &[u8]) -> impl Iterator<Item = u64> + '_ {
    data.split(|b| !b.is_ascii_digit()).filter(|d| !d.is_empty()).filter_map(|d| std::str::from_utf8(d).ok()?.parse().ok())
}

pub fn pids() -> Vec<i32> {
    fs::read_dir("/proc").into_iter().flatten().flatten().filter_map(|e| e.file_name().to_str()?.parse().ok()).collect()
}

fn user_name(uid: u32) -> String {
    let entry = unsafe { libc::getpwuid(uid) };
    if entry.is_null() {
        return uid.to_string();
    }
    unsafe { CStr::from_ptr((*entry).pw_name) }.to_string_lossy().into_owned()
}

/// What never changes while the start time is the same
struct Facts {
    start: u64,
    comm: String,
    name: Rc<str>,
    exe: Rc<str>,
    user: Rc<str>,
    command: Rc<str>,
    mine: bool,
    critical: bool,
    gpu: Option<Vec<String>>,
    nvidia: Rc<str>,
    no_drm: HashSet<String>,
}

pub struct Row {
    pid: i32,
    parent: i32,
    start: u64,
    name: Rc<str>,
    exe: Rc<str>,
    command: Rc<str>,
    user: Rc<str>,
    mine: bool,
    critical: bool,
    stopped: bool,
    cpu: f64,
    ended: f64,
    mem: i64,
    disk: f64,
    net: f64,
    gpu: f64,
    card: Rc<str>,
}

#[derive(Default)]
struct Before {
    parent: i32,
    start: u64,
    ticks: u64,
    ended: u64,
    disk: u64,
    gpu: u64,
}

#[derive(Default)]
pub struct Processes {
    known: HashMap<i32, Facts>,
    before: HashMap<i32, Before>,
    sockets: HashMap<u32, u64>, // number of the socket -> bytes so far
    owners: HashMap<u32, i32>,  // number of the socket -> pid
    users: HashMap<u32, Rc<str>>,
    link: Option<Netlink>,
    at: Option<Instant>,
    at_since_boot: f64,
    scan: i32,
    reader: Reader,
}

pub fn round(value: f64, digits: i32) -> f64 {
    let by = 10f64.powi(digits);
    (value * by).round() / by
}

pub fn seconds_of(clock: libc::clockid_t) -> f64 {
    let mut at = libc::timespec { tv_sec: 0, tv_nsec: 0 };
    unsafe { libc::clock_gettime(clock, &mut at) };
    at.tv_sec as f64 + at.tv_nsec as f64 / 1e9
}

fn counted_already_by_living_ancestor(before: &HashMap<i32, Before>, now: &HashMap<i32, Before>) -> HashMap<i32, u64> {
    let lives = |pid: i32| now.get(&pid).is_some_and(|n| before.get(&pid).is_none_or(|b| b.start == n.start));
    let mut counted = HashMap::new();
    for (_, gone) in before.iter().filter(|(pid, _)| !lives(**pid)) {
        let mut heir = gone.parent;
        for _ in 0..before.len() {
            match before.get(&heir) {
                Some(above) if !lives(heir) => heir = above.parent,
                _ => break,
            }
        }
        *counted.entry(heir).or_default() += gone.ticks + gone.ended;
    }
    counted
}

pub struct Wanted {
    pub gpu: bool,
    pub net: bool,
}

impl Processes {
    fn look_up(&mut self, pid: i32, stat: &Stat) {
        // A process keeps its pid but changes its name when it starts another program
        if self.known.get(&pid).is_some_and(|old| old.start == stat.start && old.comm == stat.comm) {
            return;
        }
        let line = String::from_utf8_lossy(self.reader.read(pid, "cmdline")).into_owned();
        let args: Vec<&str> = line.split('\0').filter(|a| !a.is_empty()).collect();
        let first = args.first().copied().unwrap_or("");
        let exe = fs::read_link(format!("/proc/{pid}/exe")).map_or_else(
            |_| first.to_owned(),
            |p| {
                let p = p.to_string_lossy();
                p.strip_suffix(" (deleted)").unwrap_or(&p).to_owned()
            },
        );
        let base = |path: &str| path.rsplit('/').next().unwrap_or(path).to_owned();
        let mut name = base(&exe);
        if name.is_empty() {
            name.clone_from(&stat.comm);
        }
        let version = |s: &str| s.bytes().all(|b| b.is_ascii_digit() || b == b'.');
        // Some programs are stored under their version number
        if version(&name) {
            name = if first.is_empty() { stat.comm.clone() } else { base(first) };
        }
        // An interpreter is not what the user started: show the script
        if INTERPRETERS.iter().any(|i| name.strip_prefix(i).is_some_and(version)) {
            let script = args.get(1).copied().unwrap_or("");
            if script.contains('/') && !script.ends_with('/') && !script.contains(char::is_whitespace) {
                name = base(script);
            }
        }
        let name: String = name.chars().take(60).collect();
        let uid = fs::metadata(format!("/proc/{pid}")).map_or(u32::MAX, |m| m.uid());
        let user = self.users.entry(uid).or_insert_with(|| user_name(uid).into()).clone();
        let critical = CRITICAL.contains(&name.to_lowercase().as_str()) || CRITICAL.contains(&stat.comm.to_lowercase().as_str());
        let facts = Facts {
            start: stat.start,
            comm: stat.comm.clone(),
            name: name.into(),
            exe: exe.into(),
            user,
            command: args.join(" ").chars().take(300).collect::<String>().into(),
            mine: uid == crate::bins::me(),
            critical,
            gpu: None,
            nvidia: "".into(),
            no_drm: HashSet::new(),
        };
        self.known.insert(pid, facts);
    }

    fn time_on_cards(&mut self, pid: i32) -> (u64, Rc<str>) {
        let Some(facts) = self.known.get_mut(&pid).filter(|f| f.mine) else { return (0, "".into()) };
        if facts.gpu.is_none() || self.scan % 16 == pid % 16 {
            let mut found = vec![];
            let mut nvidia: Rc<str> = "".into();
            for item in fs::read_dir(format!("/proc/{pid}/fd")).into_iter().flatten().flatten() {
                let name = item.file_name().to_string_lossy().into_owned();
                let Ok(link) = fs::read_link(item.path()) else { continue };
                if link.starts_with("/dev/dri") && !facts.no_drm.contains(&name) {
                    found.push(name);
                } else if let Some(slot) = link.to_str().and_then(|l| l.strip_prefix("/dev/nvidia")?.parse().ok()).and_then(super::machine::nvidia_slot) {
                    nvidia = slot.into();
                }
            }
            facts.gpu = Some(found);
            facts.nvidia = nvidia;
        }
        let (mut total, mut clients) = (0, vec![]);
        let mut by_card: HashMap<Rc<str>, u64> = HashMap::new();
        for fd in facts.gpu.take().unwrap_or_default() {
            let text = String::from_utf8_lossy(self.reader.read(pid, &format!("fdinfo/{fd}")));
            if !text.contains("drm-engine-") {
                facts.no_drm.insert(fd);
                continue;
            }
            facts.gpu.get_or_insert_default().push(fd);
            let client = text.lines().find_map(|l| l.strip_prefix("drm-client-id:")).map(|c| c.trim().to_owned());
            let Some(client) = client.filter(|c| !clients.contains(c)) else { continue };
            clients.push(client);
            let before = total;
            for line in text.lines().filter_map(|l| l.strip_prefix("drm-engine-")).filter(|l| !l.starts_with("capacity")) {
                total += line.split_once(':').and_then(|(_, n)| n.trim().strip_suffix(" ns")?.trim().parse::<u64>().ok()).unwrap_or(0);
            }
            if let Some(slot) = text.lines().find_map(|l| l.strip_prefix("drm-pdev:")) {
                *by_card.entry(slot.trim().into()).or_default() += total - before;
            }
        }
        facts.gpu.get_or_insert_default();
        let busiest = by_card.into_iter().filter(|(_, time)| *time > 0).max_by_key(|(_, time)| *time).map(|(slot, _)| slot);
        (total, if facts.nvidia.is_empty() { busiest.unwrap_or_default() } else { facts.nvidia.clone() })
    }

    fn find_owners(&mut self, mut wanted: HashSet<u32>) {
        for pid in pids() {
            for item in fs::read_dir(format!("/proc/{pid}/fd")).into_iter().flatten().flatten() {
                let Ok(link) = fs::read_link(item.path()) else { continue };
                let number = link.to_str().and_then(|l| l.strip_prefix("socket:[")?.strip_suffix(']')?.parse().ok());
                if let Some(number) = number {
                    self.owners.insert(number, pid);
                    if wanted.remove(&number) && wanted.is_empty() {
                        return;
                    }
                }
            }
        }
        self.owners.extend(wanted.into_iter().map(|number| (number, HIDDEN)));
    }

    /// Bytes per second of each process over TCP, from the kernel itself
    fn network(&mut self, seconds: f64) -> HashMap<i32, f64> {
        let mut rates = HashMap::new();
        if self.link.is_none() {
            self.link = Netlink::open();
        }
        let Some(now) = self.link.as_ref().and_then(Netlink::tcp) else {
            self.link = None;
            return rates;
        };
        let grown: Vec<(u32, u64)> = now.iter().filter_map(|(i, n)| Some((*i, n.checked_sub(*self.sockets.get(i)?).filter(|d| *d > 0)?))).collect();
        let lost = |i: &u32| !self.owners.get(i).is_some_and(|pid| *pid == HIDDEN || fs::exists(format!("/proc/{pid}")).unwrap_or(false));
        let unknown: HashSet<u32> = grown.iter().map(|(i, _)| *i).filter(lost).collect();
        if !unknown.is_empty() {
            self.find_owners(unknown);
        }
        self.owners.retain(|i, _| now.contains_key(i));
        self.sockets = now;
        for (i, bytes) in grown {
            if let Some(pid) = self.owners.get(&i).filter(|pid| **pid != HIDDEN) {
                *rates.entry(*pid).or_insert(0.0) += bytes as f64 / seconds;
            }
        }
        rates
    }

    pub fn sample(&mut self, want: Wanted) -> Vec<Row> {
        let now = Instant::now();
        let seconds = self.at.map_or(0.0, |at| (now - at).as_secs_f64().max(0.05));
        self.at = Some(now);
        self.scan += 1;
        let last_look = std::mem::replace(&mut self.at_since_boot, seconds_of(libc::CLOCK_BOOTTIME));
        let net = if want.net { self.network(if seconds > 0.0 { seconds } else { 1.0 }) } else { HashMap::new() };
        let (page, tick) = unsafe { (libc::sysconf(libc::_SC_PAGESIZE), libc::sysconf(libc::_SC_CLK_TCK) as f64) };
        let cpus = super::machine::cpus() as f64;
        let mut rows = Vec::with_capacity(self.before.len() + 16);
        let mut before = HashMap::with_capacity(self.before.len() + 16);
        for pid in pids() {
            let Some(stat) = self.reader.stat(pid) else { continue };
            // Parts of the kernel
            if stat.parent == 2 || pid == 2 {
                continue;
            }
            self.look_up(pid, &stat);
            let mut memory = numbers(self.reader.read(pid, "statm"));
            let mem = memory.nth(1).zip(memory.next()).map_or(0, |(all, shared)| (all as i64 - shared as i64) * page);
            drop(memory);
            let mut disk = 0;
            if self.known[&pid].mine {
                for line in self.reader.read(pid, "io").split(|&b| b == b'\n') {
                    if line.starts_with(b"read_bytes: ") || line.starts_with(b"write_bytes: ") {
                        disk += numbers(line).next().unwrap_or(0);
                    }
                }
            }
            let (gpu, card) = if want.gpu { self.time_on_cards(pid) } else { (0, "".into()) };
            let facts = &self.known[&pid];
            let (mut cpu_rate, mut disk_rate, mut gpu_rate) = (0.0, 0.0, 0.0);
            let unborn = Before { start: stat.start, ..Before::default() };
            let known = self.before.get(&pid).filter(|o| o.start == stat.start);
            let old = known.or((stat.start as f64 / tick >= last_look).then_some(&unborn)).filter(|_| seconds > 0.0);
            let mut ended = 0;
            if let Some(old) = old {
                ended = stat.ticks_of_ended_children.saturating_sub(old.ended);
                cpu_rate = stat.ticks.saturating_sub(old.ticks) as f64 / tick / seconds / cpus * 100.0;
                disk_rate = disk.saturating_sub(old.disk) as f64 / seconds;
                gpu_rate = (gpu.saturating_sub(old.gpu) as f64 / 1e9 / seconds * 100.0).min(100.0);
            }
            before.insert(pid, Before { parent: stat.parent, start: stat.start, ticks: stat.ticks, ended: stat.ticks_of_ended_children, disk, gpu });
            rows.push(Row {
                pid,
                parent: stat.parent,
                start: stat.start,
                name: facts.name.clone(),
                exe: facts.exe.clone(),
                command: facts.command.clone(),
                user: facts.user.clone(),
                mine: facts.mine,
                critical: facts.critical,
                stopped: matches!(stat.state, b'T' | b't'),
                cpu: round(cpu_rate, 2),
                ended: ended as f64,
                mem,
                disk: disk_rate.round(),
                net: net.get(&pid).map_or(0.0, |n| n.round()),
                gpu: round(gpu_rate, 1),
                card,
            });
        }
        let counted = counted_already_by_living_ancestor(&self.before, &before);
        for row in &mut rows {
            let ticks = (row.ended - counted.get(&row.pid).map_or(0.0, |c| *c as f64)).max(0.0);
            row.ended = if seconds > 0.0 { ticks / tick / seconds / cpus * 100.0 } else { 0.0 };
        }
        self.known.retain(|pid, _| before.contains_key(pid));
        self.before = before;
        rows
    }
}

/// The kernel's list of TCP connections (NETLINK_SOCK_DIAG)
struct Netlink(i32);

impl Drop for Netlink {
    fn drop(&mut self) {
        unsafe { libc::close(self.0) };
    }
}

impl Netlink {
    fn open() -> Option<Netlink> {
        let fd = unsafe { libc::socket(libc::AF_NETLINK, libc::SOCK_RAW | libc::SOCK_CLOEXEC, libc::NETLINK_INET_DIAG) };
        if fd < 0 {
            return None;
        }
        let limit = libc::timeval { tv_sec: 0, tv_usec: 500_000 };
        let size = size_of_val(&limit) as u32;
        for option in [libc::SO_RCVTIMEO, libc::SO_SNDTIMEO] {
            unsafe { libc::setsockopt(fd, libc::SOL_SOCKET, option, (&raw const limit).cast(), size) };
        }
        Some(Netlink(fd))
    }

    /// Number of each socket and how many bytes went through it. None when the kernel does not answer
    fn tcp(&self) -> Option<HashMap<u32, u64>> {
        let mut now = HashMap::new();
        let mut data = vec![0u8; 65536];
        for (turn, family) in [(1u32, libc::AF_INET as u8), (2, libc::AF_INET6 as u8)] {
            let mut ask = Vec::with_capacity(72);
            ask.extend(72u32.to_ne_bytes()); // nlmsghdr: length, SOCK_DIAG_BY_FAMILY, REQUEST | DUMP, turn, 0
            ask.extend(20u16.to_ne_bytes());
            ask.extend(0x301u16.to_ne_bytes());
            ask.extend(turn.to_ne_bytes());
            ask.extend(0u32.to_ne_bytes());
            ask.extend([family, libc::IPPROTO_TCP as u8, 2, 0]); // inet_diag_req_v2, with INET_DIAG_INFO
            ask.extend((0xFFFu32 & !(1 << 10 | 1 << 6)).to_ne_bytes()); // not those that listen or have ended
            ask.resize(72, 0);
            if unsafe { libc::send(self.0, ask.as_ptr().cast(), ask.len(), 0) } < 0 {
                return None;
            }
            'answers: loop {
                let many = unsafe { libc::recv(self.0, data.as_mut_ptr().cast(), data.len(), 0) };
                if many <= 0 {
                    return None;
                }
                let mut rest = &data[..many as usize];
                while rest.len() >= 16 {
                    let long = u32_at(rest, 0) as usize;
                    let kind = u16_at(rest, 4);
                    if long < 16 || long > rest.len() || kind == 2 || kind == 3 {
                        break 'answers; // an error, or the end
                    }
                    if kind == 20 && long >= 88 {
                        let number = u32_at(rest, 84);
                        if number != 0 {
                            now.insert(number, bytes_of(&rest[88..long]));
                        }
                    }
                    rest = &rest[((long + 3) & !3).min(rest.len())..];
                }
            }
        }
        Some(now)
    }
}

fn u16_at(data: &[u8], at: usize) -> u16 {
    u16::from_ne_bytes([data[at], data[at + 1]])
}

fn u32_at(data: &[u8], at: usize) -> u32 {
    u32::from_ne_bytes(data[at..at + 4].try_into().expect("four bytes"))
}

fn u64_at(data: &[u8], at: usize) -> u64 {
    u64::from_ne_bytes(data[at..at + 8].try_into().expect("eight bytes"))
}

/// Received and sent, from the struct tcp_info among the attributes
fn bytes_of(mut rest: &[u8]) -> u64 {
    while rest.len() >= 4 {
        let long = usize::from(u16_at(rest, 0));
        if long < 4 || long > rest.len() {
            break;
        }
        if u16_at(rest, 2) & 0x7FFF == 2 {
            let info = &rest[4..long];
            return match info.len() {
                208.. => u64_at(info, 128) + u64_at(info, 200),
                136.. => u64_at(info, 120) + u64_at(info, 128),
                _ => 0,
            };
        }
        rest = &rest[((long + 3) & !3).min(rest.len())..];
    }
    0
}

#[derive(Serialize)]
struct Part<'a> {
    pid: i32,
    start: u64,
    name: &'a str,
    cpu: f64,
    mem: i64,
    disk: f64,
    net: f64,
    gpu: f64,
    card: &'a str,
    command: &'a str,
}

#[derive(Serialize)]
pub struct Task<'a> {
    pid: i32,
    start: u64,
    name: &'a str,
    exe: &'a str,
    user: &'a str,
    mine: bool,
    critical: bool,
    kind: &'static str,
    class: &'a str,
    titles: Vec<&'a str>,
    cpu: f64,
    #[serde(skip)]
    ended: f64,
    mem: i64,
    disk: f64,
    net: f64,
    gpu: f64,
    card: &'a str,
    stopped: bool,
    parts: Vec<Part<'a>>,
}

/// Tasks as the window shows them: an app with all it started; the rest by program
pub fn grouped<'a>(rows: &'a [Row], windows: &'a [Window]) -> Vec<Task<'a>> {
    let places: HashMap<i32, usize> = rows.iter().enumerate().map(|(i, r)| (r.pid, i)).collect();
    let mut titles: HashMap<usize, Vec<&Window>> = HashMap::new();
    for window in windows {
        // The shell starts programs too; they are not parts of it
        let place = places.get(&window.pid).filter(|&&i| !(rows[i].critical && matches!(rows[i].name.to_lowercase().as_str(), "hyprland" | "start-hyprland")));
        if let Some(&i) = place {
            titles.entry(i).or_default().push(window);
        }
    }
    fn head(i: usize, rows: &[Row], places: &HashMap<i32, usize>, apps: &HashMap<usize, Vec<&Window>>, owner: &mut [Option<usize>]) -> usize {
        if let Some(found) = owner[i] {
            return found;
        }
        let row = &rows[i];
        owner[i] = Some(i); // also what a circle ends at
        let parent = places.get(&row.parent).copied().filter(|_| row.parent != 1);
        if let Some(parent) = parent.filter(|_| !apps.contains_key(&i)) {
            let above = head(parent, rows, places, apps, owner);
            let same = !rows[parent].exe.is_empty() && rows[parent].exe == row.exe && rows[parent].name == row.name;
            // What an app started belongs to it. Elsewhere only the same program does, else
            // everything would belong to the session's first process
            if apps.contains_key(&above) && !row.critical || same {
                owner[i] = Some(above);
            }
        }
        owner[i].unwrap_or(i)
    }
    let mut owner = vec![None; rows.len()];
    let mut order = vec![];
    let mut groups: HashMap<usize, Vec<usize>> = HashMap::new();
    for i in 0..rows.len() {
        let first = head(i, rows, &places, &titles, &mut owner);
        groups.entry(first).or_insert_with(|| {
            order.push(first);
            vec![]
        }).push(i);
    }
    let mut tasks = Vec::with_capacity(order.len());
    for i in order {
        let first = &rows[i];
        let mut members: Vec<&Row> = groups[&i].iter().map(|&m| &rows[m]).collect();
        members.sort_by_key(|r| (r.pid != first.pid, -r.mem));
        let sum = |of: fn(&Row) -> f64| round(members.iter().map(|r| of(r)).sum(), 2);
        let shown = titles.get(&i);
        tasks.push(Task {
            pid: first.pid,
            start: first.start,
            name: &first.name,
            exe: &first.exe,
            user: &first.user,
            mine: first.mine,
            critical: members.iter().any(|r| r.critical),
            kind: if shown.is_some() { "app" } else if first.mine { "background" } else { "system" },
            class: shown.map_or("", |w| &w[0].class),
            titles: shown.map_or(vec![], |w| w.iter().map(|w| w.title.as_str()).collect()),
            cpu: sum(|r| r.cpu),
            ended: members.iter().map(|r| r.ended).sum(),
            mem: members.iter().map(|r| r.mem).sum(),
            disk: sum(|r| r.disk),
            net: sum(|r| r.net),
            gpu: sum(|r| r.gpu),
            card: members.iter().filter(|r| !r.card.is_empty()).max_by(|a, b| a.gpu.total_cmp(&b.gpu)).map_or("", |r| &r.card),
            stopped: members.iter().all(|r| r.stopped),
            parts: members
                .iter()
                .map(|r| Part { pid: r.pid, start: r.start, name: &r.name, cpu: r.cpu, mem: r.mem, disk: r.disk, net: r.net, gpu: r.gpu, card: &r.card, command: &r.command })
                .collect(),
        });
    }
    tasks
}

#[derive(Serialize)]
pub struct Busy {
    name: String,
    cpu: f64,
}

/// The programs that work most, the first one most
pub fn busiest(tasks: &[Task], many: usize) -> Vec<Busy> {
    let mut sums: HashMap<&str, f64> = HashMap::new();
    for task in tasks {
        *sums.entry(task.name).or_default() += task.cpu;
    }
    let mut out: Vec<Busy> = sums.into_iter().map(|(name, cpu)| Busy { name: name.to_owned(), cpu: round(cpu, 2) }).collect();
    out.sort_by(|a, b| b.cpu.total_cmp(&a.cpu).then_with(|| a.name.cmp(&b.name)));
    out.truncate(many);
    out
}

/// How much each program worked, processor and graphics together as in the column "Power" of the task manager, here also
/// what it started and what has ended since. "@desktop" is the desktop itself, "@system" what runs for other users
pub fn work(tasks: &[Task], shell: i32) -> BTreeMap<String, f64> {
    let group = |pid: i32| util::read(format!("/proc/{pid}/cgroup"));
    let of_the_desktop = group(shell);
    let mut sums = BTreeMap::new();
    for task in tasks {
        let load = task.cpu + task.ended + task.gpu;
        if load < 0.001 {
            continue;
        }
        let name = if task.pid == shell {
            "@desktop"
        } else if !task.class.is_empty() {
            task.class
        } else if !task.mine {
            "@system"
        } else if task.critical || group(task.pid) == of_the_desktop {
            "@desktop"
        } else {
            task.name
        };
        *sums.entry(name.to_owned()).or_default() += load;
    }
    sums
}

/// How many programs run, those of the kernel too
pub fn count() -> usize {
    pids().len()
}

pub fn first_line(path: &str) -> String {
    util::read(path).lines().next().unwrap_or("").to_owned()
}
