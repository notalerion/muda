// SPDX-License-Identifier: GPL-3.0-or-later
//! Icons and window names of every installed application, for services/AppIcons.qml.
//!
//! Reads the icon themes and the .desktop files from disk, because Qt looks only in the theme it
//! started with and does not know the icons that other themes, flatpak or pixmaps have.
//!
//!   muda-core app-icons OUT [--theme NAME] [--style NAME --roles JSON] [--mode dark|light] [--generic FILE]
//!                                       writes OUT (JSON) and prints "changed" or "same"
//!
//! OUT: {"theme", "style", "classes": {lower-case window class: file}, "icons": {lower-case name: file},
//!       "apps": {lower-case key: icon file}, "ids": {lower-case window class: desktop id}, "generic": file}
//! "classes" is the answer for every place, title bars too (hypr/hyprland/icons.lua): class -> role of
//! the style (--roles, from modules/apps/styles) -> picture of the style, else the app's own.
//! Keys of apps and ids: desktop id, its last part, StartupWMClass, program, name.
//! icons.lua searches the text of OUT, so its spaces matter: "key": "value".

use crate::{desktop, util};
use serde::Serialize;
use serde_json::Value;
use std::collections::{BTreeMap, BTreeSet, HashMap, HashSet};
use std::error::Error;
use std::fs;
use std::io::{self, Read, Seek, SeekFrom, Write};
use std::os::unix::fs::{MetadataExt, OpenOptionsExt};
use std::path::{Path, PathBuf};
use std::process::{Command, ExitCode};
use std::time::Duration;

const KINDS: [&str; 4] = [".svg", ".svgz", ".png", ".xpm"];
// After the theme of the style and its parents. What KDE and GNOME fall back on comes first
const FALLBACKS: [&str; 5] = ["breeze", "Papirus", "Adwaita", "AdwaitaLegacy", "hicolor"];
// Style in which programs keep their own picture
const OFFICIAL: &str = "windows";
// Programs that start something else and say nothing about the app; after the first ones the program follows
const BEFORE: [&str; 7] = ["env", "sudo", "pkexec", "nice", "prime-run", "gamemoderun", "mangohud"];
const WRAPPERS: [&str; 18] = [
    "sh", "bash", "zsh", "python", "python3", "java", "flatpak", "snap", "wine", "wine64", "gtk-launch", "xdg-open", "electron", "node",
    "bwrap", "kitty", "konsole", "xterm",
];

type Entry = HashMap<String, String>;
type Files = HashMap<String, String>;

fn data_dirs() -> Vec<PathBuf> {
    let home = util::data_home();
    let system = util::var("XDG_DATA_DIRS").unwrap_or_else(|| "/usr/local/share:/usr/share".into());
    let mut out: Vec<PathBuf> = vec![];
    let extra = [home.join("flatpak/exports/share"), "/var/lib/flatpak/exports/share".into(), "/var/lib/snapd/desktop".into()];
    for path in std::iter::once(home).chain(extra).chain(system.split(':').filter(|d| !d.is_empty()).map(PathBuf::from)) {
        if !out.contains(&path) && path.is_dir() {
            out.push(path);
        }
    }
    out
}

fn icon_roots() -> Vec<PathBuf> {
    let private = util::data_home().join("muda/private/windows-icons");
    let mut roots = vec![private.join("icons"), private, util::home().join(".icons")];
    roots.extend(data_dirs().iter().map(|d| d.join("icons")));
    roots.retain(|r| r.is_dir());
    roots
}

fn parents(theme: &str, roots: &[PathBuf]) -> Vec<String> {
    let Some(text) = roots.iter().find_map(|r| fs::read(r.join(theme).join("index.theme")).ok()) else { return vec![] };
    let text = util::text(text);
    let found = text.lines().find_map(|l| l.strip_prefix("Inherits")?.trim_start().strip_prefix('='));
    found.map_or(vec![], |l| l.split(',').map(str::trim).filter(|p| !p.is_empty()).map(str::to_owned).collect())
}

/// The theme, its parents, then the usual ones. hicolor stays last, whoever inherits it.
fn chain(theme: &str, roots: &[PathBuf]) -> Vec<String> {
    fn add(name: &str, roots: &[PathBuf], out: &mut Vec<String>) {
        if !name.is_empty() && !out.iter().any(|o| o == name) {
            out.push(name.into());
            for parent in parents(name, roots) {
                add(&parent, roots, out);
            }
        }
    }
    let mut out = vec![];
    for name in std::iter::once(theme).chain(FALLBACKS) {
        add(name, roots, &mut out);
    }
    out.retain(|n| n != "hicolor");
    out.push("hicolor".into());
    out
}

/// The size a folder of a theme is for: the last number that stands alone, 48 in "apps/48x48@2x"
fn size_of(folder: &str) -> i64 {
    if folder.contains("symbolic") {
        return 1;
    }
    if folder.contains("scalable") {
        return 128;
    }
    let word = |b: Option<&u8>| b.is_some_and(|b| b.is_ascii_alphanumeric() || *b == b'_' || *b >= 0x80);
    let b = folder.as_bytes();
    let digits = |from: usize| b[from..].iter().take_while(|c| c.is_ascii_digit()).count();
    let (mut size, mut i) = (32, 0);
    while i < b.len() {
        let many = digits(i);
        if many == 0 {
            i += 1;
            continue;
        }
        let mut end = i + many;
        if many <= 4 && (i == 0 || !word(b.get(i - 1)) && b[i - 1] != b'@') {
            if b.get(end) == Some(&b'x') && digits(end + 1) > 0 {
                let after = end + 1 + digits(end + 1);
                if !word(b.get(after)) {
                    end = after;
                }
            }
            if !word(b.get(end)) {
                size = folder[i..i + many].parse().unwrap_or(32);
            }
        }
        i = end;
    }
    if size <= 256 {
        size
    } else {
        100
    }
}

/// Name and kind of a picture file
fn picture(name: &str) -> Option<(&str, &str)> {
    let at = name.rfind('.').filter(|&at| at > 0)?;
    KINDS.contains(&&name[at..]).then(|| name.split_at(at))
}

/// Best file of each icon: one of an application first, then the biggest up to 256.
fn scan_theme(name: &str, roots: &[PathBuf]) -> Files {
    struct Best {
        score: i64,
        path: String,
        link: bool,
    }
    fn look(folder: &str, inner: usize, seen: &mut HashSet<(u64, u64)>, best: &mut HashMap<String, Best>) {
        // Themes are full of links to other themes, and may link in a circle
        let Ok(meta) = fs::metadata(folder) else { return };
        if !seen.insert((meta.dev(), meta.ino())) {
            return;
        }
        let part = &folder[inner..];
        let score = size_of(part) + if part.contains("/apps") { 1000 } else { 0 } - if part.contains('@') { 500 } else { 0 };
        let mut inside = vec![];
        for item in fs::read_dir(folder).into_iter().flatten().flatten() {
            let name = item.file_name();
            let Some(name) = name.to_str() else { continue };
            let Ok(kind) = item.file_type() else { continue };
            let shown = picture(name);
            // A link with the name of a picture is one; whether it leads anywhere is asked at the end
            if kind.is_dir() || kind.is_symlink() && shown.is_none() && fs::metadata(item.path()).is_ok_and(|m| m.is_dir()) {
                inside.push(name.to_owned());
            } else if let Some((stem, _)) = shown {
                let key = stem.to_lowercase();
                if best.get(&key).is_none_or(|b| score > b.score) {
                    best.insert(key, Best { score, path: format!("{folder}/{name}"), link: kind.is_symlink() });
                }
            }
        }
        inside.sort(); // apps before its link apps@2x
        for name in inside {
            look(&format!("{folder}/{name}"), inner, seen, best);
        }
    }
    let (mut seen, mut best) = (HashSet::new(), HashMap::new());
    for root in roots {
        let base = root.join(name).to_string_lossy().into_owned();
        look(&base, base.len(), &mut seen, &mut best);
    }
    best.into_iter().filter(|(_, b)| !b.link || Path::new(&b.path).exists()).map(|(k, b)| (k, b.path)).collect()
}

fn desktop_entries(dirs: &[PathBuf]) -> Vec<(String, Entry)> {
    let (mut out, mut seen) = (vec![], HashSet::new());
    for base in dirs {
        let folder = base.join("applications");
        for path in desktop::files(&folder) {
            let ident = desktop::ident(&path, &folder);
            let ident = ident.strip_suffix(".desktop").unwrap_or(&ident).to_owned();
            if !seen.insert(ident.clone()) {
                continue;
            }
            if let Some(entry) = fs::read(&path).ok().and_then(|b| desktop::entry(&util::text(b), &['='], &['#'])) {
                out.push((ident, entry));
            }
        }
    }
    out
}

/// The words of a command as a shell sees them; None when a quote stays open
fn words(command: &str) -> Option<Vec<String>> {
    let (mut out, mut word) = (vec![], None::<String>);
    let mut chars = command.chars();
    while let Some(c) = chars.next() {
        match c {
            ' ' | '\t' | '\r' | '\n' => out.extend(word.take()),
            '\'' => {
                let word = word.get_or_insert_default();
                loop {
                    match chars.next()? {
                        '\'' => break,
                        c => word.push(c),
                    }
                }
            }
            '"' => {
                let word = word.get_or_insert_default();
                loop {
                    match chars.next()? {
                        '"' => break,
                        '\\' => {
                            let next = chars.next()?;
                            if next != '"' && next != '\\' {
                                word.push('\\');
                            }
                            word.push(next);
                        }
                        c => word.push(c),
                    }
                }
            }
            '\\' => word.get_or_insert_default().push(chars.next()?),
            c => word.get_or_insert_default().push(c),
        }
    }
    out.extend(word);
    Some(out)
}

fn base_name(path: &str) -> &str {
    path.rsplit('/').next().unwrap_or(path)
}

/// Options, VAR=value and programs like env: the program itself comes later
fn comes_before(word: &str) -> bool {
    word.contains('=') && !word.starts_with('/') || word.starts_with('-') || BEFORE.contains(&base_name(word).to_lowercase().as_str())
}

/// The program of an Exec line, or "" when it only starts another one.
fn program(command: &str) -> String {
    let words = words(command).unwrap_or_else(|| command.split_whitespace().map(str::to_owned).collect());
    let Some(word) = words.iter().find(|w| !comes_before(w)) else { return String::new() };
    let name = base_name(word);
    let low = name.to_lowercase();
    if WRAPPERS.contains(&low.as_str()) || word.starts_with('%') {
        return String::new();
    }
    let end = [".appimage", ".sh", ".exe", ".py"].iter().find(|e| low.ends_with(*e)).map_or(0, |e| e.len());
    name.get(..name.len() - end).unwrap_or(name).to_owned()
}

/// The file an Exec line starts.
fn program_file(command: &str) -> Option<PathBuf> {
    let word = words(command)?.into_iter().find(|w| !comes_before(w))?;
    if WRAPPERS.contains(&base_name(&word).to_lowercase().as_str()) {
        return None;
    }
    let found = util::which(&word)?;
    Some(found.canonicalize().unwrap_or(found))
}

/// `out` without its end: .svg, .png or .none (there is not one) comes behind it
fn with_end(out: &Path, end: &str) -> PathBuf {
    PathBuf::from(format!("{}.{end}", out.display()))
}

fn kept(out: &Path) -> Option<String> {
    ["png", "svg"].iter().map(|e| with_end(out, e)).find(|p| p.exists()).map(|p| p.to_string_lossy().into_owned())
}

fn keep(picture: &[u8], out: &Path) -> io::Result<bool> {
    let vector = picture[..picture.len().min(4000)].windows(4).any(|w| w == b"<svg");
    if !vector && !picture.starts_with(b"\x89PNG") {
        return Ok(false);
    }
    fs::write(with_end(out, if vector { "svg" } else { "png" }), picture)?;
    Ok(true)
}

/// A folder of our own that goes away again
struct Temp(PathBuf);

impl Drop for Temp {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}

/// Its own picture, read out of an AppImage. Nothing of it is run.
fn from_appimage(file: &Path, wanted: &[String], out: &Path) -> io::Result<bool> {
    let mut image = fs::File::open(file)?;
    let mut head = Vec::new();
    (&mut image).take(64).read_to_end(&mut head)?;
    let Some(seven) = util::which("7z").or_else(|| util::which("7zz")).filter(|_| head.get(8..10) == Some(b"AI")) else { return Ok(false) };
    if head.len() < 64 {
        return Ok(false);
    }
    let temp = Temp(with_end(out, &format!("{}.tmp", std::process::id())));
    fs::create_dir(&temp.0)?;
    let mut disk = file.to_owned();
    if head[10] == 2 {
        // Behind the program lies a squashfs
        let wide = head[4] == 2;
        let number = |at: usize, long: usize| head[at..at + long].iter().rev().fold(0u64, |n, b| n << 8 | u64::from(*b));
        let start = if wide { number(40, 8) } else { number(32, 4) };
        let at = if wide { 58 } else { 46 };
        image.seek(SeekFrom::Start(start.saturating_add(number(at, 2) * number(at + 2, 2))))?;
        disk = temp.0.join("disk");
        io::copy(&mut image, &mut fs::File::create(&disk)?)?;
    }
    let limit = Duration::from_secs(30);
    let listed = util::text(util::run(Command::new(&seven).args(["l", "-ba", "-slt"]).arg(&disk), None, limit)?.stdout);
    let mut best = (0, String::new());
    for block in listed.split("\n\n") {
        let field = |name: &str| block.lines().find_map(|l| l.strip_prefix(name)?.strip_prefix(" = ")).unwrap_or("");
        let path = field("Path");
        let name = base_name(path);
        let (stem, kind) = name.rfind('.').filter(|&at| at > 0).map_or((name, ""), |at| name.split_at(at));
        // A link is a few bytes
        if ![".png", ".svg"].contains(&kind.to_lowercase().as_str()) || field("Size").parse().unwrap_or(0) < 200 || !field("Symbolic Link").is_empty() {
            continue;
        }
        let named = wanted.contains(&stem.to_lowercase());
        let (icons, top) = (path.contains("/icons/"), !path.contains('/'));
        let folder = path.rsplit_once('/').map_or("", |(f, _)| f);
        let score = size_of(folder) + if named { 2000 } else { 0 } + if icons { 1000 } else { 0 } + if top { 500 } else { 0 };
        if (named || icons || top) && score > best.0 {
            best = (score, path.to_owned());
        }
    }
    if best.1.is_empty() {
        return Ok(false);
    }
    keep(&util::run(Command::new(&seven).args(["x", "-so"]).arg(&disk).arg(&best.1), None, limit)?.stdout, out)
}

/// A picture that lies beside the program, as those in /opt or in the home have.
fn from_folder(file: &Path, wanted: &[String], out: &Path) -> io::Result<bool> {
    let Some(beside) = file.parent() else { return Ok(false) };
    let inner = beside.file_name().is_some_and(|n| n == "bin" || n == "lib");
    let folder = if inner { beside.parent().unwrap_or(beside) } else { beside };
    let home = util::home();
    let shared = ["/", "/usr", "/usr/local", "/usr/bin", "/usr/lib"].iter().any(|p| folder == Path::new(p));
    if shared || folder == home || folder == home.join(".local") || folder == home.join(".local/share") {
        return Ok(false);
    }
    struct Look<'a> {
        wanted: &'a [String],
        best: (u64, PathBuf),
        seen: usize,
    }
    fn look(at: &mut Look, folder: &Path, depth: usize) -> io::Result<()> {
        let mut inside = vec![];
        for item in fs::read_dir(folder).into_iter().flatten().flatten() {
            let kind = item.file_type()?;
            let path = item.path();
            if kind.is_dir() {
                inside.push(path);
                continue;
            }
            if kind.is_symlink() && path.is_dir() {
                continue;
            }
            at.seen += 1;
            let name = item.file_name().to_string_lossy().to_lowercase();
            let Some((stem, kind)) = name.rfind('.').filter(|&at| at > 0).map(|at| name.split_at(at)) else { continue };
            let named = at.wanted.iter().any(|w| w == stem);
            if ![".png", ".svg"].contains(&kind) || !named && !["icon", "logo", "app", "appicon"].contains(&stem) {
                continue;
            }
            let score = path.metadata()?.len().min(200_000) + if named { 1_000_000 } else { 0 };
            if score > at.best.0 {
                at.best = (score, path);
            }
        }
        for path in inside {
            if at.seen > 5000 || depth >= 4 {
                break;
            }
            look(at, &path, depth + 1)?;
        }
        Ok(())
    }
    let mut at = Look { wanted, best: (0, PathBuf::new()), seen: 0 };
    look(&mut at, folder, 0)?;
    Ok(at.best.0 > 0 && keep(&fs::read(at.best.1)?, out)?)
}

/// The picture of a program that no theme has: some never install theirs. Looked for once for each version of the program.
fn rescue(ident: &str, entry: &Entry) -> String {
    let exec = entry.get("Exec").map_or("", String::as_str);
    let Some(file) = program_file(exec) else { return String::new() };
    let folder = util::xdg("XDG_CACHE_HOME", ".cache").join("muda/own-icons");
    let find = || -> io::Result<Option<String>> {
        let plain: String = ident.chars().map(|c| if c.is_ascii_alphanumeric() || c == '_' || c == '-' { c } else { '_' }).collect();
        let out = folder.join(format!("{plain}-{}", file.metadata()?.mtime()));
        let none = with_end(&out, "none");
        if let Some(hit) = kept(&out) {
            return Ok(Some(hit));
        }
        if none.exists() {
            return Ok(None);
        }
        fs::create_dir_all(&folder)?;
        let mut wanted = names_of(entry.get("Icon").map_or("", String::as_str));
        wanted.extend(names_of(ident));
        wanted.push(program(exec).to_lowercase());
        if from_appimage(&file, &wanted, &out)? || from_folder(&file, &wanted, &out)? {
            return Ok(kept(&out));
        }
        fs::write(none, "")?;
        Ok(None)
    };
    find().unwrap_or_else(|e| {
        eprintln!("{ident}: {e}");
        None
    }).unwrap_or_default()
}

/// The name as written, without extension, without folder, the last part of org.example.App.
fn names_of(icon: &str) -> Vec<String> {
    let low = icon.trim().to_lowercase();
    let bare = [".png", ".svg", ".svgz", ".xpm", ".ico"].iter().find_map(|e| low.strip_suffix(e)).unwrap_or(&low);
    let base = base_name(bare);
    let mut out: Vec<String> = vec![];
    for name in [&low, bare, base, &base.replace(' ', "-"), base.rsplit('.').next().unwrap_or(base)] {
        if !name.is_empty() && !out.iter().any(|o| o == name) {
            out.push(name.into());
        }
    }
    out
}

fn first_of<'a>(files: &'a Files, names: &[String]) -> Option<&'a String> {
    names.iter().find_map(|n| files.get(n))
}

type Table = BTreeMap<String, String>;

/// Window class, desktop id or role -> file, for the apps that have a role in this style.
fn by_role(roles: &Value, apps: &Table, ids: &Table, installed: &HashSet<String>, own: &Files, icons: &Files) -> Table {
    let mut out = Table::new();
    for (role, spec) in roles.as_object().into_iter().flatten() {
        let list = |name: &str| -> Vec<String> {
            let all = spec[name].as_array().into_iter().flatten().filter_map(Value::as_str);
            all.map(|s| s.trim().to_lowercase()).filter(|s| !s.is_empty()).collect()
        };
        let wanted: Vec<String> = list("desktopIds").iter().map(|i| i.strip_suffix(".desktop").unwrap_or(i).to_owned()).filter(|i| !i.is_empty()).collect();
        let first = wanted.iter().find(|i| installed.contains(*i) || *i == "muda-settings").or(wanted.first()).cloned().unwrap_or_default();
        let styled = first_of(icons, &names_of(spec["icon"].as_str().unwrap_or("")));
        let mut keys: BTreeSet<String> = wanted.into_iter().chain(list("wmClasses")).collect();
        keys.insert(first.rsplit('.').next().unwrap_or("").to_owned());
        keys.remove("");
        for key in keys {
            // A style that leaves this app alone: the picture it was installed with
            let file = styled
                .or_else(|| own.get(&key))
                .or_else(|| own.get(&ids.get(&key)?.to_lowercase()))
                .or_else(|| apps.get(&key))
                .cloned();
            if let Some(file) = file {
                out.insert(key, file);
            }
        }
        if let Some(file) = styled.or_else(|| out.get(&first)).cloned() {
            out.entry(role.to_lowercase()).or_insert(file);
        }
    }
    out
}

#[derive(Serialize)]
struct List {
    // In the order of the alphabet
    apps: Table,
    classes: Table,
    generic: String,
    icons: Table,
    ids: Table,
    style: String,
    theme: String,
}

fn pixmaps(dirs: &[PathBuf]) -> Vec<(String, String)> {
    let mut out = vec![];
    for path in dirs.iter().flat_map(|d| util::sorted(d.join("pixmaps"))) {
        if let Some((stem, _)) = path.file_name().and_then(|n| n.to_str()).and_then(picture) {
            out.push((stem.to_lowercase(), path.to_string_lossy().into_owned()));
        }
    }
    out
}

fn build(theme: String, style: &str, roles: &Value, neutral: &str) -> List {
    let roots = icon_roots();
    let order = chain(&theme, &roots);
    // Each theme lies in folders of its own
    let mut found: Vec<Files> = scan_all(&order, &roots);
    let installed_with = found.pop().unwrap_or_default(); // hicolor is the last one
    let mut icons = Files::new();
    for one in found {
        for (key, path) in one {
            icons.entry(key).or_insert(path);
        }
    }
    for (key, path) in &installed_with {
        if !icons.contains_key(key) {
            icons.insert(key.clone(), path.clone());
        }
    }
    let dirs = data_dirs();
    let mut bases = dirs.clone();
    bases.push("/usr/share".into());
    let loose = pixmaps(&bases);
    for (key, path) in &loose {
        icons.entry(key.clone()).or_insert_with(|| path.clone());
    }

    let entries = desktop_entries(&dirs);
    let icon_of = |entry: &Entry| entry.get("Icon").map_or("", |i| i.trim()).to_owned();
    if style == OFFICIAL {
        // As Windows does: the picture each program ships, not one redrawn by the theme. The
        // genuine Windows pictures and those of the roles (Explorer, Terminal, ...) stay
        let mut shipped: HashMap<&String, &String> = HashMap::new();
        // The first folder wins, and in one folder the last file
        for base in bases.iter().rev() {
            let start = base.join("pixmaps");
            shipped.extend(loose.iter().filter(|(_, p)| Path::new(p).parent() == Some(&start) && Path::new(p).exists()).map(|(k, p)| (k, p)));
        }
        shipped.extend(&installed_with);
        let styled: HashSet<String> = roles.as_object().into_iter().flatten().flat_map(|(_, s)| names_of(s["icon"].as_str().unwrap_or(""))).collect();
        for (_, entry) in &entries {
            for key in names_of(&icon_of(entry)) {
                if styled.contains(&key) || icons.get(&key).is_some_and(|i| i.contains("/muda/private/")) {
                    continue;
                }
                if let Some(file) = shipped.get(&key) {
                    icons.insert(key, (*file).clone());
                }
            }
        }
    }

    // A picture that nobody installed: the one inside the program or beside it, before those of other themes, which take long
    for (ident, entry) in &entries {
        let icon = icon_of(entry);
        let Some(exec) = entry.get("Exec").filter(|e| !e.is_empty()) else { continue };
        if entry.get("NoDisplay").is_some_and(|n| n.to_lowercase() == "true") || icon.starts_with('/') && Path::new(&icon).exists() {
            continue;
        }
        let mut names = names_of(&icon);
        names.extend(names_of(ident));
        names.push(program(exec).to_lowercase());
        if first_of(&icons, &names).is_none() {
            let file = rescue(ident, entry);
            if !file.is_empty() {
                let mut names = names_of(&icon);
                if names.is_empty() {
                    names = names_of(ident);
                }
                for name in names {
                    icons.entry(name).or_insert_with(|| file.clone());
                }
            }
        }
    }

    let mut wanted: BTreeSet<String> = entries.iter().map(|(_, e)| icon_of(e)).filter(|i| !i.is_empty() && !i.starts_with('/')).collect();
    wanted.retain(|i| first_of(&icons, &names_of(i)).is_none());
    if !wanted.is_empty() {
        // Only other themes have it. Any picture of the app is better than a neutral one
        let left: BTreeSet<String> = roots
            .iter()
            .flat_map(|r| util::sorted(r))
            .filter(|t| t.is_dir())
            .filter_map(|t| Some(t.file_name()?.to_string_lossy().into_owned()))
            .filter(|t| !order.contains(t))
            .collect();
        let left: Vec<String> = left.into_iter().collect();
        for some in left.chunks(threads()) {
            for found in scan_all(some, &roots) {
                wanted.retain(|icon| {
                    let names = names_of(icon);
                    let hit = first_of(&found, &names);
                    if let Some(hit) = hit {
                        icons.insert(names[0].clone(), hit.clone());
                    }
                    hit.is_none()
                });
            }
            if wanted.is_empty() {
                break;
            }
        }
    }

    let generic = ["application-x-executable", "application-default-icon", "exec"].iter().find_map(|n| icons.get(*n)).cloned();
    let (mut apps, mut ids, mut own) = (Table::new(), Table::new(), Files::new());
    let redrawn_by_us = |file: &str| !file.is_empty() && Path::new(file).canonicalize().is_ok_and(|p| p.to_string_lossy().contains("/muda/icons/"));
    let mut keys: [Vec<(String, String, String)>; 5] = Default::default();
    for (ident, entry) in &entries {
        let icon = icon_of(entry);
        let icon = icon.strip_prefix("file://").unwrap_or(&icon);
        let absolute = icon.starts_with('/') && Path::new(icon).exists();
        let mut file = if absolute { icon.to_owned() } else { first_of(&icons, &names_of(icon)).cloned().unwrap_or_default() };
        // A picture by its path, which the style has made its own version of (modules/icons)
        if icon.starts_with('/') {
            if let Some(redrawn) = icons.get(&ident.to_lowercase()).filter(|r| redrawn_by_us(r)).cloned() {
                icons.insert(icon.to_owned(), redrawn.clone());
                file = redrawn;
            }
        }
        let run = program(entry.get("Exec").map_or("", String::as_str));
        if file.is_empty() {
            let mut names = names_of(ident);
            names.push(run.to_lowercase());
            file = first_of(&icons, &names).cloned().unwrap_or_default();
        }
        if let Some(plain) = first_of(&installed_with, &names_of(icon)).filter(|_| !redrawn_by_us(&file)) {
            own.insert(ident.to_lowercase(), plain.clone());
        }
        let text = |key: &str| entry.get(key).cloned().unwrap_or_default();
        let last = ident.rsplit('.').next().unwrap_or(ident).to_owned();
        for (level, key) in [ident.clone(), text("StartupWMClass"), last, run, text("Name")].iter().enumerate() {
            if !key.trim().is_empty() {
                keys[level].push((key.trim().to_lowercase(), ident.clone(), file.clone()));
            }
        }
    }
    // The surest key first, so that a program with ten entries does not name the wrong one
    for (key, ident, file) in keys.into_iter().flatten() {
        if !file.is_empty() {
            apps.entry(key.clone()).or_insert(file);
        }
        ids.entry(key).or_insert(ident);
    }
    let installed: HashSet<String> = entries.iter().map(|(i, _)| i.to_lowercase()).collect();
    let mut classes = apps.clone();
    classes.extend(by_role(roles, &apps, &ids, &installed, &own, &icons));
    let generic = generic.unwrap_or_else(|| neutral.to_owned());
    List { apps, classes, generic, icons: icons.into_iter().collect(), ids, style: style.to_owned(), theme }
}

/// A few at a time: at the start of the desktop everybody wants the processor
fn threads() -> usize {
    std::thread::available_parallelism().map_or(1, usize::from).clamp(1, 4)
}

/// scan_theme for each, in the same order
fn scan_all(themes: &[String], roots: &[PathBuf]) -> Vec<Files> {
    let next = std::sync::atomic::AtomicUsize::new(0);
    let mut done: Vec<(usize, Files)> = std::thread::scope(|scope| {
        let work = || {
            let mut mine = vec![];
            while let Some((i, name)) = Some(next.fetch_add(1, std::sync::atomic::Ordering::Relaxed)).and_then(|i| Some((i, themes.get(i)?))) {
                mine.push((i, scan_theme(name, roots)));
            }
            mine
        };
        let hands: Vec<_> = (0..threads().min(themes.len())).map(|_| scope.spawn(work)).collect();
        hands.into_iter().flat_map(|h| h.join().unwrap_or_default()).collect()
    });
    done.sort_by_key(|(i, _)| *i);
    done.into_iter().map(|(_, f)| f).collect()
}

/// Muda beside another desktop leaves the theme of the programs alone (themes/keep.py): its own
/// panels still show the icons of the style, the first of its list that is here.
fn of_style(style: &str, mode: &str) -> Option<String> {
    let script = PathBuf::from(util::var("MUDA_THEMES_SCRIPT")?);
    if script.file_name()? != "keep.py" || style.is_empty() || !style.chars().all(|c| c.is_alphanumeric() || c == '_' || c == '-') {
        return None;
    }
    let mut roots = vec![util::data_home().join("muda/private/windows-icons/icons"), util::home().join(".icons")];
    roots.extend(data_dirs().iter().map(|d| d.join("icons")));
    let text = util::read(script.parent()?.join("profiles").join(format!("{style}.json")));
    let profile: Value = serde_json::from_str(&text).ok()?;
    let themes = profile["modes"][mode]["icon_theme"].as_array()?;
    themes.iter().filter_map(Value::as_str).find(|t| roots.iter().any(|r| r.join(t).is_dir())).map(str::to_owned)
}

/// What the style chose, else what KDE uses.
fn current_theme() -> String {
    let state: Value = serde_json::from_str(&util::read(util::state_home().join("muda/theme-state.json"))).unwrap_or_default();
    let applied = match &state["applied"] {
        Value::Null | Value::Bool(false) => false,
        Value::String(s) => !s.is_empty(),
        _ => true,
    };
    if let Some(theme) = state["resolved"]["icon_theme"].as_str().filter(|t| applied && !t.is_empty()) {
        return theme.to_owned();
    }
    if let Some(theme) = util::var("QS_ICON_THEME") {
        return theme;
    }
    let text = util::read(util::xdg("XDG_CONFIG_HOME", ".config").join("kdeglobals"));
    let part = text.lines().skip_while(|l| !l.starts_with("[Icons]")).skip(1).take_while(|l| !l.contains('['));
    part.filter_map(|l| l.strip_prefix("Theme")?.trim_start().strip_prefix('=')?.split_whitespace().next().map(str::to_owned))
        .next()
        .unwrap_or_else(|| "breeze".into())
}

/// JSON with a space behind : and , as Python writes it
struct Spaced;

impl serde_json::ser::Formatter for Spaced {
    fn begin_object_key<W: ?Sized + io::Write>(&mut self, out: &mut W, first: bool) -> io::Result<()> {
        if first {
            Ok(())
        } else {
            out.write_all(b", ")
        }
    }

    fn begin_object_value<W: ?Sized + io::Write>(&mut self, out: &mut W) -> io::Result<()> {
        out.write_all(b": ")
    }
}

fn write(args: &[String]) -> Result<&'static str, Box<dyn Error>> {
    let (mut out, mut theme, mut style, mut mode, mut generic) = (None, String::new(), String::new(), "dark".to_owned(), String::new());
    let mut roles = Value::Null;
    let mut rest = args.iter();
    while let Some(arg) = rest.next() {
        let mut value = || rest.next().cloned().ok_or(format!("{arg} needs a value"));
        match arg.as_str() {
            "--theme" => theme = value()?,
            "--style" => style = value()?,
            "--mode" => mode = value()?,
            "--generic" => generic = value()?,
            "--roles" => roles = serde_json::from_str(&value()?)?,
            _ => out = Some(PathBuf::from(arg)),
        }
    }
    let out = out.ok_or("usage: muda-core app-icons OUT [--theme NAME] [--style NAME --roles JSON] [--mode MODE] [--generic FILE]")?;
    if theme.is_empty() {
        theme = of_style(&style, &mode).unwrap_or_else(current_theme);
    }
    let mut text = Vec::new();
    build(theme, &style, &roles, &generic).serialize(&mut serde_json::Serializer::with_formatter(&mut text, Spaced))?;
    if fs::read(&out).is_ok_and(|old| old == text) {
        return Ok("same");
    }
    let folder = out.parent().unwrap_or(Path::new("."));
    fs::create_dir_all(folder)?;
    let temp = folder.join(format!(".icons.{}", std::process::id()));
    let mut file = fs::OpenOptions::new().write(true).create(true).truncate(true).mode(0o600).open(&temp)?;
    file.write_all(&text)?;
    fs::rename(temp, out)?;
    Ok("changed")
}

pub fn main(args: &[String]) -> ExitCode {
    match write(args) {
        Ok(said) => {
            println!("{said}");
            ExitCode::SUCCESS
        }
        Err(error) => {
            eprintln!("{error}");
            ExitCode::FAILURE
        }
    }
}
