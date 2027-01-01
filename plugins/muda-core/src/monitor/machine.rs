// SPDX-License-Identifier: GPL-3.0-or-later
//! Processor, memory, disks, network cards and graphics cards.

use super::heat::{Heat, Held};
use super::processes::{count, first_line, round};
use crate::util::{read, sorted};
use serde::Serialize;
use std::collections::{BTreeMap, BTreeSet, HashMap, HashSet};
use std::path::{Path, PathBuf};
use std::time::Instant;

const NO_DISKS: [&str; 7] = ["loop", "ram", "zram", "dm-", "md", "sr", "fd"];

/// All processors of the machine, as os.cpu_count() counts them
pub fn cpus() -> usize {
    usize::try_from(unsafe { libc::sysconf(libc::_SC_NPROCESSORS_ONLN) }).unwrap_or(1).max(1)
}

pub fn number(path: impl AsRef<Path>) -> i64 {
    read(path).trim().parse().unwrap_or(0)
}

fn name_of(path: &Path) -> String {
    path.file_name().unwrap_or_default().to_string_lossy().into_owned()
}

/// Hertz, the mean of all processors; 0 where the system does not tell
pub fn speed() -> i64 {
    let speeds: Vec<i64> = numbered("/sys/devices/system/cpu", "cpu").iter().map(|c| c.join("cpufreq/scaling_cur_freq")).filter(|f| f.exists()).map(number).collect();
    (speeds.iter().sum::<i64>() as f64 / speeds.len().max(1) as f64 * 1000.0).round() as i64
}

/// Those in a folder that are `start` and a number
pub fn numbered(folder: &str, start: &str) -> Vec<PathBuf> {
    let mut found = sorted(folder);
    found.retain(|p| name_of(p).strip_prefix(start).is_some_and(|rest| rest.starts_with(|c: char| c.is_ascii_digit())));
    found
}

#[derive(Serialize)]
pub struct Facts {
    model: String,
    sockets: usize,
    cores: usize,
    threads: usize,
    base: i64,
    caches: BTreeMap<String, i64>,
    #[serde(rename = "virtual")]
    virtual_: bool,
}

#[derive(Serialize, Clone)]
struct Disk {
    name: String,
    model: String,
    #[serde(rename = "type")]
    kind: &'static str,
    size: i64,
    mounts: Vec<String>,
    system: bool,
}

#[derive(Serialize)]
#[serde(untagged)]
enum DiskNow {
    Total {
        active: f64,
    },
    Full {
        #[serde(flatten)]
        disk: Disk,
        active: f64,
        read: f64,
        write: f64,
        response: f64,
    },
}

#[derive(Serialize)]
#[serde(untagged)]
enum NetNow {
    Total { receive: f64, send: f64, speed: i64 },
    Full { name: String, wifi: bool, speed: i64, receive: f64, send: f64, address: String, adapter: String, signal: i64 },
}

#[derive(Serialize)]
#[serde(untagged, rename_all = "camelCase", rename_all_fields = "camelCase")]
enum GpuNow {
    Total { busy: i64 },
    Full { name: String, busy: i64, driver: String, vram_used: i64, vram_total: i64, shared_used: i64, shared_total: i64, temp: i64 },
}

#[derive(Serialize)]
#[serde(untagged, rename_all_fields = "camelCase")]
enum Memory {
    Total { total: i64, used: i64 },
    Full { total: i64, used: i64, available: i64, free: i64, cached: i64, modified: i64, committed: i64, limit: i64, slab: i64, fixed: i64, swap_total: i64, swap_used: i64 },
}

#[derive(Serialize)]
struct More {
    cores: Vec<f64>,
    speed: i64,
    processes: usize,
    threads: i64,
    handles: i64,
    uptime: i64,
    held: Option<Held>,
}

#[derive(Serialize)]
pub struct Now {
    full: bool,
    cpu: f64,
    #[serde(flatten)]
    more: Option<More>,
    memory: Memory,
    disks: Vec<DiskNow>,
    nets: Vec<NetNow>,
    gpus: Vec<GpuNow>,
    cards: Vec<Card>,
}

#[derive(Clone, Serialize)]
struct Card {
    slot: String,
    name: String,
}

/// Address of the card behind /dev/nvidia0, 1 ...
pub fn nvidia_slot(minor: u32) -> Option<String> {
    let cards = sorted("/proc/driver/nvidia/gpus");
    let card = cards.iter().find(|c| read(c.join("information")).lines().any(|l| l.strip_prefix("Device Minor:").is_some_and(|n| n.trim() == minor.to_string())))?;
    Some(name_of(card))
}

fn asleep(device: &Path) -> bool {
    read(device.join("power/runtime_status")).trim() == "suspended"
}

pub struct Machine {
    heat: Heat,
    cpu_before: Vec<(u64, u64)>,
    total_before: Option<(u64, u64)>,
    io_before: HashMap<String, Vec<i64>>,
    net_before: HashMap<String, (i64, i64)>,
    speeds: HashMap<String, i64>,
    names: HashMap<PathBuf, String>,
    at: Option<Instant>,
    disks: Option<Vec<Disk>>,
    disk_names: Vec<String>,
    gpu_cards: Vec<PathBuf>,
    cards: Vec<Card>,
}

/// Share of the time between two looks in which a processor worked
fn used(now: (u64, u64), old: (u64, u64)) -> f64 {
    let span = now.0 as f64 - old.0 as f64;
    if span > 0.0 {
        round((100.0 * (1.0 - (now.1 as f64 - old.1 as f64) / span)).max(0.0), 1)
    } else {
        0.0
    }
}

/// All time and idle time from a line of /proc/stat
fn times(line: &str) -> (u64, u64) {
    let n: Vec<u64> = line.split_ascii_whitespace().skip(1).take(8).filter_map(|x| x.parse().ok()).collect();
    (n.iter().sum(), n.get(3).unwrap_or(&0) + n.get(4).unwrap_or(&0))
}

fn memory(full: bool) -> Memory {
    let text = read("/proc/meminfo");
    let all: HashMap<&str, i64> = text
        .lines()
        .filter_map(|l| l.split_once(':'))
        .filter_map(|(k, v)| Some((k, v.split_ascii_whitespace().next()?.parse::<i64>().ok()? * 1024)))
        .collect();
    let get = |name: &str| all.get(name).copied().unwrap_or(0);
    let (total, free) = (all.get("MemTotal").copied().unwrap_or(1), get("MemFree"));
    let available = all.get("MemAvailable").copied().unwrap_or(free);
    let used = total - available;
    if !full {
        return Memory::Total { total, used };
    }
    Memory::Full {
        total,
        used,
        available,
        free,
        cached: (available - free).max(0),
        modified: get("Dirty"),
        committed: get("Committed_AS"),
        limit: total + get("SwapTotal"),
        slab: get("SReclaimable"),
        fixed: get("SUnreclaim"),
        swap_total: get("SwapTotal"),
        swap_used: get("SwapTotal") - get("SwapFree"),
    }
}

/// IPv4 address of a network card
fn address(card: &str) -> String {
    let fd = unsafe { libc::socket(libc::AF_INET, libc::SOCK_DGRAM | libc::SOCK_CLOEXEC, 0) };
    if fd < 0 {
        return String::new();
    }
    let mut ask = [0u8; 256]; // struct ifreq: the name, then the address
    let name = &card.as_bytes()[..card.len().min(15)];
    ask[..name.len()].copy_from_slice(name);
    let failed = unsafe { libc::ioctl(fd, libc::SIOCGIFADDR as _, ask.as_mut_ptr()) } < 0;
    unsafe { libc::close(fd) };
    if failed {
        String::new()
    } else {
        std::net::Ipv4Addr::new(ask[20], ask[21], ask[22], ask[23]).to_string()
    }
}

/// Where a disk is mounted, also through LVM and encryption
fn mounts(name: &str, mounted: &HashMap<String, Vec<String>>, out: &mut BTreeSet<String>) {
    out.extend(mounted.get(name).into_iter().flatten().cloned());
    let folder = Path::new("/sys/class/block").join(name);
    let parts = sorted(&folder).iter().map(|p| name_of(p)).filter(|p| p.starts_with(name)).collect::<Vec<_>>();
    for part in parts.into_iter().chain(sorted(folder.join("holders")).iter().map(|p| name_of(p))) {
        mounts(&part, mounted, out);
    }
}

fn is_disk(path: &Path) -> bool {
    let name = name_of(path);
    !NO_DISKS.iter().any(|n| name.starts_with(n)) && number(path.join("size")) != 0
}

fn find_disks() -> Vec<Disk> {
    let mut mounted: HashMap<String, Vec<String>> = HashMap::new();
    for m in crate::bins::mounts().into_iter().filter(|m| m.source.starts_with("/dev/")) {
        let real = Path::new(&m.source).canonicalize().unwrap_or_else(|_| m.source.into());
        mounted.entry(name_of(&real)).or_default().push(m.place.to_string_lossy().into_owned());
    }
    let mut disks = vec![];
    for path in sorted("/sys/block").into_iter().filter(|p| is_disk(p)) {
        let name = name_of(&path);
        let mut places = BTreeSet::new();
        mounts(&name, &mounted, &mut places);
        let system = places.contains("/");
        let mut places: Vec<String> = places.into_iter().collect();
        places.sort_by_key(|p| (p != "/", p.chars().count()));
        places.truncate(3);
        let kind = if number(path.join("removable")) != 0 {
            "Removable"
        } else if name.starts_with("nvme") {
            "SSD (NVMe)"
        } else if number(path.join("queue/rotational")) != 0 {
            "HDD"
        } else {
            "SSD"
        };
        let model = read(path.join("device/model")).trim().to_owned();
        let size = number(path.join("size")) * 512;
        disks.push(Disk { model: if model.is_empty() { name.clone() } else { model }, name, kind, size, mounts: places, system });
    }
    disks
}

impl Machine {
    pub fn new() -> Machine {
        let mut cards = numbered("/sys/class/drm", "card");
        cards.retain(|c| !name_of(c).contains('-') && read(c.join("device/class")).starts_with("0x03"));
        let real: Vec<PathBuf> = cards.iter().filter_map(|c| c.join("device").canonicalize().ok()).collect();
        cards.retain(|c| c.join("device/gpu_busy_percent").exists());
        let mut machine = Machine {
            disk_names: sorted("/sys/block").iter().filter(|p| is_disk(p)).map(|p| name_of(p)).collect(),
            gpu_cards: cards.iter().map(|c| c.join("device")).collect(),
            heat: Heat::new(),
            cpu_before: vec![],
            total_before: None,
            io_before: HashMap::new(),
            net_before: HashMap::new(),
            speeds: HashMap::new(),
            names: HashMap::new(),
            at: None,
            disks: None,
            cards: vec![],
        };
        machine.cards = real.iter().map(|c| Card { slot: name_of(c), name: machine.device_name(c) }).collect();
        machine
    }

    pub fn has_gpu(&self) -> bool {
        !self.gpu_cards.is_empty() || self.cards.len() > 1
    }

    pub fn facts(&self) -> Facts {
        let info = read("/proc/cpuinfo");
        let field = |line: &str, name: &str| -> Option<String> {
            Some(line.strip_prefix(name)?.trim_start().strip_prefix(':')?.trim().to_owned())
        };
        let model = info.lines().find_map(|l| field(l, "model name")).unwrap_or_default();
        let (mut sockets, mut cores, mut socket) = (HashSet::new(), HashSet::new(), None);
        for line in info.lines() {
            if let Some(id) = field(line, "physical id") {
                sockets.insert(id.clone());
                socket = Some(id);
            } else if let Some(core) = field(line, "core id") {
                cores.extend(socket.take().map(|s| (s, core)));
            }
        }
        let file = |name: &str| number(format!("/sys/devices/system/cpu/cpu0/cpufreq/{name}"));
        let named = model.split_once("@ ").and_then(|(_, r)| r.split_once("GHz")?.0.parse::<f64>().ok());
        let base = named.map(|g| (g * 1e9).round() as i64).unwrap_or_else(|| match file("base_frequency") {
            0 => file("cpuinfo_max_freq") * 1000,
            kilo => kilo * 1000,
        });
        let (mut caches, mut seen) = (BTreeMap::new(), HashSet::new());
        for index in numbered("/sys/devices/system/cpu", "cpu").iter().flat_map(|c| sorted(c.join("cache"))) {
            let text = |name: &str| read(index.join(name)).trim().to_owned();
            let Some(size) = text("size").strip_suffix('K').and_then(|s| s.parse::<i64>().ok()) else { continue };
            let level = text("level");
            if seen.insert((level.clone(), text("type"), text("shared_cpu_list"))) {
                *caches.entry(level).or_insert(0) += size * 1024;
            }
        }
        let flags = info.lines().find_map(|l| field(l, "flags")).unwrap_or_default();
        Facts {
            model: model.split_whitespace().collect::<Vec<_>>().join(" "),
            sockets: sockets.len().max(1),
            cores: if cores.is_empty() { cpus() } else { cores.len() },
            threads: cpus(),
            base,
            caches,
            virtual_: flags.split(' ').any(|f| f == "vmx" || f == "svm"),
        }
    }

    fn cpu_total(&mut self) -> f64 {
        let line = first_line("/proc/stat");
        if !line.starts_with("cpu ") {
            return 0.0;
        }
        let now = times(&line);
        used(now, self.total_before.replace(now).unwrap_or(now))
    }

    fn cpu(&mut self) -> Vec<f64> {
        let now: Vec<(u64, u64)> = read("/proc/stat").lines().take_while(|l| l.starts_with("cpu")).map(times).collect();
        self.total_before = now.first().copied().or(self.total_before);
        let out = now.iter().enumerate().map(|(i, n)| used(*n, self.cpu_before.get(i).copied().unwrap_or(*n))).collect();
        self.cpu_before = now;
        out
    }

    fn disk(&mut self, seconds: f64, full: bool) -> Vec<DiskNow> {
        let mut now: HashMap<String, Vec<i64>> = HashMap::new();
        for line in read("/proc/diskstats").lines() {
            let parts: Vec<&str> = line.split_ascii_whitespace().collect();
            if parts.len() >= 14 {
                now.insert(parts[2].to_owned(), parts[3..14].iter().map(|x| x.parse().unwrap_or(0)).collect());
            }
        }
        let diff = |name: &str| -> Option<Vec<f64>> {
            let new = now.get(name)?;
            let old = self.io_before.get(name).unwrap_or(new);
            Some(new.iter().zip(old).map(|(a, b)| (a - b) as f64).collect())
        };
        let active = |d: &[f64]| round((d[9] / 10.0 / seconds).min(100.0), 1);
        let out = if full {
            self.disks.get_or_insert_with(find_disks);
            let known = self.disks.iter().flatten();
            known
                .filter_map(|disk| {
                    let d = diff(&disk.name)?;
                    let done = d[0] + d[4];
                    Some(DiskNow::Full {
                        disk: disk.clone(),
                        active: active(&d),
                        read: (d[2] * 512.0 / seconds).round(),
                        write: (d[6] * 512.0 / seconds).round(),
                        response: if done > 0.0 { round((d[3] + d[7]) / done, 1) } else { 0.0 },
                    })
                })
                .collect()
        } else {
            self.disk_names.iter().filter_map(|n| Some(DiskNow::Total { active: active(&diff(n)?) })).collect()
        };
        self.io_before = now;
        out
    }

    fn network(&mut self, seconds: f64, full: bool, device: &str) -> Vec<NetNow> {
        let (mut out, mut now) = (vec![], HashMap::new());
        for card in sorted("/sys/class/net").into_iter().filter(|c| c.join("device").exists()) {
            let name = name_of(&card);
            let bytes = (number(card.join("statistics/rx_bytes")), number(card.join("statistics/tx_bytes")));
            let old = self.net_before.get(&name).copied().unwrap_or(bytes);
            now.insert(name.clone(), bytes);
            if read(card.join("operstate")).trim() != "up" {
                self.speeds.remove(&name);
                continue;
            }
            let rate = |new: i64, old: i64| ((new - old).max(0) as f64 / seconds).round();
            let (receive, send) = (rate(bytes.0, old.0), rate(bytes.1, old.1));
            let speed = *self.speeds.entry(name.clone()).or_insert_with(|| number(card.join("speed")).max(0));
            if !full {
                out.push(NetNow::Total { receive, send, speed });
                continue;
            }
            let wifi = card.join("wireless").exists();
            let detail = device.strip_prefix("net-") == Some(name.as_str());
            let mut signal = -1;
            if wifi && detail {
                let text = read("/proc/net/wireless");
                let line = text.lines().find_map(|l| l.trim_start().strip_prefix(name.as_str())?.strip_prefix(':'));
                if let Some(link) = line.and_then(|l| l.split_ascii_whitespace().nth(1)?.parse::<f64>().ok()) {
                    signal = (link / 70.0 * 100.0).round() as i64;
                }
            }
            let address = if detail { address(&name) } else { String::new() };
            out.push(NetNow::Full { adapter: self.device_name(&card.join("device")), name, wifi, speed, receive, send, address, signal });
        }
        self.net_before = now;
        out
    }

    /// What the maker calls it, from the list of the hwdata package
    fn device_name(&mut self, path: &Path) -> String {
        let real = path.canonicalize().unwrap_or_else(|_| path.to_owned());
        if let Some(name) = self.names.get(&real) {
            return name.clone();
        }
        let mut name = real.parent().map_or(String::new(), |p| read(p.join("product")).trim().to_owned());
        let id = |file: &str| read(path.join(file)).trim().get(2..).unwrap_or("").to_owned();
        let (vendor, device) = (id("vendor"), id("device"));
        if !vendor.is_empty() && !device.is_empty() {
            let text = read("/usr/share/hwdata/pci.ids");
            let mut lines = text.lines();
            let maker = lines.find_map(|l| l.strip_prefix(vendor.as_str())?.strip_prefix("  "));
            if let Some(maker) = maker {
                let mine = lines.take_while(|l| l.starts_with(['\t', '#'])).find_map(|l| l.strip_prefix('\t')?.strip_prefix(device.as_str())?.strip_prefix("  "));
                let inside = |s: &str, end: Option<usize>| Some(s.get(s.find('[')? + 1..end?)?.to_owned()).filter(|n| !n.is_empty());
                let short = inside(maker, maker.find(']')).map(|m| m.split('/').next().unwrap_or("").to_owned());
                let short = short.unwrap_or_else(|| maker.split_whitespace().next().unwrap_or("").to_owned());
                let long = mine.unwrap_or(maker);
                name = format!("{short} {}", inside(long, long.rfind(']')).unwrap_or_else(|| long.to_owned()));
            }
        }
        self.names.insert(real, name.clone());
        name
    }

    fn gpus(&mut self, full: bool) -> Vec<GpuNow> {
        let cards = self.gpu_cards.clone();
        let look = |dev: PathBuf| {
            let file = |name: &str| number(dev.join(name));
            let sleeps = asleep(&dev);
            let busy = if sleeps { 0 } else { file("gpu_busy_percent") };
            if !full {
                return GpuNow::Total { busy };
            }
            let heat = if sleeps { vec![] } else { sorted(dev.join("hwmon")) }.into_iter().map(|h| h.join("temp1_input")).find(|h| h.exists());
            GpuNow::Full {
                name: self.device_name(&dev),
                busy,
                driver: name_of(&dev.join("driver").canonicalize().unwrap_or_else(|_| "driver".into())),
                vram_used: file("mem_info_vram_used"),
                vram_total: file("mem_info_vram_total"),
                shared_used: file("mem_info_gtt_used"),
                shared_total: file("mem_info_gtt_total"),
                temp: heat.map_or(0, |h| (number(h) as f64 / 1000.0).round() as i64),
            }
        };
        cards.into_iter().map(look).collect()
    }

    /// Seconds since the last look
    fn step(&mut self) -> f64 {
        self.heat.look();
        let now = Instant::now();
        self.at.replace(now).map_or(1.0, |at| (now - at).as_secs_f64().max(0.05))
    }

    /// What the heads of the columns on the Processes page show
    pub fn totals(&mut self) -> Now {
        let seconds = self.step();
        Now {
            full: false,
            cpu: self.cpu_total(),
            more: None,
            memory: memory(false),
            disks: self.disk(seconds, false),
            nets: self.network(seconds, false, ""),
            gpus: self.gpus(false),
            cards: self.cards.clone(),
        }
    }

    pub fn cores(&mut self) -> Vec<f64> {
        self.cpu().into_iter().skip(1).collect()
    }

    pub fn sample(&mut self, device: &str) -> Now {
        let seconds = self.step();
        let mut cores = self.cpu();
        let cpu = if cores.is_empty() { 0.0 } else { cores.remove(0) };
        let mut more = More { cores, speed: speed(), processes: 0, threads: 0, handles: 0, uptime: 0, held: self.heat.held() };
        if device == "cpu" {
            let first = |path: &str, at: usize| first_line(path).split_ascii_whitespace().nth(at).unwrap_or("").to_owned();
            more.threads = first("/proc/loadavg", 3).split_once('/').and_then(|(_, n)| n.parse().ok()).unwrap_or(0);
            more.processes = count();
            more.handles = first("/proc/sys/fs/file-nr", 0).parse().unwrap_or(0);
            more.uptime = first("/proc/uptime", 0).parse::<f64>().unwrap_or(0.0) as i64;
        }
        Now {
            full: true,
            cpu,
            more: Some(more),
            memory: memory(true),
            disks: self.disk(seconds, true),
            nets: self.network(seconds, true, device),
            gpus: self.gpus(true),
            cards: self.cards.clone(),
        }
    }
}
