// SPDX-License-Identifier: GPL-3.0-or-later
//! Direct link to Hyprland: the windows, and whether the Task Manager is seen at all.

use crate::util;
use serde_json::Value;
use std::collections::HashSet;
use std::io::{Read, Write};
use std::os::unix::net::UnixStream;
use std::path::PathBuf;
use std::time::Duration;

const SEEN_EVENTS: [&str; 13] = [
    "openwindow>>", "closewindow>>", "movewindow>>", "movewindowv2>>", "workspace>>", "workspacev2>>", "activespecial>>", "activespecialv2>>",
    "focusedmon>>", "focusedmonv2>>", "monitoradded>>", "monitorremoved>>", "pin>>",
];
const TITLE_EVENTS: [&str; 2] = ["windowtitle>>", "windowtitlev2>>"];
const LIMIT: Option<Duration> = Some(Duration::from_millis(500));

pub struct Window {
    pub pid: i32,
    pub class: String,
    pub title: String,
}

pub struct Hypr {
    commands: Option<PathBuf>,
    events: Option<UnixStream>,
    rest: Vec<u8>,
    dirty: bool,
    clients: Vec<Window>,
    pub seen: bool,
}

impl Hypr {
    pub fn new() -> Hypr {
        let base = util::var("XDG_RUNTIME_DIR").zip(util::var("HYPRLAND_INSTANCE_SIGNATURE")).map(|(run, name)| PathBuf::from(run).join("hypr").join(name));
        let events = base.as_ref().and_then(|b| UnixStream::connect(b.join(".socket2.sock")).ok());
        if let Some(events) = &events {
            let _ = events.set_nonblocking(true);
        }
        let commands = base.map(|b| b.join(".socket.sock")).filter(|p| p.exists());
        let mut hypr = Hypr { commands, events, rest: vec![], dirty: true, clients: vec![], seen: true };
        hypr.refresh();
        hypr
    }

    pub fn events(&self) -> Option<&UnixStream> {
        self.events.as_ref()
    }

    fn query(&self, question: &str) -> Option<Value> {
        let mut socket = UnixStream::connect(self.commands.as_ref()?).ok()?;
        socket.set_read_timeout(LIMIT).ok()?;
        socket.set_write_timeout(LIMIT).ok()?;
        socket.write_all(question.as_bytes()).ok()?;
        let mut answer = Vec::new();
        socket.read_to_end(&mut answer).ok()?;
        serde_json::from_str(&util::text(answer)).ok()
    }

    pub fn refresh(&mut self) {
        if self.commands.is_none() {
            self.dirty = false;
            return;
        }
        let Some(Value::Array(found)) = self.query("j/clients") else { return };
        let text = |w: &Value, name: &str| w[name].as_str().unwrap_or("").to_owned();
        self.clients = found.iter().map(|w| Window { pid: w["pid"].as_i64().unwrap_or(0) as i32, class: text(w, "class"), title: text(w, "title") }).collect();
        let window = i64::from(std::os::unix::process::parent_id());
        let mine: Vec<&Value> = found.iter().filter(|w| w["pid"] == window || w["class"] == "muda-task-manager").collect();
        if !mine.is_empty() {
            let (mut places, mut special) = (HashSet::new(), HashSet::new());
            if let Some(Value::Array(monitors)) = self.query("j/monitors") {
                for m in monitors.iter().filter(|m| m["disabled"] != true) {
                    places.extend(m["activeWorkspace"]["id"].as_i64());
                    special.extend(m["specialWorkspace"]["name"].as_str().filter(|n| !n.is_empty()).map(str::to_owned));
                }
            }
            self.seen = mine.iter().any(|w| {
                if w["mapped"] == false || w["hidden"] == true || w["visible"] == false {
                    return false;
                }
                let name = w["workspace"]["name"].as_str().unwrap_or("");
                if name == "special:minimized" {
                    return false;
                }
                if w["pinned"] == true {
                    return true;
                }
                if name.starts_with("special:") {
                    return special.contains(name);
                }
                places.is_empty() || w["workspace"]["id"].as_i64().is_some_and(|id| places.contains(&id))
            });
        }
        self.dirty = false;
    }

    pub fn windows(&mut self) -> &[Window] {
        if self.dirty || self.events.is_none() {
            self.refresh();
        }
        &self.clients
    }

    /// True when the window has just come into sight
    pub fn on_readable(&mut self) -> bool {
        let Some(events) = &mut self.events else { return false };
        let mut data = [0u8; 65536];
        match events.read(&mut data) {
            Err(e) if matches!(e.kind(), std::io::ErrorKind::WouldBlock | std::io::ErrorKind::Interrupted) => return false,
            Ok(0) | Err(_) => {
                self.events = None;
                return false;
            }
            Ok(many) => self.rest.extend_from_slice(&data[..many]),
        }
        let Some(end) = self.rest.iter().rposition(|&b| b == b'\n') else { return false };
        let lines: Vec<u8> = self.rest.drain(..=end).collect();
        let before = self.seen;
        let any = |names: &[&str]| lines.split(|&b| b == b'\n').any(|l| names.iter().any(|n| l.starts_with(n.as_bytes())));
        if any(&SEEN_EVENTS) {
            self.refresh();
            // Hyprland tells of a new window before it lists it: the next look asks again, else the Task
            // Manager itself would stay a background process until another window comes
            self.dirty = true;
        } else if any(&TITLE_EVENTS) {
            self.dirty = true;
        }
        !before && self.seen
    }
}
