// SPDX-License-Identifier: GPL-3.0-or-later
//! What is installed, removed and updated: one after the other, each with its progress, and stopped when asked.
use crate::{
    aur,
    catalog::Entry,
    local::{Remote, helper_of_root},
    say,
    util::{self, Fault, command, fault},
    world,
};
use serde::Serialize;
use serde_json::{Value, json};
use std::{
    fs,
    io::{BufRead, BufReader, Read, Write},
    os::{fd::FromRawFd, unix::process::CommandExt},
    process::{ChildStdin, Command, Stdio},
    sync::{Condvar, Mutex, MutexGuard, PoisonError},
    time::{Duration, Instant},
};

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum State {
    #[default]
    Waiting,
    Working,
    Done,
    Cancelled,
    Failed,
}

impl State {
    fn is_open(self) -> bool {
        matches!(self, State::Waiting | State::Working)
    }
}

#[derive(Clone, Debug, Default, Serialize)]
pub struct Job {
    pub job: u64,
    pub key: String,
    pub name: String,
    pub icon: String,
    pub verb: String,
    /// The copy it is about: "flathub" or what pacman knows, and its name there.
    pub source: &'static str,
    pub copy: String,
    pub state: State,
    pub phase: String,
    pub progress: f64,
    pub done: u64,
    pub total: u64,
    pub cancel: bool,
    pub error: String,
    pub text: String,
    pub detail: String,
    pub at: i64,
    /// What it does; taken away when it starts or never will.
    #[serde(skip)]
    work: Option<Work>,
}

#[derive(Clone, Debug, PartialEq)]
pub enum Work {
    /// Packages of the system, installed together with others that wait.
    System(String),
    Flat(String),
    /// Name, and the mark of the files that the user has seen.
    Aur(String, String),
    RemoveSystem(String),
    /// Id, with its own files, of the user only.
    RemoveFlat(String, bool, bool),
    UpdateFlat(String, bool),
    All,
}

impl Work {
    fn copy(&self) -> (&'static str, &str) {
        match self {
            Work::System(id) | Work::RemoveSystem(id) => ("system", id),
            Work::Aur(id, _) => ("aur", id),
            Work::Flat(id) | Work::RemoveFlat(id, ..) | Work::UpdateFlat(id, _) => ("flathub", id),
            Work::All => ("", ""),
        }
    }
}

/// How the work that runs now is stopped.
enum Stop {
    /// The administrator's part is told.
    Say(ChildStdin),
    /// A group of processes of the user.
    Group(i32),
}

#[derive(Default)]
struct Queue {
    jobs: Vec<Job>,
    last: u64,
    stop: Option<Stop>,
    stopped: bool,
    closing: bool,
}

static QUEUE: Mutex<Option<Queue>> = Mutex::new(None);
static MORE: Condvar = Condvar::new();

struct Held(MutexGuard<'static, Option<Queue>>);

impl std::ops::Deref for Held {
    type Target = Queue;
    fn deref(&self) -> &Queue {
        self.0.as_ref().unwrap()
    }
}

impl std::ops::DerefMut for Held {
    fn deref_mut(&mut self) -> &mut Queue {
        self.0.as_mut().unwrap()
    }
}

fn queue() -> Held {
    let mut q = QUEUE.lock().unwrap_or_else(PoisonError::into_inner);
    q.get_or_insert_default();
    Held(q)
}

fn tell(j: &Job) {
    say(&json!({"event": "job", "job": j}));
}

pub fn list() -> Vec<Job> {
    queue().jobs.clone()
}

pub fn clear() {
    let mut q = queue();
    q.jobs.retain(|j| j.state.is_open());
}

pub fn add(e: Option<&Entry>, verb: &str, work: Work) -> Result<u64, Fault> {
    let done = put(&mut queue(), e, verb, work);
    MORE.notify_all();
    done
}

/// All at once, so that the first does not start without the others: one password for them.
pub fn add_all(verb: &str, all: Vec<(Entry, Work)>) -> Vec<u64> {
    let mut q = queue();
    let done = all.into_iter().filter_map(|(e, work)| put(&mut q, Some(&e), verb, work).ok()).collect();
    drop(q);
    MORE.notify_all();
    done
}

fn put(q: &mut Queue, e: Option<&Entry>, verb: &str, work: Work) -> Result<u64, Fault> {
    let key = e.map(|e| e.key.clone()).unwrap_or_default();
    if q.closing || q.jobs.iter().any(|j| j.key == key && j.state.is_open()) {
        return fault("busy", key);
    }
    q.last += 1;
    let (source, copy) = work.copy();
    let copy = copy.to_string();
    let j = Job { job: q.last, key, name: e.map(|e| e.name.clone()).unwrap_or_default(), icon: e.map(|e| e.icon.clone()).unwrap_or_default(), verb: verb.into(), source, copy, progress: -1.0, cancel: true, at: util::now(), work: Some(work), ..Job::default() };
    q.jobs.push(j.clone());
    tell(&j);
    Ok(j.job)
}

pub fn cancel(job: u64) {
    let mut q = queue();
    if let Some(j) = q.jobs.iter_mut().find(|j| j.job == job && j.state == State::Waiting) {
        j.state = State::Cancelled;
        j.cancel = false;
        j.work = None;
        tell(j);
        return;
    }
    if q.jobs.iter().any(|j| j.job == job && j.state == State::Working && j.cancel) {
        stop(&mut q);
    }
}

fn stop(q: &mut Queue) {
    q.stopped = true;
    match &mut q.stop {
        Some(Stop::Say(to)) => drop(to.write_all(b"cancel\n").and_then(|()| to.flush())),
        Some(Stop::Group(id)) => drop(unsafe { libc::kill(-*id, libc::SIGINT) }),
        None => {}
    }
}

/// The window is gone: what waits is dropped, what can be stopped is, and the rest is waited for.
pub fn close() {
    let mut q = queue();
    q.closing = true;
    q.jobs.iter_mut().for_each(|j| j.work = None);
    let busy = |q: &Queue| q.jobs.iter().any(|j| j.state == State::Working && j.verb != "updateAll");
    if q.jobs.iter().any(|j| j.state == State::Working && j.cancel && j.verb != "updateAll") {
        stop(&mut q);
    }
    let _ = MORE.wait_timeout_while(q.0, Duration::from_secs(1800), |q| q.as_ref().is_some_and(busy));
}

/// The jobs that are worked on now; what is told is told of all of them.
struct Hand {
    jobs: Vec<u64>,
    told: Instant,
    phase: String,
}

impl Hand {
    fn change(&mut self, always: bool, with: impl Fn(&mut Job)) {
        let mut q = queue();
        // Five times a second is enough for the eye
        let speak = always || self.told.elapsed() > Duration::from_millis(200);
        for j in q.jobs.iter_mut().filter(|j| self.jobs.contains(&j.job)) {
            with(j);
            if speak {
                tell(j);
            }
        }
        if speak {
            self.told = Instant::now();
        }
    }

    fn step(&mut self, phase: &str, done: u64, total: u64) {
        self.far(phase, done, total, phase == "download");
    }

    /// `bytes`: done and total are a size that the window can show.
    fn far(&mut self, phase: &str, done: u64, total: u64, bytes: bool) {
        let new = phase != self.phase;
        self.phase = phase.into();
        self.change(new, |j| {
            j.phase = phase.into();
            j.progress = if total > 0 { (done as f64 / total as f64).min(1.0) } else { -1.0 };
            (j.done, j.total) = if bytes { (done, total) } else { (0, 0) };
            j.cancel = ["", "download", "build", "lock"].contains(&phase);
        });
    }

    fn stopped(&self) -> bool {
        queue().stopped
    }

    /// Never two at once: waits for another pacman before the password is asked.
    fn lock(&mut self) -> Result<(), Fault> {
        while crate::local::pacman_works() {
            self.step("lock", 0, 0);
            std::thread::sleep(Duration::from_millis(400));
            if self.stopped() {
                return fault("cancelled", "");
            }
        }
        Ok(())
    }

    /// Runs flatpak at a terminal of its own, because it tells how far it is only there.
    fn flatpak(&mut self, args: &[&str]) -> Result<(), Fault> {
        let (mut ours, mut theirs) = (0, 0);
        let mut size = libc::winsize { ws_row: 40, ws_col: 160, ws_xpixel: 0, ws_ypixel: 0 };
        if unsafe { libc::openpty(&mut ours, &mut theirs, std::ptr::null_mut(), std::ptr::null_mut(), &mut size) } != 0 {
            return fault("other", "no terminal");
        }
        let (mut from, to) = unsafe { (fs::File::from_raw_fd(ours), fs::File::from_raw_fd(theirs)) };
        unsafe { libc::fcntl(ours, libc::F_SETFD, libc::FD_CLOEXEC) };
        let mut c = command("flatpak", args);
        c.env("TERM", "xterm").env("LANGUAGE", util::language()).process_group(0);
        c.stdout(to.try_clone().map_err(|e| Fault { word: "other".into(), detail: e.to_string() })?).stderr(to);
        let mut child = self.start(&mut c)?;
        drop(c);
        let (mut all, mut some) = (String::new(), [0u8; 4096]);
        while let Ok(n) = from.read(&mut some) {
            if n == 0 {
                break;
            }
            let new = String::from_utf8_lossy(&some[..n]).into_owned();
            if let Some((part, whole)) = progress(&new) {
                self.far(if args[0] == "uninstall" { "remove" } else { "download" }, part, whole, false);
            }
            all.push_str(&new);
            if all.len() > 64 << 10 {
                all = all.chars().skip(all.chars().count() / 2).collect();
            }
        }
        let good = child.wait().is_ok_and(|s| s.success());
        self.over(good, || {
            let text = clean(&all);
            let low = text.to_lowercase();
            let is = |w: &[&str]| w.iter().any(|w| low.contains(w));
            let word = match () {
                () if is(&["not allowed for user", "authentication", "not authorized", "dismissed"]) => "password",
                () if is(&["could not resolve", "couldn't resolve", "could not connect", "couldn't connect", "timeout", "network is unreachable"]) => "offline",
                () if is(&["no space left", "not enough disk space", "min-free-space"]) => "space",
                () if is(&["gpg", "signature"]) => "keys",
                () if is(&["nothing matches", "no remote refs found"]) => "gone",
                () if args[0] == "uninstall" => "other",
                () => "download",
            };
            Fault { word: word.into(), detail: last(&text, 6) }
        })
    }

    fn start(&mut self, c: &mut Command) -> Result<std::process::Child, Fault> {
        let mut q = queue();
        if q.stopped {
            return fault("cancelled", "");
        }
        let child = c.spawn().map_err(|e| Fault { word: "missing".into(), detail: e.to_string() })?;
        q.stop = Some(Stop::Group(child.id() as i32));
        Ok(child)
    }

    /// After a program ended: nothing is left to stop.
    fn over(&mut self, good: bool, why: impl FnOnce() -> Fault) -> Result<(), Fault> {
        let mut q = queue();
        q.stop = None;
        match () {
            () if good => Ok(()),
            () if q.stopped => fault("cancelled", ""),
            () => Err(why()),
        }
    }
}

impl aur::Hands for Hand {
    fn phase(&mut self, phase: &str) {
        self.step(phase, 0, 0);
    }

    fn run(&mut self, mut c: Command, line: &mut dyn FnMut(&str)) -> Result<bool, Fault> {
        let (from, to) = std::io::pipe().map_err(|e| Fault { word: "other".into(), detail: e.to_string() })?;
        c.stdout(to.try_clone().map_err(|e| Fault { word: "other".into(), detail: e.to_string() })?).stderr(to).process_group(0);
        let mut child = self.start(&mut c)?;
        drop(c);
        let mut from = BufReader::new(from);
        let mut one = Vec::new();
        while from.read_until(b'\n', &mut one).is_ok_and(|n| n > 0) {
            line(String::from_utf8_lossy(&one).trim_end());
            one.clear();
        }
        let good = child.wait().is_ok_and(|s| s.success());
        match self.over(good, || Fault { word: String::new(), detail: String::new() }) {
            Err(f) if f.word == "cancelled" => Err(f),
            _ => Ok(good),
        }
    }

    /// The administrator's part, with one password.
    fn root(&mut self, args: &[String]) -> Result<(), Fault> {
        if !util::has("pkexec") {
            return fault("missing", "polkit");
        }
        let Some(helper) = helper_of_root() else { return fault("rootcopy", "") };
        self.lock()?;
        self.step("password", 0, 0);
        let mut c = command("pkexec", &[&helper.to_string_lossy()]);
        c.args(args).stdin(Stdio::piped()).stdout(Stdio::piped()).stderr(Stdio::piped()).process_group(0);
        let mut child = c.spawn().map_err(|e| Fault { word: "missing".into(), detail: e.to_string() })?;
        let (to, out, mut err) = (child.stdin.take().unwrap(), child.stdout.take().unwrap(), child.stderr.take().unwrap());
        queue().stop = Some(Stop::Say(to));
        let err = std::thread::spawn(move || {
            let mut all = String::new();
            let _ = err.read_to_string(&mut all);
            all
        });
        let mut end = Value::Null;
        for line in BufReader::new(out).lines().map_while(Result::ok) {
            let Ok(said) = serde_json::from_str::<Value>(&line) else { continue };
            if said.get("ok").is_some() {
                end = said;
            } else if let Some(phase) = said["phase"].as_str() {
                self.step(phase, said["done"].as_u64().unwrap_or(0), said["total"].as_u64().unwrap_or(0));
            }
        }
        let code = child.wait().ok().and_then(|s| s.code());
        queue().stop = None;
        let err = err.join().unwrap_or_default();
        if end["ok"] == true {
            return Ok(());
        }
        match (end["error"].as_str(), code) {
            (Some(word), _) => fault(word, end["detail"].as_str().unwrap_or("")),
            (None, Some(126)) => fault("password", err),
            (None, Some(127)) => fault(if err.contains("dismissed") { "password" } else { "refused" }, err),
            _ => fault("other", err),
        }
    }
}

fn last(text: &str, lines: usize) -> String {
    let all: Vec<&str> = text.lines().filter(|l| !l.trim().is_empty()).collect();
    all[all.len().saturating_sub(lines)..].join("\n")
}

/// Without what only moves the cursor or colours.
fn clean(text: &str) -> String {
    let mut out = String::new();
    let mut all = text.chars().peekable();
    while let Some(c) = all.next() {
        match c {
            '\u{1b}' => {
                if matches!(all.peek(), Some('[' | ']')) {
                    all.next();
                }
                while all.next_if(|c| !c.is_ascii_alphabetic()).is_some() {}
                all.next();
            }
            '\r' => out.push('\n'),
            c => out.push(c),
        }
    }
    out
}

/// "Installing 2/3… ████ 45%  1.2 MB/s" as (145, 300).
fn progress(text: &str) -> Option<(u64, u64)> {
    let text = clean(text);
    let end = text.rfind('%')?;
    let digits = |t: &str| t.chars().rev().take_while(char::is_ascii_digit).collect::<Vec<_>>().into_iter().rev().collect::<String>().parse::<u64>().ok();
    let part = digits(&text[..end])?.min(100);
    let line = text[..end].rsplit('\n').next().unwrap_or("");
    let steps = line.find('/').and_then(|at| {
        let whole: String = line[at + 1..].chars().take_while(char::is_ascii_digit).collect();
        Some((digits(&line[..at])?, whole.parse::<u64>().ok()?))
    });
    let (now, whole) = steps.filter(|(n, w)| *n >= 1 && n <= w).unwrap_or((1, 1));
    Some(((now - 1) * 100 + part, whole * 100))
}

/// The whole system, with the way of modules/updates: its restore point, its password, its record.
fn update_all(h: &mut Hand) -> Result<(), Fault> {
    let program = util::modules().join("updates/updates.py");
    if !program.is_file() {
        return fault("missing", "modules/updates");
    }
    let record = util::state().join("updates/run.json");
    let old = util::mtime(&record);
    // It goes on by itself when the store is closed, as it does without the store
    let mut c = command("python3", &["-I", &program.to_string_lossy(), "run"]);
    c.process_group(0).stdout(Stdio::piped()).stderr(Stdio::null());
    let mut child = c.spawn().map_err(|e| Fault { word: "missing".into(), detail: e.to_string() })?;
    let mut said = Value::Null;
    let mut kept = Value::Null;
    loop {
        let over = child.try_wait().ok().flatten().is_some();
        if util::mtime(&record) >= old {
            said = fs::read(&record).ok().and_then(|t| serde_json::from_slice(&t).ok()).unwrap_or(said);
        }
        if over {
            break;
        }
        if said["pid"].as_u64() == Some(u64::from(child.id())) && said != kept {
            let steps = said["steps"].as_array().map_or(1, |s| s.len().max(1));
            let done = said["steps"].as_array().map_or(0, |s| s.iter().filter(|s| s["state"] == "done" || s["state"] == "failed").count());
            let (part, whole) = (said["done"].as_f64().unwrap_or(0.0), said["total"].as_f64().unwrap_or(0.0));
            let part = if whole > 0.0 { (part / whole).min(1.0) } else { 0.0 };
            let phase = match (said["step"].as_str().unwrap_or(""), said["phase"].as_str().unwrap_or("")) {
                (_, p @ ("password" | "download" | "build" | "install" | "finish")) => p,
                ("fit" | "check", _) => "finish",
                _ => "",
            };
            h.change(false, |j| {
                j.phase = phase.into();
                j.progress = (done as f64 + part) / steps as f64;
                j.cancel = false;
            });
            kept = said.clone();
        }
        std::thread::sleep(Duration::from_millis(400));
    }
    let mut end = String::new();
    let _ = child.stdout.take().map(|mut o| o.read_to_string(&mut end));
    let refused: Value = end.lines().last().and_then(|l| serde_json::from_str(l).ok()).unwrap_or_default();
    let bad = if refused["ok"] == false { &refused } else { &said };
    if refused["ok"] != false && said["state"] == "done" {
        return Ok(());
    }
    let word = match bad["error"].as_str().unwrap_or("") {
        w @ ("offline" | "locked" | "space" | "conflict" | "files" | "keys" | "battery" | "news" | "busy" | "refused" | "rootcopy") => w,
        "cancelled" => "password",
        "depends" => "conflict",
        "polkit" | "contrib" => "missing",
        _ => "other",
    };
    fault(word, bad["detail"].as_str().unwrap_or(""))
}

fn does(h: &mut Hand, all: &[Work]) -> Result<(), Fault> {
    use aur::Hands;
    match &all[0] {
        Work::System(_) => {
            let names = all.iter().filter_map(|w| if let Work::System(n) = w { Some(n.clone()) } else { None });
            h.root(&["install".to_string()].into_iter().chain(names).collect::<Vec<_>>())
        }
        Work::RemoveSystem(n) => h.root(&["remove".into(), n.clone()]),
        Work::Aur(name, seen) => {
            let (cat, local) = world::both();
            aur::install(&cat, &local, name, seen, h)
        }
        Work::Flat(id) => {
            let place = match world::both().1.remote {
                Remote::None => return fault("missing", "flathub"),
                Remote::System => "--system",
                Remote::User => "--user",
            };
            h.step("download", 0, 0);
            h.flatpak(&["install", "-y", place, "flathub", &format!("app/{id}")])
        }
        Work::UpdateFlat(id, mine) => {
            h.step("download", 0, 0);
            h.flatpak(&["update", "-y", if *mine { "--user" } else { "--system" }, id])
        }
        Work::RemoveFlat(id, data, mine) => {
            h.step("remove", 0, 0);
            let mut args = vec!["uninstall", "-y", if *mine { "--user" } else { "--system" }];
            args.extend(data.then_some("--delete-data"));
            args.push(id);
            h.flatpak(&args)
        }
        Work::All => update_all(h),
    }
}

/// The one that works, for as long as the program runs.
pub fn work() {
    loop {
        let mut q = queue();
        let (jobs, all) = loop {
            let mut waiting = q.jobs.iter_mut().filter(|j| j.work.is_some());
            if let Some(first) = waiting.next() {
                let mut now = vec![first];
                // One password for all programs of the system that wait
                if matches!(now[0].work, Some(Work::System(_))) {
                    now.extend(waiting.filter(|j| matches!(j.work, Some(Work::System(_)))));
                }
                break now.into_iter().filter_map(|j| {
                    j.state = State::Working;
                    Some((j.job, j.work.take()?))
                }).unzip::<u64, Work, Vec<_>, Vec<_>>();
            }
            q = Held(MORE.wait(q.0).unwrap_or_else(PoisonError::into_inner));
        };
        q.stopped = false;
        drop(q);
        let mut h = Hand { jobs, told: Instant::now(), phase: "-".into() };
        h.change(true, |_| {});
        let end = does(&mut h, &all);
        let changed = end.is_ok() || all[0] == Work::All || world::is_old();
        if changed {
            // Before it is said to be done, so that the next question already gets the new answer
            world::again();
            if all[0] == Work::All {
                std::thread::spawn(world::flathub);
            }
        }
        let refreshed = if changed { Some(world::both()) } else { None };
        let end = end.err();
        h.change(true, |j| {
            j.phase.clear();
            j.cancel = false;
            j.at = util::now();
            (j.done, j.total) = (0, 0);
            if j.icon.is_empty() && !j.key.is_empty() {
                if let Some((cat, l)) = &refreshed {
                    j.icon = world::entry(cat, l, &j.key).map(|e| e.icon).unwrap_or_default();
                }
            }
            match &end {
                None => (j.state, j.progress) = (State::Done, 1.0),
                Some(f) if f.word == "cancelled" => (j.state, j.progress) = (State::Cancelled, -1.0),
                Some(f) => {
                    j.state = State::Failed;
                    j.progress = -1.0;
                    j.error = f.word.clone();
                    j.text = util::told(f);
                    j.detail = f.detail.chars().take(3000).collect();
                }
            }
        });
        MORE.notify_all();
        if changed {
            say(&json!({"event": "changed", "what": "library"}));
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn progress_is_read_from_what_flatpak_draws() {
        assert_eq!(progress("\r\u{1b}[KInstalling 2/3… ████▌      45%  1.2 MB/s  00:10"), Some((145, 300)));
        assert_eq!(progress("Installing… ██ 7%"), Some((7, 100)));
        assert_eq!(progress("Looking for matches…"), None);
    }
}
