// SPDX-License-Identifier: GPL-3.0-or-later
//! .desktop files, read as strictly as Python's configparser does it: one with a broken line does not count.

use std::collections::HashMap;
use std::path::{Path, PathBuf};

/// The keys of [Desktop Entry]. None: no such part, or a line that is none
pub fn entry(text: &str, delimiters: &[char], comments: &[char]) -> Option<HashMap<String, String>> {
    let text = if text.contains('\r') { text.replace("\r\n", "\n").replace('\r', "\n") } else { text.to_owned() };
    let mut found: Option<HashMap<String, String>> = None;
    let (mut any, mut inside) = (false, false);
    let mut last: Option<String> = None; // the key that a deeper line goes on with
    let mut depth = 0;
    for line in text.lines() {
        let value = line.trim();
        if value.is_empty() || value.starts_with(comments) {
            // An empty line is part of a long value
            if value.is_empty() && inside {
                if let Some(old) = last.as_ref().and_then(|k| found.as_mut()?.get_mut(k)) {
                    old.push('\n');
                }
            }
            continue;
        }
        let deep = line.chars().take_while(|c| c.is_whitespace()).count();
        if any && last.is_some() && deep > depth {
            if inside {
                if let Some(old) = last.as_ref().and_then(|k| found.as_mut()?.get_mut(k)) {
                    old.push('\n');
                    old.push_str(value);
                }
            }
            continue;
        }
        depth = deep;
        if let Some(name) = value.strip_prefix('[').and_then(|v| v.rfind(']').map(|end| &v[..end])).filter(|n| !n.is_empty()) {
            any = true;
            inside = name == "Desktop Entry";
            if inside && found.is_none() {
                found = Some(HashMap::new());
            }
            last = None;
            continue;
        }
        if !any {
            return None;
        }
        let at = value.find(delimiters).filter(|&at| at > 0)?;
        let key = value[..at].trim_end();
        if key.is_empty() {
            return None;
        }
        if inside {
            found.as_mut()?.insert(key.to_owned(), value[at + 1..].trim().to_owned());
        }
        last = Some(key.to_owned());
    }
    let mut found = found?;
    for value in found.values_mut() {
        value.truncate(value.trim_end().len());
    }
    Some(found)
}

/// All .desktop files under a folder, sorted; links to folders are not followed
pub fn files(folder: &Path) -> Vec<PathBuf> {
    fn look(folder: &Path, out: &mut Vec<PathBuf>) {
        for item in std::fs::read_dir(folder).into_iter().flatten().flatten() {
            let path = item.path();
            if item.file_name().to_string_lossy().ends_with(".desktop") {
                out.push(path.clone());
            }
            if item.file_type().is_ok_and(|t| t.is_dir()) {
                look(&path, out);
            }
        }
    }
    let mut out = Vec::new();
    look(folder, &mut out);
    out.sort();
    out
}

/// The desktop id with its extension: applications/kde/x.desktop is kde-x.desktop
pub fn ident(file: &Path, folder: &Path) -> String {
    file.strip_prefix(folder).unwrap_or(file).to_string_lossy().replace('/', "-")
}
