// SPDX-License-Identifier: GPL-3.0-or-later
//! What is known now: the catalogue, what is installed, and what a search in the AUR found.
use crate::{
    aur::Info,
    catalog::{self, Catalog, Entry, norm, slug},
    local::{self, Local, Remote},
    say, util,
};
use serde_json::json;
use std::{
    collections::HashMap,
    sync::{Arc, Condvar, Mutex, MutexGuard, PoisonError},
};

#[derive(Default)]
struct World {
    cat: Option<Arc<Catalog>>,
    local: Option<Arc<Local>>,
    aur: HashMap<String, Info>,
    /// Entries of the lists that the AUR has too.
    also: HashMap<String, String>,
    lang: String,
    started: bool,
}

static WORLD: Mutex<Option<World>> = Mutex::new(None);
static READY: Condvar = Condvar::new();

fn lock() -> MutexGuard<'static, Option<World>> {
    let mut w = WORLD.lock().unwrap_or_else(PoisonError::into_inner);
    w.get_or_insert_default();
    w
}

fn put(cat: Option<Catalog>, local: Option<Local>) {
    let mut w = lock();
    let w = w.as_mut().unwrap();
    if let Some(c) = cat {
        w.cat = Some(Arc::new(c));
    }
    if let Some(l) = local {
        w.local = Some(Arc::new(l));
    }
    READY.notify_all();
}

static LOADING: Mutex<()> = Mutex::new(());
/// One look at a time, so that an older one never ends last.
static LOOKING: Mutex<()> = Mutex::new(());

fn look() {
    let _one = LOOKING.lock();
    let (c, _) = both();
    put(None, Some(Local::look(&c, false)));
}

/// Reads the lists in the background, first those that were kept. Only another language makes it read them again.
pub fn start(asked: &str, own: &str) {
    let mut w = lock();
    let w = w.as_mut().unwrap();
    if w.started && (asked.is_empty() || w.lang == asked) {
        return;
    }
    let lang = if asked.is_empty() { own } else { asked };
    w.started = true;
    w.lang = lang.to_string();
    let lang = lang.to_string();
    std::thread::spawn(move || {
        load(&lang);
        // What reading the lists took is given back
        unsafe { libc::malloc_trim(0) };
        // Which packages that no list has are of the AUR, and which were made here
        if both().1.more.iter().any(|e| !e.aur.is_empty()) && crate::aur::names() {
            look();
            say(&json!({"event": "changed", "what": "library"}));
        }
        flathub();
    });
}

/// Fetches the list of Flathub when there is none, as on a new system, or when it is older than two days. Without
/// a connection nothing is said: the next start tries again.
pub fn flathub() {
    static ONE: Mutex<()> = Mutex::new(());
    let Ok(_one) = ONE.try_lock() else { return };
    let (root, whose) = match both().1.remote {
        Remote::System => ("/var/lib/flatpak".into(), "--system"),
        Remote::User => (util::data().join("flatpak"), "--user"),
        Remote::None => return,
    };
    let list = root.join(format!("appstream/flathub/{}", std::env::consts::ARCH));
    let new = list.join("active/appstream.xml.gz").is_file() && util::now().saturating_sub(util::mtime(list.join(".timestamp"))) < 2 * 24 * 3600;
    if new {
        return;
    }
    // Ends with this program, and never asks for a password
    let args = ["--pdeathsig", "TERM", "flatpak", "update", "--appstream", "--noninteractive", whose, "flathub"];
    if util::ask("setpriv", &args, 300).0 {
        // Says "changed" by itself when the list is another one
        again();
        unsafe { libc::malloc_trim(0) };
    }
}

fn load(lang: &str) {
    // Never twice at the same time: it takes most of the memory this program ever needs
    let _one = LOADING.lock();
    let mut fresh = catalog::stamp();
    if let Some(kept) = Catalog::kept(lang) {
        fresh = if kept.stamp == fresh { String::new() } else { fresh };
        let l = Local::look(&kept, true);
        put(Some(kept), Some(l));
        say(&json!({"event": "changed", "what": "lists"}));
        if fresh.is_empty() {
            look();
            say(&json!({"event": "changed", "what": "library"}));
        }
    }
    if !fresh.is_empty() {
        let new = Catalog::build(lang);
        let l = Local::look(&new, false);
        put(Some(new), Some(l));
        say(&json!({"event": "changed", "what": "lists"}));
    }
}

/// Looks at what is installed again, and at the lists when they changed.
pub fn again() {
    let (cat, _) = both();
    if cat.stamp != catalog::stamp() {
        let lang = cat.lang.clone();
        drop(cat);
        return load(&lang);
    }
    drop(cat);
    look();
}

/// After a while in which others could change something. Says "changed" by itself, or nothing.
pub fn check() {
    if local::pacman_works() {
        return look_when_pacman_ends();
    }
    if both().0.stamp != catalog::stamp() {
        return again();
    }
    newest();
}

fn look_when_pacman_ends() {
    static ONE: Mutex<()> = Mutex::new(());
    std::thread::spawn(|| {
        let Ok(one) = ONE.try_lock() else { return };
        let ended = local::wait_for_pacman();
        drop(one);
        if ended {
            check();
        }
    });
}

/// Whether somebody installed or removed something since the last look.
pub fn is_old() -> bool {
    both().1.stamp != local::stamp()
}

pub fn ready() -> bool {
    lock().as_ref().unwrap().local.is_some()
}

/// Waits until there is something.
pub fn both() -> (Arc<Catalog>, Arc<Local>) {
    let mut w = lock();
    loop {
        if let Some(World { cat: Some(c), local: Some(l), .. }) = w.as_ref() {
            return (c.clone(), l.clone());
        }
        w = READY.wait(w).unwrap_or_else(PoisonError::into_inner);
    }
}

/// The same, after a look whether somebody else installed something. If so the window hears it: its other lists are old too.
pub fn newest() -> (Arc<Catalog>, Arc<Local>) {
    if is_old() && local::pacman_works() {
        look_when_pacman_ends();
    } else if is_old() {
        let one = LOOKING.lock();
        let old = is_old();
        if old {
            put(None, Some(Local::look(&both().0, false)));
        }
        drop(one);
        if old {
            say(&json!({"event": "changed", "what": "library"}));
        }
    }
    both()
}

pub fn found(cat: &Catalog, l: &Local, all: Vec<Info>) -> Vec<Entry> {
    let mut entries: Vec<Entry> = Vec::new();
    let mut w = lock();
    let w = w.as_mut().unwrap();
    for i in all {
        // A program that a list has already is that program, with one source more
        let mut e = match cat.by_slug.get(&slug(&i.name)).map(|&n| &cat.entries[n]) {
            Some(e) => {
                w.also.entry(e.key.clone()).or_insert(i.name.clone());
                e.clone()
            }
            None => l.more.iter().find(|e| e.aur == i.name).cloned().unwrap_or_else(|| i.entry()),
        };
        e.aur = i.name.clone();
        if e.icon.is_empty() {
            e.icon = cat.icon_for(&i.name);
        }
        w.aur.insert(i.name.clone(), i);
        if !entries.iter().any(|x| x.key == e.key) {
            entries.push(e);
        }
    }
    entries
}

pub fn info(name: &str) -> Option<Info> {
    lock().as_ref().unwrap().aur.get(name).cloned()
}

pub fn learn(i: Info) {
    lock().as_mut().unwrap().aur.insert(i.name.clone(), i);
}

pub fn entry(cat: &Catalog, l: &Local, key: &str) -> Option<Entry> {
    let mut e = if let Some(e) = l.more.iter().find(|e| e.key == key) {
        e.clone()
    } else if let Some(name) = key.strip_prefix("package:") {
        cat.bare(cat.package(name)?)
    } else if let Some(name) = key.strip_prefix("aur:") {
        info(name)?.entry()
    } else if let Some(&i) = cat.by_id.get(&norm(key)) {
        cat.entries[i].clone()
    } else {
        l.flats.contains_key(key).then(|| Catalog::unlisted(key))?
    };
    if e.aur.is_empty() {
        let also = lock().as_ref().unwrap().also.get(&e.key).cloned();
        e.aur = l.foreign.get(&e.key).cloned().or(also).unwrap_or_default();
    }
    if e.icon.is_empty() {
        let target = if !e.aur.is_empty() {
            e.aur.as_str()
        } else if let Some(p) = e.pkgs.first() {
            p.as_str()
        } else {
            key.strip_prefix("aur:").or_else(|| key.strip_prefix("package:")).unwrap_or(&e.name)
        };
        e.icon = cat.icon_for(target);
    }
    Some(e)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn aur_search_and_entry_inherit_icons_from_catalog_and_stems() {
        let mut cat = Catalog::default();
        cat.icons.record(&["Zen"], &[], &["app.zen_browser.zen"], "/icons/app.zen_browser.zen.png");
        cat.icons.record(&["Ladybird"], &["ladybird".to_string()], &["org.ladybird.Ladybird"], "/icons/ladybird.png");
        let local = Local::default();
        let results = found(&cat, &local, vec![
            Info { name: "zen-browser-bin".into(), ..Info::default() },
            Info { name: "ladybird-nightly".into(), ..Info::default() },
        ]);
        assert_eq!(results.len(), 2);
        assert_eq!(results[0].icon, "/icons/app.zen_browser.zen.png");
        assert_eq!(results[1].icon, "/icons/ladybird.png");
        assert_eq!(entry(&cat, &local, "aur:zen-browser-bin").unwrap().icon, "/icons/app.zen_browser.zen.png");
        assert_eq!(entry(&cat, &local, "aur:ladybird-nightly").unwrap().icon, "/icons/ladybird.png");
    }
}
