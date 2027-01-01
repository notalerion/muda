// SPDX-License-Identifier: GPL-3.0-or-later
//! What several helpers need.

use rustix::fs::inotify::{self, CreateFlags, ReadFlags, WatchFlags};
use serde_json::{json, Value};
use std::fmt::Display;
use std::io::{self, Read, Write};
use std::mem::MaybeUninit;
use std::os::fd::{AsRawFd, OwnedFd};
use std::os::unix::fs::{OpenOptionsExt, PermissionsExt};
use std::path::{Path, PathBuf};
use std::process::{Command, ExitCode, Output, Stdio};
use std::sync::mpsc;
use std::time::Duration;

/// An environment variable; an empty one counts as not set
pub fn var(name: &str) -> Option<String> {
    std::env::var_os(name).map(|v| v.to_string_lossy().into_owned()).filter(|v| !v.is_empty())
}

pub fn home() -> PathBuf {
    PathBuf::from(var("HOME").unwrap_or_else(|| "/".into()))
}

/// The folder of an XDG variable, or its usual place in the home folder
pub fn xdg(name: &str, usual: &str) -> PathBuf {
    var(name).map_or_else(|| home().join(usual), PathBuf::from)
}

pub fn data_home() -> PathBuf {
    xdg("XDG_DATA_HOME", ".local/share")
}

pub fn state_home() -> PathBuf {
    xdg("XDG_STATE_HOME", ".local/state")
}

/// The folders of a variable that names several
pub fn folders(name: &str, usual: &str) -> Vec<PathBuf> {
    var(name).as_deref().unwrap_or(usual).split(':').filter(|d| !d.is_empty()).map(PathBuf::from).collect()
}

pub fn shared_data() -> Vec<PathBuf> {
    folders("XDG_DATA_DIRS", "/usr/local/share:/usr/share")
}

/// The file whole or as it was, also when two write it at once. Its folder has to be there: one that was just emptied stays away
pub fn replace(path: &Path, data: &[u8], mode: u32) -> io::Result<()> {
    let mut new = path.as_os_str().to_owned();
    new.push(format!(".{}.new", std::process::id()));
    let mut file = std::fs::OpenOptions::new().write(true).create(true).truncate(true).mode(mode).open(&new)?;
    let done = file.write_all(data).and_then(|()| std::fs::rename(&new, path));
    if done.is_err() {
        let _ = std::fs::remove_file(&new);
    }
    done
}

/// Hears from the kernel what happens to files. Without one, as when a user has too many, nothing is heard
pub struct Notes(Option<OwnedFd>);

impl Notes {
    pub fn new() -> Self {
        Self(inotify::init(CreateFlags::CLOEXEC | CreateFlags::NONBLOCK).ok())
    }

    /// For poll: -1 is passed over there
    pub fn fd(&self) -> i32 {
        self.0.as_ref().map_or(-1, AsRawFd::as_raw_fd)
    }

    pub fn watch(&self, path: impl AsRef<Path>, what: WatchFlags) -> Option<i32> {
        inotify::add_watch(self.0.as_ref()?, path.as_ref(), what).ok()
    }

    pub fn each(&self, mut hear: impl FnMut(i32, ReadFlags, &[u8])) {
        let Some(notes) = &self.0 else { return };
        let mut buffer = [MaybeUninit::uninit(); 4096];
        let mut reader = inotify::Reader::new(notes, &mut buffer);
        while let Ok(note) = reader.next() {
            hear(note.wd(), note.events(), note.file_name().map_or(&[][..], |name| name.to_bytes()));
        }
    }
}

/// One line of JSON for who asked
pub fn answer(said: Result<Value, impl Display>) -> ExitCode {
    let code = if said.is_ok() { ExitCode::SUCCESS } else { ExitCode::FAILURE };
    println!("{}", said.unwrap_or_else(|error| json!({ "ok": false, "error": error.to_string() })));
    code
}

/// Text of a file, "" when it cannot be read
pub fn read(path: impl AsRef<Path>) -> String {
    std::fs::read(path).map_or_else(|_| String::new(), text)
}

pub fn text(bytes: Vec<u8>) -> String {
    String::from_utf8(bytes).unwrap_or_else(|e| String::from_utf8_lossy(e.as_bytes()).into_owned())
}

/// The path of a file:// address
pub fn path_of(href: &str) -> Option<String> {
    let rest = href.get(..7).filter(|s| s.eq_ignore_ascii_case("file://")).map(|_| &href[7..])?;
    let rest = &rest[rest.find('/')?..]; // a host may stand before it
    let bytes = rest.split(['?', '#']).next()?.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        let code = (bytes[i] == b'%').then(|| bytes.get(i + 1..i + 3)).flatten();
        match code.and_then(|h| u8::from_str_radix(std::str::from_utf8(h).ok()?, 16).ok()) {
            Some(byte) => {
                out.push(byte);
                i += 3;
            }
            None => {
                out.push(bytes[i]);
                i += 1;
            }
        }
    }
    Some(text(out))
}

pub fn sorted(folder: impl AsRef<Path>) -> Vec<PathBuf> {
    let mut found: Vec<PathBuf> = std::fs::read_dir(folder).into_iter().flatten().flatten().map(|e| e.path()).collect();
    found.sort();
    found
}

/// Where a program is, as a shell finds it
pub fn which(program: &str) -> Option<PathBuf> {
    let runs = |p: &Path| p.metadata().is_ok_and(|m| m.is_file() && m.permissions().mode() & 0o111 != 0);
    if program.contains('/') {
        return Some(PathBuf::from(program)).filter(|p| runs(p));
    }
    let path = var("PATH")?;
    path.split(':').filter(|d| !d.is_empty()).map(|d| Path::new(d).join(program)).find(|p| runs(p))
}

/// Runs a program to its end with this input. One that takes longer than `limit` is ended
pub fn run(command: &mut Command, input: Option<&[u8]>, limit: Duration) -> io::Result<Output> {
    let named = |e: io::Error, c: &Command| io::Error::new(e.kind(), format!("{e}: {}", c.get_program().to_string_lossy()));
    let mut child = command
        .stdin(if input.is_some() { Stdio::piped() } else { Stdio::null() })
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .map_err(|e| named(e, command))?;
    let pid = rustix::process::Pid::from_child(&child);
    let (done, ended) = mpsc::channel::<()>();
    std::thread::scope(|scope| {
        // Nobody has waited for the child yet while this runs, so the number is still its own
        let guard = scope.spawn(move || {
            let late = ended.recv_timeout(limit) == Err(mpsc::RecvTimeoutError::Timeout);
            if late {
                let _ = rustix::process::kill_process(pid, rustix::process::Signal::KILL);
            }
            late
        });
        if let (Some(mut pipe), Some(data)) = (child.stdin.take(), input) {
            scope.spawn(move || pipe.write_all(data));
        }
        let mut errors = child.stderr.take().expect("piped");
        let said = scope.spawn(move || {
            let mut out = Vec::new();
            let _ = errors.read_to_end(&mut out);
            out
        });
        let mut stdout = Vec::new();
        child.stdout.take().expect("piped").read_to_end(&mut stdout)?;
        let stderr = said.join().unwrap_or_default();
        drop(done);
        let late = guard.join().unwrap_or(false);
        let status = child.wait()?;
        if late {
            return Err(io::Error::new(io::ErrorKind::TimedOut, format!("no answer: {}", command.get_program().to_string_lossy())));
        }
        Ok(Output { status, stdout, stderr })
    })
}
