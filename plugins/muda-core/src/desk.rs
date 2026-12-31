// SPDX-License-Identifier: GPL-3.0-or-later
//! What lies on the desktop. Only reads: what makes, moves or opens files is tools/desktop-files.
//!
//!   muda-core desktop-files      { ok, desktopDir, exists, disabled, trashCount, undo, trashInfo, templates, canShare, entries, layout }
//!
//! XDG_DESKTOP_DIR="$HOME" means no desktop folder: then there is only the Recycle Bin. A shortcut is shown with its own name
//! and picture only when it may be started; else under the name of its file, so that it cannot pass for something else.
//!
//! From: tools/desktop-files, its `list`, 155 ms of Python at every start

use crate::util;
use serde_json::{json, Map, Value};
use std::collections::HashMap;
use std::ffi::OsStr;
use std::fs;
use std::io::Read;
use std::os::unix::fs::{MetadataExt, OpenOptionsExt};
use std::path::{Component, Path, PathBuf};
use std::process::ExitCode;

const LIMIT: u64 = 65536;
const PICTURES: [(&str, &str, &str); 4] =
    [("image/", "image-x-generic", "image"), ("audio/", "audio-x-generic", "music-note-2"), ("video/", "video-x-generic", "video"), ("text/", "text-x-generic", "news")];
const KNOWN: [(&[&str], &str, &str); 6] = [
    (&["png", "jpg", "jpeg", "webp", "gif", "bmp", "svg", "avif"], "image-x-generic", "image"),
    (&["pdf"], "application-pdf", "news"),
    (&["mp3", "flac", "ogg", "wav", "opus", "m4a"], "audio-x-generic", "music-note-2"),
    (&["mp4", "mkv", "webm", "avi", "mov"], "video-x-generic", "video"),
    (&["zip", "tar", "gz", "xz", "zst", "7z", "rar", "bz2"], "package-x-generic", "library"),
    (
        &["txt", "md", "log", "json", "yaml", "yml", "toml", "ini", "cfg", "csv", "py", "qml", "js", "ts", "sh", "lua", "c", "h", "cpp", "rs"],
        "text-x-generic",
        "news",
    ),
];

struct Folders {
    home: PathBuf,
    config: PathBuf,
    data: PathBuf,
}

/// The shell may run with folders of its own (MUDA_APP_ENV has the user's); wastebasket and desktop are the user's
fn folders() -> Folders {
    let theirs: Map<String, Value> = util::var("MUDA_APP_ENV").and_then(|t| serde_json::from_str(&t).ok()).unwrap_or_default();
    let of = |name: &str, usual: &str| match theirs.get(name) {
        Some(said) => said.as_str().filter(|s| !s.is_empty()).map_or_else(|| util::home().join(usual), PathBuf::from),
        None => util::xdg(name, usual),
    };
    Folders { home: without_dots(&util::home()), config: of("XDG_CONFIG_HOME", ".config"), data: of("XDG_DATA_HOME", ".local/share") }
}

fn without_dots(path: &Path) -> PathBuf {
    let mut out = PathBuf::new();
    for part in path.components() {
        match part {
            Component::CurDir => {}
            Component::ParentDir => {
                out.pop();
            }
            _ => out.push(part),
        }
    }
    out
}

fn same(one: &Path, other: &Path) -> bool {
    let real = |p: &Path| p.canonicalize().unwrap_or_else(|_| p.to_owned());
    real(one) == real(other)
}

/// A line of user-dirs.dirs, still with $HOME
fn user_dir(text: &str, key: &str) -> Option<String> {
    let value = text.lines().find_map(|line| line.trim().strip_prefix(key)?.strip_prefix("=\"")?.strip_suffix('"').map(str::to_owned));
    value.map(|v| v.trim().to_owned()).filter(|v| !v.is_empty() && !v.contains('"'))
}

fn desktop(of: &Folders, dirs: &str) -> Option<PathBuf> {
    if let Some(own) = util::var("MUDA_DESKTOP_DIR") {
        return Some(without_dots(Path::new(own.trim())));
    }
    let Some(said) = user_dir(dirs, "XDG_DESKTOP_DIR") else { return Some(of.home.join("Desktop")) };
    let path = match said.strip_prefix("$HOME/") {
        Some("") => return None,
        Some(rest) => of.home.join(rest),
        None if said.starts_with('/') => PathBuf::from(&said),
        None => return None,
    };
    Some(without_dots(&path)).filter(|p| !same(p, &of.home))
}

fn templates(of: &Folders, dirs: &str) -> Vec<String> {
    let folder = match user_dir(dirs, "XDG_TEMPLATES_DIR") {
        Some(said) if said.starts_with("$HOME/") => of.home.join(&said[6..]),
        Some(said) if said.starts_with('/') => PathBuf::from(said),
        _ => of.home.join("Templates"),
    };
    if same(&folder, &of.home) {
        return vec![];
    }
    let files = fs::read_dir(folder).into_iter().flatten().flatten().filter(|e| e.file_type().is_ok_and(|t| t.is_file()));
    let mut names: Vec<String> = files.map(|e| e.file_name().to_string_lossy().into_owned()).filter(|n| !n.starts_with('.')).collect();
    names.sort_by_key(|n| n.to_lowercase());
    names.truncate(20);
    names
}

fn forbidden(c: char) -> bool {
    matches!(c, '\0'..='\x08' | '\x0b'..='\x1f' | '\x7f' | '\u{85}' | '\u{2028}'..='\u{2029}' | '\u{202a}'..='\u{202e}' | '\u{2066}'..='\u{2069}')
}

#[derive(Default)]
struct Shortcut {
    name: String,
    icon: String,
    link: bool,
}

/// None for one that tools/desktop-files would refuse to open
fn shortcut(path: &Path) -> Option<Shortcut> {
    if !path.symlink_metadata().ok()?.is_file() {
        return None;
    }
    let file = fs::OpenOptions::new().read(true).custom_flags(libc::O_NONBLOCK | libc::O_NOFOLLOW).open(path).ok()?;
    if !file.metadata().ok()?.is_file() {
        return None;
    }
    let mut bytes = Vec::new();
    file.take(LIMIT + 1).read_to_end(&mut bytes).ok()?;
    let text = String::from_utf8(bytes).ok().filter(|t| t.len() as u64 <= LIMIT && !t.contains(forbidden))?;
    let blank = [' ', '\t'];
    let (mut out, mut inside, mut once) = (Shortcut::default(), false, vec![]);
    for line in text.split('\n').map(|l| l.trim_matches(blank)).filter(|l| !l.is_empty() && !l.starts_with('#')) {
        if line.starts_with('[') && line.ends_with(']') {
            inside = line == "[Desktop Entry]";
            continue;
        }
        let Some((key, value)) = line.split_once('=').filter(|_| inside) else { continue };
        let (key, value) = (key.trim_matches(blank), value.trim_matches(blank));
        match key {
            "Name" if out.name.is_empty() => out.name = value.to_owned(),
            "Icon" if out.icon.is_empty() => out.icon = value.to_owned(),
            "Exec" | "Type" | "URL" | "Path" | "DBusActivatable" => {
                if once.contains(&key) {
                    return None;
                }
                once.push(key);
                out.link |= key == "Type" && value == "Link";
            }
            _ => {}
        }
    }
    Some(out)
}

fn system_application(path: &Path) -> Option<PathBuf> {
    if !path.is_symlink() || path.extension() != Some(OsStr::new("desktop")) {
        return None;
    }
    let real = path.canonicalize().ok()?;
    let there = ["/usr/share/applications/", "/usr/local/share/applications/"].iter().any(|d| real.starts_with(d));
    let meta = real.metadata().ok()?;
    (there && meta.is_file() && meta.uid() == 0 && meta.mode() & 0o022 == 0).then_some(real)
}

fn kind_by_ending() -> HashMap<String, String> {
    let mut out = HashMap::new();
    for line in util::read("/usr/share/mime/globs2").lines() {
        let mut parts = line.split(':').skip(1);
        if let (Some(kind), Some(end)) = (parts.next(), parts.next().and_then(|p| p.strip_prefix("*."))) {
            out.entry(end.to_lowercase()).or_insert_with(|| kind.to_owned());
        }
    }
    out
}

fn picture(ext: &str, folder: bool, runs: bool, all: &mut Option<HashMap<String, String>>) -> (&'static str, &'static str) {
    if folder {
        return ("folder", "folder");
    }
    if let Some((_, icon, glyph)) = KNOWN.iter().find(|k| k.0.contains(&ext)) {
        return (icon, glyph);
    }
    let kind = if ext.is_empty() { None } else { all.get_or_insert_with(kind_by_ending).get(ext) };
    if let Some((_, icon, glyph)) = kind.and_then(|kind| PICTURES.iter().find(|p| kind.starts_with(p.0))) {
        return (icon, glyph);
    }
    if runs { ("application-x-executable", "app-generic") } else { ("text-x-generic", "news") }
}

fn entry(path: &Path, name: &str, all: &mut Option<HashMap<String, String>>) -> Option<Value> {
    let itself = path.symlink_metadata().ok()?;
    let target = path.metadata(); // fails for a link that leads nowhere
    let folder = target.as_ref().is_ok_and(|m| m.is_dir());
    let whole = target.is_ok() && itself.is_file();
    let meta = target.as_ref().unwrap_or(&itself);
    let mut runs = !folder && meta.mode() & 0o111 != 0;
    let (base, ext) = name.rfind('.').filter(|&at| !folder && at > 0).map_or((name, ""), |at| name.split_at(at));
    let low = ext.trim_start_matches('.').to_lowercase();
    let (icon, mut glyph) = picture(&low, folder, runs, all);
    let (mut icon, mut shown) = (icon.to_owned(), name.to_owned());
    let of_system = system_application(path);
    runs |= of_system.is_some();
    let is_shortcut = of_system.is_some() || whole && name.ends_with(".desktop");
    if is_shortcut {
        let said = shortcut(of_system.as_deref().unwrap_or(path)).unwrap_or_default();
        if said.link {
            (shown, icon) = (base.to_owned(), "text-html".to_owned());
        }
        if runs {
            shown = if said.name.is_empty() { base.to_owned() } else { said.name };
            if !said.icon.is_empty() {
                icon = said.icon;
            }
        }
        glyph = "app-generic";
    }
    let group = match (folder, is_shortcut) {
        (true, _) => "1-folder".to_owned(),
        (_, true) => "2-shortcut".to_owned(),
        _ => format!("3-{}", if low.is_empty() { "file" } else { &low }),
    };
    Some(json!({
        "id": name, "path": path.to_string_lossy(), "name": name, "displayName": shown, "baseName": base, "ext": ext,
        "isDir": folder, "isRecycleBin": false, "isShortcut": is_shortcut || itself.is_symlink(), "trustedShortcut": is_shortcut && runs,
        "size": meta.size(), "mtime": meta.mtime(), "typeGroup": group, "iconName": icon, "fallbackGlyph": glyph,
    }))
}

fn entries(folder: &Path) -> std::io::Result<Vec<Value>> {
    let real = folder.canonicalize()?;
    let mut all = None;
    let mut out = vec![];
    for item in fs::read_dir(&real)? {
        let name = item?.file_name();
        let shown = name.to_string_lossy();
        if !shown.starts_with('.') {
            out.extend(entry(&real.join(&name), &shown, &mut all));
        }
    }
    Ok(out)
}

pub fn main() -> ExitCode {
    let of = folders();
    let trash = of.data.join("Trash");
    let count = fs::read_dir(trash.join("files")).map_or(0, |d| d.flatten().count());
    let state = util::var("MUDA_DESKTOP_STATE_FILE").map_or_else(|| util::state_home().join("muda/desktop-layout.json"), PathBuf::from);
    // As tools/desktop-files wrote it, value by value; files.qml takes only what it knows
    let layout: Map<String, Value> = serde_json::from_str(&util::read(&state)).unwrap_or_default();
    let undo: Vec<Value> = serde_json::from_str(&util::read(state.with_file_name("desktop-undo.json"))).unwrap_or_default();
    let undo = undo.iter().rfind(|a| a["steps"].as_array().is_some_and(|s| !s.is_empty())).and_then(|a| a["op"].as_str()).unwrap_or("");
    let dirs = util::read(of.config.join("user-dirs.dirs"));
    let folder = desktop(&of, &dirs);
    let exists = folder.as_ref().is_some_and(|f| f.is_dir());
    let mut all = vec![json!({
        "id": "__recycle_bin__", "path": "trash:///", "name": "Recycle Bin", "displayName": "Recycle Bin", "baseName": "Recycle Bin", "ext": "",
        "isDir": true, "isRecycleBin": true, "isShortcut": false, "trustedShortcut": false, "size": count, "mtime": 0, "typeGroup": "0-system",
        "iconName": if count > 0 { "user-trash-full" } else { "user-trash" }, "fallbackGlyph": "dismiss",
    })];
    let mut error = None;
    if let Some(folder) = folder.as_ref().filter(|_| exists) {
        match entries(folder) {
            Ok(found) => all.extend(found),
            Err(e) => error = Some(e.to_string()),
        }
    }
    let can_share = ["kdeconnect-handler", "bluedevil-sendfile"].iter().any(|p| util::which(p).is_some());
    let mut said = json!({
        "ok": error.is_none(), "desktopDir": folder.as_ref().map_or("".into(), |f| f.to_string_lossy()), "exists": exists, "disabled": folder.is_none(),
        "trashCount": count, "undo": undo, "trashInfo": trash.join("info"), "templates": templates(&of, &dirs),
        "canShare": can_share, "entries": all, "layout": layout,
    });
    if let Some(e) = &error {
        said["error"] = json!(e);
    }
    println!("{said}");
    if error.is_none() { ExitCode::SUCCESS } else { ExitCode::FAILURE }
}
