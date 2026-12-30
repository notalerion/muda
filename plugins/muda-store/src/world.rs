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
        let (c, l) = both();
        if l.more.iter().any(|e| !e.aur.is_empty()) && crate::aur::names() {
            put(None, Some(Local::look(&c, false)));
            say(&json!({"event": "changed", "what": "library"}));
        }
        drop((c, l));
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
            let (c, _) = both();
            put(None, Some(Local::look(&c, false)));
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
    put(None, Some(Local::look(&cat, false)));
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

/// The same, after a look whether somebody else installed something.
pub fn newest() -> (Arc<Catalog>, Arc<Local>) {
    let (c, l) = both();
    if l.stamp == local::stamp() {
        return (c, l);
    }
    put(None, Some(Local::look(&c, false)));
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
        Catalog::bare(cat.package(name)?)
    } else if let Some(name) = key.strip_prefix("aur:") {
        info(name)?.entry()
    } else {
        cat.by_id.get(&norm(key)).map(|&i| cat.entries[i].clone())?
    };
    if e.aur.is_empty() {
        let also = lock().as_ref().unwrap().also.get(&e.key).cloned();
        e.aur = l.foreign.get(&e.key).cloned().or(also).unwrap_or_default();
    }
    Some(e)
}
