// SPDX-License-Identifier: GPL-3.0-or-later
//! The list of programs of this computer, for another one. Only names: no computer, no user, no path.
use crate::{
    catalog::{Catalog, Entry, is_flat, is_pkg},
    jobs::{self, Work},
    local::Local,
    source::Source,
    util::{self, Fault, fault},
};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::{fs, path::Path};

#[derive(Serialize, Deserialize)]
struct File {
    format: u32,
    kind: String,
    programs: Vec<Program>,
}

#[derive(Clone, Serialize, Deserialize)]
pub struct Program {
    source: Source,
    id: String,
    name: String,
}

impl Program {
    fn mark(&self) -> String {
        format!("{}:{}", self.source.word(), self.id)
    }

    fn row(&self, cat: &Catalog, l: &Local) -> Value {
        let e = entry(cat, self);
        let there = match self.source {
            Source::Flathub => l.flats.contains_key(&self.id),
            Source::Other => l.pkgs.contains_key(&self.id) || l.more.iter().any(|e| e.key == format!("other:{}", self.id)),
            _ => l.pkgs.contains_key(&self.id),
        };
        let offered = match self.source {
            Source::System => cat.package(&self.id).is_some(),
            Source::Flathub => e.is_some(),
            Source::Aur => true,
            Source::Other | Source::Unknown => false,
        };
        // Another computer may have got the same program from somewhere else
        let there = there || e.as_ref().is_some_and(|e| l.of(e).is_some());
        let icon = e.as_ref().map(|e| e.icon.clone()).filter(|i| !i.is_empty()).or_else(|| {
            l.more.iter().find(|m| m.aur == self.id || m.pkgs.contains(&self.id) || m.key == format!("other:{}", self.id)).map(|m| m.icon.clone()).filter(|i| !i.is_empty())
        }).unwrap_or_else(|| cat.icon_for(&self.id));
        json!({"ref": self.mark(), "name": self.name, "icon": icon, "source": self.source,
               "state": if there { "installed" } else if offered { "none" } else { "missing" }, "kind": if e.is_none_or(|e| e.app) && self.source != Source::System || e_app(cat, self) { "app" } else { "package" }})
    }
}

fn e_app(cat: &Catalog, p: &Program) -> bool {
    p.source == Source::System && cat.by_pkg.contains_key(&p.id)
}

fn entry(cat: &Catalog, p: &Program) -> Option<Entry> {
    match p.source {
        Source::System => cat.by_pkg.get(&p.id).map(|&i| cat.entries[i].clone()).or_else(|| cat.package(&p.id).map(|pkg| cat.bare(pkg))),
        Source::Flathub => cat.entries.iter().find(|e| e.flat == p.id).cloned(),
        _ => None,
    }
}

fn true_name(cat: &Catalog, p: &Program) -> String {
    match entry(cat, p) {
        Some(e) => e.name,
        None if p.name == p.id || p.name.is_empty() => p.id.clone(),
        None => format!("{} ({})", p.id, p.name),
    }
}

/// What the user asked for, without what the system itself is made of.
fn programs(cat: &Catalog, l: &Local) -> Vec<Program> {
    let one = |source: Source, id: &str, name: &str| Program { source, id: id.into(), name: name.into() };
    let mut all = Vec::new();
    for name in l.pkgs.iter().filter(|(n, p)| p.asked && !l.kept.contains(*n)).map(|p| p.0) {
        let shown = l.more.iter().find(|e| e.aur == *name || e.pkgs.contains(name)).map(|e| e.name.as_str());
        let shown = shown.or_else(|| cat.by_pkg.get(name).map(|&i| cat.entries[i].name.as_str())).unwrap_or(name);
        // What the AUR does not have either is only named
        let made = l.made.as_ref().is_none_or(|m| m.contains(name));
        all.push(one(if cat.package(name).is_some() || !l.sure { Source::System } else if made { Source::Aur } else { Source::Other }, name, shown));
    }
    for id in l.flats.keys() {
        let shown = cat.entries.iter().find(|e| e.flat == *id).map_or(id.as_str(), |e| e.name.as_str());
        all.push(one(Source::Flathub, id, shown));
    }
    for e in l.more.iter().filter(|e| e.key.starts_with("other:")) {
        all.push(one(Source::Other, &e.key[6..], &e.name));
    }
    all.sort_by_key(|p| (!e_app(cat, p) && p.source == Source::System, p.name.to_lowercase()));
    all
}

pub fn mine(cat: &Catalog, l: &Local) -> Value {
    json!({"entries": programs(cat, l).iter().map(|p| p.row(cat, l)).collect::<Vec<_>>()})
}

pub fn export(cat: &Catalog, l: &Local, path: &str, without: &[String], replace: bool) -> Result<Value, Fault> {
    let path = Path::new(path);
    if !path.is_absolute() || path.is_dir() {
        return fault("file", path.display());
    }
    if path.exists() && !replace {
        return fault("exists", path.display());
    }
    let mut all = programs(cat, l);
    all.retain(|p| !without.contains(&p.mark()));
    let count = all.len();
    let file = File { format: 1, kind: "muda-programs".into(), programs: all };
    match util::write(path, &serde_json::to_vec_pretty(&file).unwrap_or_default()) {
        Ok(()) => Ok(json!({"count": count})),
        Err(e) => fault("file", e),
    }
}

pub fn import(cat: &Catalog, l: &Local, path: &str) -> Result<(Vec<Program>, Value), Fault> {
    let small = fs::metadata(path).is_ok_and(|m| m.is_file() && m.len() < 4 << 20);
    let read = if small { fs::read(path).ok() } else { None };
    let Some(file) = read.and_then(|t| serde_json::from_slice::<File>(&t).ok()).filter(|f| f.format == 1 && f.kind == "muda-programs") else { return fault("file", path) };
    // The file can come from anybody: only names go on
    let good = |p: &Program| match p.source {
        Source::System | Source::Aur => is_pkg(&p.id),
        Source::Flathub => is_flat(&p.id),
        Source::Other => true,
        Source::Unknown => false,
    };
    let all: Vec<Program> = file.programs.into_iter().filter(good).take(5000).map(|p| Program { name: true_name(cat, &p), ..p }).collect();
    let rows: Vec<Value> = all.iter().map(|p| p.row(cat, l)).collect();
    Ok((all, json!({"entries": rows})))
}

/// Those of the AUR are not among them: their files have to be read first, one by one.
pub fn install(cat: &Catalog, l: &Local, all: &[Program], refs: &[String]) -> Value {
    let (mut wanted, mut left) = (Vec::new(), Vec::new());
    for p in all.iter().filter(|p| refs.contains(&p.mark())) {
        if p.source == Source::Aur && !l.pkgs.contains_key(&p.id) {
            left.push(format!("aur:{}", p.id));
        }
        let Some(e) = entry(cat, p).filter(|e| l.of(e).is_none()) else { continue };
        let work = if p.source == Source::System { Work::System(p.id.clone()) } else { Work::Flat(p.id.clone()) };
        wanted.push((e, work));
    }
    json!({"jobs": jobs::add_all("install", wanted), "left": left})
}
