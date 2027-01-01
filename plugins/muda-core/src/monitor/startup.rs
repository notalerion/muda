// SPDX-License-Identifier: GPL-3.0-or-later
//! Startup apps: the autostart folders every desktop uses.

use crate::{desktop, util};
use serde::Serialize;
use std::collections::{HashMap, HashSet};
use std::error::Error;
use std::fs;
use std::path::PathBuf;

#[derive(Serialize)]
pub struct App {
    id: String,
    name: String,
    icon: String,
    comment: String,
    command: String,
    own: bool,
    on: bool,
    cost: String,
}

fn newest_costs() -> HashMap<String, String> {
    let kept: serde_json::Value = serde_json::from_str(&util::read(util::state_home().join("muda/care/starts.json"))).unwrap_or_default();
    let starts = kept["starts"].as_array().into_iter().flatten();
    starts.filter_map(|s| s["programs"].as_object()).flatten().filter_map(|(id, cost)| Some((id.clone(), cost.as_str()?.to_owned()))).collect()
}

fn folders() -> (PathBuf, Vec<PathBuf>) {
    (
        util::xdg("XDG_CONFIG_HOME", ".config").join("autostart"),
        util::folders("XDG_CONFIG_DIRS", "/etc/xdg").iter().map(|p| p.join("autostart")).collect(),
    )
}

pub fn list() -> Vec<App> {
    let (own, shared) = folders();
    let names = |list: &str, end: char| -> HashSet<String> { list.split(end).filter(|d| !d.is_empty()).map(str::to_lowercase).collect() };
    let here = names(&util::var("XDG_CURRENT_DESKTOP").unwrap_or_default(), ':');
    let mut found: Vec<(String, HashMap<String, String>, bool)> = vec![];
    for (i, folder) in std::iter::once(&own).chain(&shared).enumerate() {
        for path in util::sorted(folder) {
            let name = path.file_name().unwrap_or_default().to_string_lossy().into_owned();
            if !name.ends_with(".desktop") {
                continue;
            }
            let said = desktop::entry(&path).unwrap_or_default();
            // The user's file wins; ours holds only the switch, so take the texts from the original
            if let Some((_, keys, own)) = found.iter_mut().find(|(n, ..)| *n == name) {
                for (key, value) in said {
                    keys.entry(key).or_insert(value);
                }
                *own = false;
            } else {
                found.push((name, said, i == 0));
            }
        }
    }
    let mut costs = newest_costs();
    let mut out: Vec<App> = found
        .into_iter()
        .filter_map(|(id, keys, own)| {
            let text = |key: &str| keys.get(key).cloned().unwrap_or_default();
            let (only, never) = (names(&text("OnlyShowIn"), ';'), names(&text("NotShowIn"), ';'));
            if !only.is_empty() && only.is_disjoint(&here) || !never.is_disjoint(&here) || text("Exec").is_empty() {
                return None;
            }
            let on = text("Hidden").to_lowercase() != "true" && text("X-GNOME-Autostart-enabled").to_lowercase() != "false";
            let part_of_system = !own && text("NoDisplay").to_lowercase() == "true";
            if part_of_system && on {
                return None;
            }
            Some(App {
                name: keys.get("Name").cloned().unwrap_or_else(|| id.strip_suffix(".desktop").unwrap_or(&id).to_owned()),
                icon: text("Icon"),
                comment: text("Comment"),
                command: text("Exec"),
                own,
                on,
                cost: costs.remove(&id).unwrap_or_default(),
                id,
            })
        })
        .collect();
    out.sort_by_cached_key(|a| a.name.to_lowercase());
    out
}

fn is_switch(line: &[u8]) -> bool {
    [&b"Hidden"[..], b"X-GNOME-Autostart-enabled"].iter().any(|k| line.strip_prefix(*k).is_some_and(|rest| rest.trim_ascii_start().starts_with(b"=")))
}

/// Only a switch in the user's own folder; the program's file in /etc is never touched
pub fn set(name: &str, on: bool) -> Result<(), Box<dyn Error>> {
    if name.contains('/') || !name.ends_with(".desktop") {
        return Err("not a startup entry".into());
    }
    let (own, shared) = folders();
    let path = own.join(name);
    let mut text: Vec<u8> = vec![];
    let target;
    if path.is_file() {
        // An error ends it here: a file that cannot be read must not be written back empty
        let old = fs::read(&path)?;
        // A file that we made only to switch it off goes away again
        if on && old.windows(19).any(|w| w == b"X-Muda-Startup=true") {
            return Ok(fs::remove_file(&path)?);
        }
        let switch: &[u8] = if on { b"Hidden=false\n" } else { b"Hidden=true\n" };
        let (mut inside, mut done) = (false, false);
        for line in old.strip_suffix(b"\n").unwrap_or(&old).split(|&b| b == b'\n') {
            let line = line.strip_suffix(b"\r").unwrap_or(line);
            if line.starts_with(b"[") {
                if inside && !done {
                    text.extend(switch);
                    done = true;
                }
                inside = line.trim_ascii() == b"[Desktop Entry]";
            }
            if inside && is_switch(line) {
                continue;
            }
            text.extend(line);
            text.push(b'\n');
        }
        if inside && !done {
            text.extend(switch);
        }
        target = path.canonicalize()?; // keep a link a link
    } else if shared.iter().any(|f| f.join(name).is_file()) {
        if on {
            return Ok(());
        }
        text.extend(b"[Desktop Entry]\nType=Application\nHidden=true\nX-Muda-Startup=true\n");
        target = path;
    } else {
        return Err("this startup entry is gone".into());
    }
    fs::create_dir_all(target.parent().ok_or("not a startup entry")?)?;
    Ok(util::replace(&target, &text, 0o666)?)
}
