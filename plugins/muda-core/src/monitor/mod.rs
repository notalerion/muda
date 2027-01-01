// SPDX-License-Identifier: GPL-3.0-or-later
//! Data source of the task manager window. Reads /proc and /sys.
//!
//! Writes one JSON object per line. Reads commands from stdin, one JSON object per line:
//!   {"do": "view", "page": "processes"|"performance"|"startup"|"services"|"settings"|"load"|"", "device": "cpu", "interval": 1.0}
//!                                           what to sample; "" or unseen window samples nothing.
//!                                           "load" is for the shell: each processor and the busiest programs, no window needed
//!   {"do": "end", "tasks": [[pid, start], ...]}   end these processes, never a reused pid
//!   {"do": "startup", "id": "x.desktop", "on": true}
//!   {"do": "service", "name": "x.service", "user": true, "verb": "start"|"stop"|"restart"}
//! Ends when stdin closes, so nothing stays behind when the window is gone.
//!
//!   muda-core task-monitor --startup [ID on|off]   the startup apps as JSON, for Settings
//!   muda-core task-monitor --held                  whether heat holds the processor back in the next two seconds, for the repair

mod heat;
mod hypr;
mod machine;
mod processes;
mod startup;

use crate::util;
use processes::{seconds_of, Wanted};
use serde::Serialize;
use serde_json::{json, Value};
use std::io::{self, Write};
use std::os::fd::{AsRawFd, FromRawFd, OwnedFd};
use std::os::unix::process::CommandExt;
use std::process::{Command, ExitCode, Stdio};
use std::time::{Duration, Instant};

const LOOK_FOR: Duration = Duration::from_secs(2);
const LOOK_AGAIN_WHILE_UNSEEN: Duration = Duration::from_secs(1);
const KILL_AFTER: Duration = Duration::from_secs(3); // between asking a program to end and forcing it

// Without them the session or its sound is gone: the window asks first
const CRITICAL_SERVICES: [&str; 17] = [
    "dbus", "pipewire", "wireplumber", "systemd-", "user@", "session-", "xdg-desktop-portal", "polkit", "sddm", "greetd", "gdm", "lightdm",
    "hypr", "muda", "wayland-", "uwsm", "quickshell",
];

/// Programs are started and not waited for; this waits, so that they do not stay behind as zombies
fn send_off(command: &mut Command) {
    let quiet = command.stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null());
    if let Ok(mut child) = quiet.spawn() {
        std::thread::spawn(move || child.wait());
    }
}

#[derive(Serialize)]
struct Service {
    name: String,
    about: String,
    state: String,
    sub: String,
    user: bool,
    critical: bool,
}

fn services() -> Vec<Service> {
    let mut out = vec![];
    for user in [true, false] {
        let mut command = Command::new("systemctl");
        command.args(user.then_some("--user")).args(["list-units", "--type=service", "--all", "--output=json", "--no-pager"]);
        let Ok(said) = util::run(&mut command, None, Duration::from_secs(5)) else { continue };
        let units: Vec<Value> = if said.status.success() { serde_json::from_slice(&said.stdout).unwrap_or_default() } else { vec![] };
        for unit in units.iter().filter(|u| u["load"] != "not-found") {
            let field = |name: &str| unit[name].as_str().unwrap_or("").to_owned();
            let name = field("unit");
            let critical = CRITICAL_SERVICES.iter().any(|c| name.starts_with(c)) || name.starts_with("graphical-session");
            out.push(Service { name, about: field("description"), state: field("active"), sub: field("sub"), user, critical });
        }
    }
    out.sort_by_cached_key(|s| (!s.user, s.name.to_lowercase()));
    out
}

/// One process and no other that gets its number later
struct Held(OwnedFd);

impl Held {
    fn take(pid: i32, start: u64) -> Option<(Held, processes::Stat)> {
        let fd = unsafe { libc::syscall(libc::SYS_pidfd_open, pid, 0) };
        let held = (fd >= 0).then(|| Held(unsafe { OwnedFd::from_raw_fd(fd as i32) }))?;
        processes::stat(pid).filter(|s| s.start == start).map(|s| (held, s))
    }

    fn send(&self, signal: i32) -> io::Result<()> {
        let sent = unsafe { libc::syscall(libc::SYS_pidfd_send_signal, self.0.as_raw_fd(), signal, std::ptr::null::<libc::siginfo_t>(), 0) };
        if sent == 0 { Ok(()) } else { Err(io::Error::last_os_error()) }
    }
}

/// Waits for programs that were asked to end; ends those that are still there after KILL_AFTER
fn force(mut tasks: Vec<(i32, u64)>) {
    let until = Instant::now() + KILL_AFTER;
    while !tasks.is_empty() {
        let late = Instant::now() >= until;
        tasks.retain(|&(pid, start)| processes::stat(pid).is_some_and(|s| s.start == start && s.state != b'Z'));
        if late {
            for (held, _) in tasks.into_iter().filter_map(|(pid, start)| Held::take(pid, start)) {
                let _ = held.send(libc::SIGKILL);
            }
            return;
        }
        std::thread::sleep(Duration::from_millis(100));
    }
}

#[derive(Default)]
pub struct Work {
    processes: processes::Processes,
    awake: f64,
    boot: f64,
}

impl Work {
    pub fn since_last_look(&mut self) -> Option<Value> {
        let (awake, boot) = (seconds_of(libc::CLOCK_MONOTONIC), seconds_of(libc::CLOCK_BOOTTIME));
        let rows = self.processes.sample(Wanted { gpu: true, net: false });
        let looked_before = self.boot > 0.0;
        let (worked, passed) = (awake - self.awake, boot - self.boot);
        (self.awake, self.boot) = (awake, boot);
        if !looked_before {
            return None;
        }
        let mut hypr = hypr::Hypr::new();
        let tasks = processes::grouped(&rows, hypr.windows());
        Some(json!({ "what": "work", "awake": worked.round(), "asleep": (passed - worked).max(0.0).round(), "programs": processes::work(&tasks, std::os::unix::process::parent_id() as i32) }))
    }
}

struct Program {
    page: String,
    device: String,
    interval: f64,
    processes: processes::Processes,
    machine: machine::Machine,
    hypr: hypr::Hypr,
    facts_sent: bool,
    services_at: Option<Instant>,
    out: io::BufWriter<io::Stdout>,
}

/// A line of the answer: its kind, then what it says
#[derive(Serialize)]
struct Line<T> {
    kind: &'static str,
    #[serde(flatten)]
    what: T,
}

#[derive(Serialize)]
struct Items<T> {
    items: T,
}

impl Program {
    fn say<T: Serialize>(out: &mut io::BufWriter<io::Stdout>, kind: &'static str, what: T) -> io::Result<()> {
        serde_json::to_writer(&mut *out, &Line { kind, what })?;
        out.write_all(b"\n")?;
        out.flush()
    }

    fn active_page(&self) -> &str {
        if self.page == "load" {
            return "load";
        }
        if !self.hypr.seen || matches!(self.page.as_str(), "startup" | "settings") {
            return "";
        }
        &self.page
    }

    fn is_kept_waiting(&self) -> bool {
        !self.hypr.seen && matches!(self.page.as_str(), "processes" | "performance" | "services")
    }

    fn next_step(&self) -> Duration {
        Duration::from_secs_f64(if self.page == "services" { 5.0 } else { self.interval })
    }

    fn end(&mut self, tasks: &[Value]) -> io::Result<()> {
        let (mut refused, mut asked) = (vec![], vec![]);
        for task in tasks {
            let (Some(pid), Some(start)) = (task[0].as_i64().and_then(|p| i32::try_from(p).ok()), task[1].as_u64()) else { continue };
            let Some((held, now)) = (pid > 1).then(|| Held::take(pid, start)).flatten() else { continue };
            let sent = held.send(libc::SIGTERM);
            if sent.is_ok() {
                if matches!(now.state, b'T' | b't') {
                    let _ = held.send(libc::SIGCONT); // a stopped program cannot answer
                }
                asked.extend([pid.to_string(), start.to_string()]);
            } else if sent.is_err_and(|e| e.raw_os_error() == Some(libc::EPERM)) {
                refused.push(now.comm);
            }
        }
        if !asked.is_empty() {
            // A process of its own: closing the window must not save a program that does not listen
            let mut command = Command::new(std::env::current_exe()?);
            command.args(["task-monitor", "--force"]).args(asked);
            unsafe {
                command.pre_exec(|| {
                    libc::setsid();
                    Ok(())
                })
            };
            send_off(&mut command);
        }
        if !refused.is_empty() {
            Self::say(&mut self.out, "denied", json!({ "names": refused }))?;
        }
        Ok(())
    }

    fn command(&mut self, message: &Value) -> io::Result<()> {
        let text = |name: &str| message[name].as_str().unwrap_or("");
        match text("do") {
            "view" => {
                self.page = text("page").to_owned();
                if !text("device").is_empty() {
                    self.device = text("device").to_owned();
                }
                self.interval = message["interval"].as_f64().unwrap_or(1.0).clamp(0.5, 10.0);
                self.services_at = None;
                if self.page == "startup" {
                    Self::say(&mut self.out, "startup", Items { items: startup::list() })?;
                }
            }
            "end" => self.end(message["tasks"].as_array().map_or(&[], Vec::as_slice))?,
            "startup" => {
                if let Err(error) = startup::set(text("id"), message["on"] == true) {
                    Self::say(&mut self.out, "error", json!({ "text": error.to_string() }))?;
                }
                Self::say(&mut self.out, "startup", Items { items: startup::list() })?;
            }
            "service" => {
                let (verb, name) = (text("verb"), text("name"));
                if !matches!(verb, "start" | "stop" | "restart") || !name.ends_with(".service") || name.starts_with('-') {
                    return Ok(());
                }
                // May ask for the password, so it must not hold up the rest
                send_off(Command::new("systemctl").args((message["user"] == true).then_some("--user")).args([verb, name]));
                self.services_at = Instant::now().checked_sub(Duration::from_secs(4));
            }
            _ => {}
        }
        Ok(())
    }

    fn show(&mut self) -> io::Result<()> {
        match self.active_page() {
            "processes" => {
                Self::say(&mut self.out, "machine", self.machine.totals())?;
                let rows = self.processes.sample(Wanted { gpu: self.machine.has_gpu(), net: true });
                Self::say(&mut self.out, "tasks", Items { items: processes::grouped(&rows, self.hypr.windows()) })?;
            }
            "load" => {
                let rows = self.processes.sample(Wanted { gpu: false, net: false });
                let top = processes::busiest(&processes::grouped(&rows, self.hypr.windows()), 4);
                Self::say(&mut self.out, "load", json!({ "cores": self.machine.cores(), "speed": machine::speed(), "top": top }))?;
            }
            "performance" => {
                if !self.facts_sent {
                    Self::say(&mut self.out, "facts", self.machine.facts())?;
                    self.facts_sent = true;
                }
                Self::say(&mut self.out, "machine", self.machine.sample(&self.device))?;
            }
            "services" if self.services_at.is_none_or(|at| at.elapsed() > Duration::from_millis(4900)) => {
                self.services_at = Some(Instant::now());
                Self::say(&mut self.out, "services", Items { items: services() })?;
            }
            _ => {}
        }
        Ok(())
    }

    fn run(&mut self) -> io::Result<()> {
        // The first look, so that the second one has something to compare with
        self.machine.totals();
        self.processes.sample(Wanted { gpu: self.machine.has_gpu(), net: true });
        let ms = Duration::from_millis;
        let mut due = Instant::now() + ms(60); // short gap so the first rates have two looks without delaying startup
        let mut rest: Vec<u8> = vec![];
        loop {
            if self.is_kept_waiting() {
                due = due.min(Instant::now() + LOOK_AGAIN_WHILE_UNSEEN);
            }
            let wait = if self.active_page().is_empty() && !self.is_kept_waiting() {
                -1
            } else {
                due.saturating_duration_since(Instant::now()).as_micros().div_ceil(1000) as i32
            };
            let watch = |fd| libc::pollfd { fd, events: libc::POLLIN, revents: 0 };
            let mut fds = [watch(0), watch(self.hypr.events().map_or(-1, |s| s.as_raw_fd()))];
            if unsafe { libc::poll(fds.as_mut_ptr(), 2, wait) } < 0 && io::Error::last_os_error().kind() != io::ErrorKind::Interrupted {
                return Err(io::Error::last_os_error());
            }
            if fds[1].revents != 0 && self.hypr.on_readable() && !self.active_page().is_empty() {
                due = Instant::now() + ms(20);
            }
            if fds[0].revents != 0 {
                let mut data = [0u8; 65536];
                let many = unsafe { libc::read(0, data.as_mut_ptr().cast(), data.len()) };
                if many <= 0 {
                    return Ok(());
                }
                rest.extend_from_slice(&data[..many as usize]);
                let mut view = false;
                while let Some(end) = rest.iter().position(|&b| b == b'\n') {
                    let line: Vec<u8> = rest.drain(..=end).collect();
                    match serde_json::from_slice::<Value>(&line) {
                        Ok(message) => {
                            view |= message["do"] == "view";
                            self.command(&message)?;
                        }
                        Err(_) if line.len() == 1 => {}
                        Err(error) => eprintln!("task-monitor: bad command: {error}"),
                    }
                }
                if !self.active_page().is_empty() {
                    let soon = Instant::now() + ms(50);
                    due = if view { soon } else { due.min(soon) };
                }
            }
            if self.is_kept_waiting() && Instant::now() >= due {
                self.hypr.refresh();
                due = Instant::now() + if self.hypr.seen { Duration::ZERO } else { LOOK_AGAIN_WHILE_UNSEEN };
            }
            if !self.active_page().is_empty() && Instant::now() >= due {
                self.show()?;
                due = Instant::now() + self.next_step();
            }
        }
    }
}

pub fn main(args: &[String]) -> ExitCode {
    match args.first().map(String::as_str) {
        Some("--force") => {
            let numbers: Vec<u64> = args[1..].iter().filter_map(|n| n.parse().ok()).collect();
            force(numbers.chunks_exact(2).map(|p| (p[0] as i32, p[1])).collect());
        }
        Some("--startup") => {
            if let [_, id, on, ..] = args {
                if let Err(error) = startup::set(id, on == "on") {
                    eprintln!("{error}");
                    return ExitCode::FAILURE;
                }
            }
            println!("{}", json!(startup::list()));
        }
        Some("--held") => {
            let mut heat = heat::Heat::new();
            heat.look();
            std::thread::sleep(LOOK_FOR);
            heat.look();
            println!("{}", json!(heat.held()));
        }
        _ => {
            let mut program = Program {
                page: "processes".into(),
                device: "cpu".into(),
                interval: 1.0,
                processes: processes::Processes::default(),
                machine: machine::Machine::new(),
                hypr: hypr::Hypr::new(),
                facts_sent: false,
                services_at: None,
                out: io::BufWriter::with_capacity(1 << 16, io::stdout()),
            };
            // The window has gone
            let _ = program.run();
        }
    }
    ExitCode::SUCCESS
}
