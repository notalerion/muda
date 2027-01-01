// SPDX-License-Identifier: GPL-3.0-or-later
//! Files of parts and keys, as .desktop files and mimeapps.list are.

use crate::util;
use std::collections::HashMap;
use std::path::{Path, PathBuf};

/// The keys of one part. Of two lines with the same key the last counts, as for GLib
pub fn section(text: &str, name: &str) -> HashMap<String, String> {
    let mut inside = false;
    let mut out = HashMap::new();
    for line in text.lines().map(str::trim) {
        if let Some(head) = line.strip_prefix('[') {
            inside = head.strip_suffix(']') == Some(name);
        } else if let Some((key, value)) = line.split_once('=').filter(|_| inside && !line.starts_with('#')) {
            out.insert(key.trim_end().to_owned(), value.trim_start().to_owned());
        }
    }
    out
}

pub fn entry(file: &Path) -> Option<HashMap<String, String>> {
    Some(section(&util::read(file), "Desktop Entry")).filter(|keys| !keys.is_empty())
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
