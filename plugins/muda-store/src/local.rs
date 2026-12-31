// SPDX-License-Identifier: GPL-3.0-or-later
//! What is installed here, by whom, and what has a newer version.
use crate::{
    aur,
    catalog::{Catalog, Entry, is_flat, is_pkg, slug},
    source::Source,
    util::{self, ask, fold, has},
};
use serde_json::Value;
use std::{
    collections::{HashMap, HashSet},
    fs,
    path::{Path, PathBuf},
};

#[derive(Clone, Debug, Default)]
pub struct Installed {
    pub version: String,
    pub size: u64,
    pub at: i64,
    /// The user asked for it; it did not come along with something else.
    pub asked: bool,
    pub desc: String,
    /// Flatpak: of the user only, not of the system.
    pub mine: bool,
    folder: PathBuf,
}

#[derive(Default)]
pub struct Local {
    pub pkgs: HashMap<String, Installed>,
    pub flats: HashMap<String, Installed>,
    /// Newer versions, as modules/updates found them: name or id, version.
    pub newer: HashMap<String, String>,
    pub kept: HashSet<String>,
    /// Entries that no list has: built by the user, or put there by hand.
    pub more: Vec<Entry>,
    /// Packages that are in no list, by the entry they belong to.
    pub foreign: HashMap<String, String>,
    pub remote: Remote,
    /// The lists are newer than what is installed: one program more would be half an update.
    pub stale: bool,
    /// Names in the AUR of what is here; nothing as long as that is not known.
    pub made: Option<HashSet<String>>,
    /// The lists of the system could be read, so what is not in them is of somebody else.
    pub sure: bool,
    pub stamp: i64,
}

/// Where Flathub is known: nowhere, for the whole system or for the user.
#[derive(Clone, Copy, Default, PartialEq)]
pub enum Remote {
    #[default]
    None,
    System,
    User,
}

pub fn helper() -> PathBuf {
    util::modules().join("store/system/muda-store-root")
}

/// The same program where only the administrator can change it: from the image, or by `muda root-copy`.
pub fn helper_of_root() -> Option<PathBuf> {
    Some(PathBuf::from("/usr/lib/muda/current/modules/store/system/muda-store-root")).filter(|p| p.is_file())
}

/// A new installation has no lists of the system at all until its first update.
fn lists() -> bool {
    !has("pacman") || fs::read_dir("/var/lib/pacman/sync").into_iter().flatten().flatten().any(|f| f.path().extension().is_some_and(|e| e == "db"))
}

fn records() -> HashMap<String, Installed> {
    let mut found = HashMap::new();
    for folder in fs::read_dir("/var/lib/pacman/local").into_iter().flatten().flatten() {
        let Ok(text) = fs::read_to_string(folder.path().join("desc")) else { continue };
        let (mut name, mut one) = (String::new(), Installed { asked: true, folder: folder.path(), ..Installed::default() });
        let mut lines = text.lines();
        while let Some(line) = lines.next() {
            let mut next = || lines.next().unwrap_or("").to_string();
            match line {
                "%NAME%" => name = next(),
                "%VERSION%" => one.version = next(),
                "%DESC%" => one.desc = next(),
                "%SIZE%" => one.size = next().parse().unwrap_or(0),
                "%INSTALLDATE%" => one.at = next().parse().unwrap_or(0),
                "%REASON%" => one.asked = next() != "1",
                _ => {}
            }
        }
        if is_pkg(&name) {
            found.insert(name, one);
        }
    }
    found
}

fn flats() -> HashMap<String, Installed> {
    let (_, out, _) = ask("flatpak", &["list", "--app", "--columns=application,version,size,installation"], 20);
    let mut found = HashMap::new();
    for line in out.lines() {
        let f: Vec<&str> = line.split('\t').collect();
        let [id, version, size, place] = f[..] else { continue };
        if !is_flat(id) {
            continue;
        }
        let mine = place == "user";
        let root = if mine { util::data().join("flatpak") } else { "/var/lib/flatpak".into() };
        let at = util::mtime(root.join(format!("app/{id}/current/active/deploy")));
        found.insert(id.to_string(), Installed { version: version.into(), size: util::bytes(size), at, asked: true, mine, ..Installed::default() });
    }
    found
}

fn remote() -> Remote {
    let (_, out, _) = ask("flatpak", &["remotes", "--columns=name,options"], 20);
    let line = |mine: bool| out.lines().any(|l| l.split('\t').next() == Some("flathub") && !l.contains("disabled") && l.contains("user") == mine);
    if line(false) {
        Remote::System
    } else if line(true) {
        Remote::User
    } else {
        Remote::None
    }
}

/// Programs of a package that the menu shows.
pub fn desktops(one: &Installed) -> Vec<PathBuf> {
    let files = fs::read_to_string(one.folder.join("files")).unwrap_or_default();
    let shown = files.lines().filter(|l| l.starts_with("usr/share/applications/") && l.ends_with(".desktop"));
    shown.map(|l| Path::new("/").join(l)).filter(|p| menu(p).is_some()).collect()
}

/// (name, comment, icon, command) of a menu entry that is shown.
fn menu(path: &Path) -> Option<[String; 4]> {
    let text = fs::read_to_string(path).ok()?;
    let mut said = [const { String::new() }; 4];
    let body = text.split("[Desktop Entry]").nth(1)?;
    for line in body.lines().skip(1).take_while(|l| !l.starts_with('[')) {
        let Some((key, value)) = line.split_once('=') else { continue };
        match (key.trim(), value.trim()) {
            ("Name", v) => said[0] = v.into(),
            ("Comment", v) => said[1] = v.into(),
            ("Icon", v) => said[2] = v.into(),
            ("Exec", v) => said[3] = v.into(),
            ("NoDisplay" | "Hidden", "true") => return None,
            ("Type", v) if v != "Application" => return None,
            _ => {}
        }
    }
    (!said[0].is_empty()).then_some(said)
}

fn from_menu(key: String, path: &Path) -> Option<Entry> {
    let [name, summary, icon, _] = menu(path)?;
    let desktop = path.file_name()?.to_string_lossy().into_owned();
    Some(Entry { key, lname: fold(&name), lsum: fold(&summary), words: fold(&desktop), name, summary, icon, desktop, app: true, ..Entry::default() })
}

/// Menu entries that no package and no Flatpak brought.
fn by_hand(known: &HashMap<String, Installed>) -> Vec<Entry> {
    let mut found = Vec::new();
    for folder in [util::data().join("applications"), "/usr/local/share/applications".into()] {
        for file in fs::read_dir(folder).into_iter().flatten().flatten().map(|f| f.path()).filter(|p| p.extension().is_some_and(|e| e == "desktop")) {
            let name = file.file_name().unwrap_or_default().to_string_lossy().into_owned();
            // A changed copy of an entry of the system is not another program
            let copy = Path::new("/usr/share/applications").join(&name).exists() || known.contains_key(name.trim_end_matches(".desktop"));
            let command = menu(&file).map(|m| m[3].clone()).unwrap_or_default();
            if copy || command.contains("flatpak run") {
                continue;
            }
            found.extend(from_menu(format!("other:{}", name.trim_end_matches(".desktop")), &file));
        }
    }
    found
}

fn newer() -> HashMap<String, (String, i64)> {
    let Ok(text) = fs::read(util::state().join("updates/found.json")) else { return HashMap::new() };
    let said: Value = serde_json::from_slice(&text).unwrap_or_default();
    let at = said["at"].as_i64().unwrap_or(0);
    let list = |kind: &str, key: &'static str| {
        let all = said[kind].as_array().cloned().unwrap_or_default();
        all.into_iter().filter_map(move |u| Some((u[key].as_str()?.to_string(), (u["to"].as_str().unwrap_or("").to_string(), at)))).collect::<Vec<_>>()
    };
    [list("system", "name"), list("aur", "name"), list("flatpak", "id")].concat().into_iter().collect()
}

/// Changes when something was installed or removed, by anybody.
pub fn stamp() -> i64 {
    let places = ["/var/lib/pacman/local".into(), "/var/lib/flatpak/app".into(), util::data().join("flatpak/app"), util::data().join("applications"), util::state().join("updates/found.json")];
    places.iter().map(util::mtime).fold(0, |a, b| a.wrapping_mul(31).wrapping_add(b))
}

impl Local {
    /// `quick`: without what pacman has to think about, so that the window has something at once. What always stays and
    /// whether the lists are too old is then not known yet; the administrator's part looks at both itself.
    pub fn look(cat: &Catalog, quick: bool) -> Local {
        let mut l = std::thread::scope(|s| {
            let stamp = stamp();
            let there = has("flatpak");
            let flat = s.spawn(move || if there { (flats(), remote()) } else { Default::default() });
            let kept = s.spawn(move || {
                if quick {
                    return HashSet::new();
                }
                let (_, out, _) = ask(&helper().to_string_lossy(), &["kept"], 20);
                let said: Value = serde_json::from_str(out.trim()).unwrap_or_default();
                said["kept"].as_array().into_iter().flatten().filter_map(|n| Some(n.as_str()?.to_string())).collect()
            });
            let stale = s.spawn(move || !lists() || !quick && ask("pacman", &["-Qu"], 20).1.lines().any(|x| !x.is_empty() && !x.contains("[ignored]")));
            let pkgs = records();
            let (flats, remote) = flat.join().unwrap_or_default();
            Local { pkgs, flats, remote, kept: kept.join().unwrap_or_default(), stale: stale.join().unwrap_or(false), stamp, ..Local::default() }
        });
        for (name, (to, at)) in newer() {
            let old = l.pkgs.get(&name).is_some_and(|p| p.version != to) || l.flats.get(&name).is_some_and(|f| f.at < at);
            if old {
                l.newer.insert(name, to);
            }
        }
        l.sure = !cat.pkgs.is_empty();
        let strange: Vec<&str> = l.pkgs.keys().filter(|n| cat.package(n).is_none()).map(String::as_str).collect();
        l.made = if l.sure && !strange.is_empty() { aur::known(&strange) } else { None };
        for (name, one) in l.pkgs.iter().filter(|(n, p)| p.asked && !cat.by_pkg.contains_key(*n)) {
            let listed = cat.package(name).is_some();
            let hit = cat.by_slug.get(&slug(name)).map(|&i| &cat.entries[i]).filter(|e| !listed && !e.pkgs.iter().any(|p| l.pkgs.contains_key(p)));
            if let Some(e) = hit {
                l.foreign.insert(e.key.clone(), name.clone());
                continue;
            }
            let key = format!("{}:{name}", if listed || !l.sure { "package" } else { "aur" });
            let mut e = desktops(one).first().and_then(|p| from_menu(key.clone(), p)).unwrap_or_else(|| Entry { key, name: name.clone(), lname: name.clone(), ..Entry::default() });
            if e.summary.is_empty() {
                e.summary = one.desc.clone();
            }
            e.words += &format!(" {name}");
            if listed || !l.sure {
                e.pkgs.push(name.clone());
            } else {
                e.aur = name.clone();
            }
            l.more.push(e);
        }
        l.more.sort_by(|a, b| a.lname.cmp(&b.lname));
        l.more.extend(by_hand(&l.flats));
        l
    }

    /// Where it is installed from: source, name there, record.
    pub fn of(&self, e: &Entry) -> Option<(Source, String, Installed)> {
        if let Some(p) = e.pkgs.iter().find(|p| self.pkgs.contains_key(*p)) {
            return Some((Source::System, p.clone(), self.pkgs[p].clone()));
        }
        if let Some(f) = self.flats.get(&e.flat) {
            return Some((Source::Flathub, e.flat.clone(), f.clone()));
        }
        if let Some(name) = Some(&e.aur).filter(|a| self.pkgs.contains_key(*a)).or_else(|| self.foreign.get(&e.key)) {
            let source = match &self.made {
                Some(all) if all.contains(name) => Source::Aur,
                // Made here, or by somebody who is no longer there
                Some(_) => Source::Other,
                None => Source::Unknown,
            };
            return Some((source, name.clone(), self.pkgs.get(name)?.clone()));
        }
        e.key.starts_with("other:").then(|| (Source::Other, e.name.clone(), Installed { asked: true, ..Installed::default() }))
    }

    /// Whether the store does not remove it: the system needs it, or it was put there by hand and nobody knows its files.
    pub fn stays(&self, source: Source, name: &str, one: &Installed) -> bool {
        source != Source::Flathub && (one.folder.as_os_str().is_empty() || self.kept.contains(name))
    }

    /// (state, source) for a card.
    pub fn state(&self, e: &Entry) -> (&'static str, Source) {
        if let Some((source, name, _)) = self.of(e) {
            return (if self.newer.contains_key(&name) { "update" } else { "installed" }, source);
        }
        ("none", self.best(e))
    }

    /// The system's own lists, then Flathub, then the AUR.
    pub fn best(&self, e: &Entry) -> Source {
        if !e.pkgs.is_empty() {
            Source::System
        } else if !e.flat.is_empty() {
            Source::Flathub
        } else {
            Source::Aur
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_best_source_is_chosen_and_what_is_installed_wins() {
        let mut l = Local::default();
        let mut e = Entry { pkgs: vec!["bee".into()], flat: "org.bee.Bee".into(), aur: "bee-git".into(), ..Entry::default() };
        assert_eq!(l.state(&e), ("none", Source::System));
        l.flats.insert("org.bee.Bee".into(), Installed::default());
        assert_eq!(l.state(&e), ("installed", Source::Flathub));
        l.flats.clear();
        e.pkgs.clear();
        assert_eq!(l.state(&e), ("none", Source::Flathub));
        e.flat.clear();
        assert_eq!(l.state(&e), ("none", Source::Aur));
    }
}
