// SPDX-License-Identifier: GPL-3.0-or-later
//! What is installed here, by whom, and what has a newer version.
use crate::{
    aur,
    catalog::{Catalog, Entry, is_flat, is_pkg, site, slug},
    source::Source,
    util::{self, ask, fold, has},
};
use serde_json::Value;
use std::{
    collections::{HashMap, HashSet},
    fs,
    os::unix::fs::MetadataExt,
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
    pub url: String,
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
                "%URL%" => one.url = next(),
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

pub fn flatpak_root(mine: bool) -> PathBuf {
    if mine { util::data().join("flatpak") } else { "/var/lib/flatpak".into() }
}

pub fn flats() -> HashMap<String, Installed> {
    let (_, out, _) = ask("flatpak", &["list", "--app", "--columns=application,version,size,installation"], 20);
    let mut found = HashMap::new();
    for line in out.lines() {
        let f: Vec<&str> = line.split('\t').collect();
        let [id, version, size, place] = f[..] else { continue };
        if !is_flat(id) {
            continue;
        }
        let mine = place == "user";
        let at = util::mtime(flatpak_root(mine).join(format!("app/{id}/current/active/deploy")));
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

/// All files of a package, https://man.archlinux.org/man/alpm-files.5
pub fn files(one: &Installed) -> Vec<PathBuf> {
    let text = fs::read_to_string(one.folder.join("files")).unwrap_or_default();
    text.lines().skip_while(|l| *l != "%FILES%").skip(1).take_while(|l| !l.is_empty()).filter(|l| !l.ends_with('/')).map(|l| Path::new("/").join(l)).collect()
}

/// Programs of a package that the menu shows.
pub fn desktops(one: &Installed) -> Vec<PathBuf> {
    let shown = |p: &PathBuf| p.starts_with("/usr/share/applications") && p.extension().is_some_and(|e| e == "desktop");
    files(one).into_iter().filter(|p| shown(p) && menu(p).is_some()).collect()
}

/// What a Flatpak shows in the menu: all it exports begins with its id, https://docs.flatpak.org/en/latest/conventions.html
fn exported(id: &str, one: &Installed) -> Vec<PathBuf> {
    let folder = flatpak_root(one.mine).join("exports/share/applications");
    let own = |p: &PathBuf| p.file_name().and_then(|n| n.to_str()?.strip_suffix(".desktop")?.strip_prefix(id)).is_some_and(|rest| rest.is_empty() || rest.starts_with(['.', '-']));
    fs::read_dir(folder).into_iter().flatten().flatten().map(|f| f.path()).filter(|p| own(p) && menu(p).is_some()).collect()
}

/// (name in the menu, its id there) of all that one copy of a program shows.
pub fn shown(source: Source, id: &str, one: &Installed) -> Vec<(String, String)> {
    let files = if source == Source::Flathub { exported(id, one) } else { desktops(one) };
    files.iter().filter_map(|p| Some((menu(p)?[0].clone(), p.file_stem()?.to_string_lossy().into_owned()))).collect()
}

pub fn menu_file(e: &Entry, one: &Installed) -> Option<PathBuf> {
    let own = [util::data().join("applications"), "/usr/local/share/applications".into(), "/usr/share/applications".into()];
    let named = own.iter().map(|f| f.join(&e.desktop)).find(|p| !e.desktop.is_empty() && !e.desktop.contains('/') && p.is_file());
    named.or_else(|| desktops(one).into_iter().next())
}

/// (name, comment, icon, command) of a menu entry that is shown.
fn menu(path: &Path) -> Option<[String; 4]> {
    let text = fs::read_to_string(path).ok()?;
    let mut said = [const { String::new() }; 4];
    for said_here in util::part(&text, "Desktop Entry") {
        match said_here {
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
    let [name, summary, raw_icon, _] = menu(path)?;
    let resolved = crate::icons::resolve_stock(&raw_icon);
    let icon = if resolved.is_empty() { raw_icon } else { resolved };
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

/// Changes when something was installed, updated or removed, by anybody.
pub fn stamp() -> i64 {
    // pacman takes its lock out of its folder when it is through; flatpak touches `.changed`
    let places = ["/var/lib/pacman".into(), "/var/lib/pacman/local".into(), "/var/lib/flatpak/.changed".into(), util::data().join("flatpak/.changed"),
                  util::data().join("applications"), util::state().join("updates/found.json")];
    let moment = |p: &PathBuf| fs::metadata(p).map_or(0, |m| m.mtime().wrapping_mul(1_000_000_000).wrapping_add(m.mtime_nsec()));
    places.iter().map(moment).fold(0, |a, b| a.wrapping_mul(31).wrapping_add(b))
}

const PACMAN: &std::ffi::CStr = c"/var/lib/pacman";

pub fn pacman_works() -> bool {
    Path::new("/var/lib/pacman/db.lck").exists()
}

/// Sleeps until its lock is gone, https://man.archlinux.org/man/inotify.7
pub fn wait_for_pacman() -> bool {
    let mut told = [0u8; 4096];
    unsafe {
        let ear = libc::inotify_init1(libc::IN_CLOEXEC);
        let hears = ear >= 0 && libc::inotify_add_watch(ear, PACMAN.as_ptr(), libc::IN_DELETE) >= 0;
        while hears && pacman_works() && libc::read(ear, told.as_mut_ptr().cast(), told.len()) > 0 {}
        if ear >= 0 {
            libc::close(ear);
        }
        hears
    }
}

/// What brought an entry of the menu: a package, or the id of a Flatpak. Where both have it the one the menu takes; our own layer over the menu is not asked.
pub fn owner(entry: &str) -> Option<(bool, String)> {
    let shared = std::env::var("XDG_DATA_DIRS").unwrap_or_default();
    let flatpaks = [flatpak_root(true), flatpak_root(false)].map(|f| f.join("exports/share"));
    let brought = |p: &PathBuf| p == Path::new("/usr/share") || flatpaks.contains(p);
    let places = shared.split(':').map(|p| PathBuf::from(p.trim_end_matches('/'))).filter(brought).chain(["/usr/share".into()]).chain(flatpaks.clone());
    let file = places.map(|p| p.join("applications").join(format!("{entry}.desktop"))).find(|f| !entry.contains('/') && f.is_file())?;
    if flatpaks.iter().any(|f| file.starts_with(f)) {
        return fs::read_to_string(file).ok()?.lines().find_map(|l| Some((true, l.strip_prefix("X-Flatpak=")?.trim().to_string())));
    }
    let (good, out, _) = ask("pacman", &["-Qqo", "--", &file.to_string_lossy()], 20);
    let mut names = out.lines();
    names.next().filter(|_| good && names.next().is_none()).map(|name| (false, name.to_string()))
}

/// The entry a package that is in no list belongs to, by its name.
fn namesake<'a>(cat: &'a Catalog, pkgs: &HashMap<String, Installed>, name: &str) -> Option<&'a Entry> {
    let e = &cat.entries[*cat.by_slug.get(&slug(name))?];
    (cat.package(name).is_none() && !e.pkgs.iter().any(|p| pkgs.contains_key(p))).then_some(e)
}

impl Local {
    /// Only what tells which programs are here twice: nothing is asked of pacman, the network or the administrator's part.
    pub fn copied(cat: &Catalog, flats: HashMap<String, Installed>) -> Local {
        let pkgs = records();
        let strange: Vec<&str> = pkgs.iter().filter(|(n, p)| p.asked && !cat.by_pkg.contains_key(*n)).map(|p| p.0.as_str()).collect();
        let foreign = strange.iter().filter_map(|n| Some((namesake(cat, &pkgs, n)?.key.clone(), n.to_string()))).collect();
        let made = aur::known(&strange);
        Local { pkgs, flats, foreign, made, ..Local::default() }
    }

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
            if let Some(e) = namesake(cat, &l.pkgs, name) {
                l.foreign.insert(e.key.clone(), name.clone());
                continue;
            }
            let key = format!("{}:{name}", if listed || !l.sure { "package" } else { "aur" });
            let mut e = desktops(one).first().and_then(|p| from_menu(key.clone(), p)).unwrap_or_else(|| Entry { key, name: name.clone(), lname: name.clone(), ..Entry::default() });
            if e.icon.is_empty() {
                e.icon = cat.icon_for(name);
            }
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
        self.copies(e).into_iter().next()
    }

    /// The same for every place it is installed from. What only has the same name as one that is here counts as
    /// another copy of it when both have the same web address.
    pub fn copies(&self, e: &Entry) -> Vec<(Source, String, Installed)> {
        let system = e.pkgs.iter().find_map(|p| Some((Source::System, p.clone(), self.pkgs.get(p)?.clone())));
        let flat = self.flats.get(&e.flat).map(|f| (Source::Flathub, e.flat.clone(), f.clone()));
        let mut all: Vec<_> = system.into_iter().chain(flat).collect();
        let home = site(&e.homepage);
        let same = |one: &Installed| !home.is_empty() && site(&one.url) == home;
        if let Some(one) = self.unlisted(e).filter(|one| all.is_empty() || same(&one.2)) {
            all.push(one);
        }
        if all.is_empty() && e.key.starts_with("other:") {
            all.push((Source::Other, e.name.clone(), Installed { asked: true, ..Installed::default() }));
        }
        all
    }

    /// One of them. `flat`: from Flathub or not, `id`: its name there; what is not said may be any.
    pub fn copy(&self, e: &Entry, flat: Option<bool>, id: &str) -> Option<(Source, String, Installed)> {
        // An entry can have several packages that are here together
        let more = e.pkgs.iter().filter_map(|p| Some((Source::System, p.clone(), self.pkgs.get(p)?.clone())));
        let fits = |c: &(Source, String, Installed)| flat.is_none_or(|f| f == (c.0 == Source::Flathub)) && (id.is_empty() || c.1 == id);
        self.copies(e).into_iter().chain(more).find(fits)
    }

    fn unlisted(&self, e: &Entry) -> Option<(Source, String, Installed)> {
        let name = Some(&e.aur).filter(|a| self.pkgs.contains_key(*a)).or_else(|| self.foreign.get(&e.key))?;
        let source = match &self.made {
            Some(all) if all.contains(name) => Source::Aur,
            // Made here, or by somebody who is no longer there
            Some(_) => Source::Other,
            None => Source::Unknown,
        };
        Some((source, name.clone(), self.pkgs.get(name)?.clone()))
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

    #[test]
    fn a_package_of_the_same_name_is_a_second_copy_only_with_the_same_address() {
        let e = Entry { key: "org.bee.Bee".into(), flat: "org.bee.Bee".into(), homepage: "https://www.bee.org/app".into(), ..Entry::default() };
        let mut l = Local { made: Some(HashSet::from(["bee-bin".to_string()])), ..Local::default() };
        l.flats.insert("org.bee.Bee".into(), Installed::default());
        l.foreign.insert(e.key.clone(), "bee-bin".into());
        l.pkgs.insert("bee-bin".into(), Installed { url: "https://honey.example".into(), ..Installed::default() });
        assert_eq!(l.copies(&e).len(), 1);
        l.pkgs.get_mut("bee-bin").unwrap().url = "http://bee.org".into();
        assert_eq!(l.copies(&e).iter().map(|c| c.0).collect::<Vec<_>>(), [Source::Flathub, Source::Aur]);
    }

    #[test]
    fn only_the_copy_that_was_asked_for_is_found() {
        let e = Entry { key: "org.bee.Bee".into(), pkgs: vec!["bee".into(), "bee-old".into()], flat: "org.bee.Bee".into(), aur: "bee-git".into(), homepage: "https://bee.org".into(), ..Entry::default() };
        let mut l = Local::default();
        l.flats.insert("org.bee.Bee".into(), Installed::default());
        for name in ["bee", "bee-old", "bee-git"] {
            l.pkgs.insert(name.into(), Installed { url: "https://bee.org".into(), ..Installed::default() });
        }
        let name = |l: &Local, flat, id| l.copy(&e, flat, id).map(|c| c.1);
        for id in ["bee", "bee-old", "bee-git"] {
            assert_eq!(name(&l, Some(false), id).as_deref(), Some(id));
        }
        assert_eq!(name(&l, Some(true), "org.bee.Bee").as_deref(), Some("org.bee.Bee"));
        assert_eq!(name(&l, Some(true), "bee"), None);
        l.pkgs.remove("bee");
        assert_eq!(name(&l, Some(false), "bee"), None);
    }
}
