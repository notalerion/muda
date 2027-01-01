// SPDX-License-Identifier: GPL-3.0-or-later
// New: from main.rs, where every question had a branch of its own for each place
//! Where a program comes from, and what each of these places is asked: its name there, what would come and go with it,
//! and the work that installs, updates or removes it.
use crate::{
    app, aur,
    catalog::{Catalog, Entry},
    jobs::Work,
    local::{Installed, Local, Remote, helper},
    util::{self, Fault, ask, fault},
};
use serde::{Deserialize, Serialize, Serializer};
use serde_json::{Value, json};

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Deserialize)]
#[serde(from = "String")]
pub enum Source {
    System,
    Flathub,
    Aur,
    /// Made here, or put there by hand.
    Other,
    /// In no list, and the AUR could not be asked yet.
    #[default]
    Unknown,
}

impl Source {
    pub fn word(self) -> &'static str {
        match self {
            Source::System => "system",
            Source::Flathub => "flathub",
            Source::Aur => "aur",
            Source::Other => "other",
            Source::Unknown => "",
        }
    }

    /// The word for a copy that is here, never empty: with it the same copy is asked for again.
    pub fn place(self) -> &'static str {
        if self == Source::Unknown { Source::Other.word() } else { self.word() }
    }
}

impl From<String> for Source {
    fn from(word: String) -> Source {
        [Source::System, Source::Flathub, Source::Aur, Source::Other].into_iter().find(|s| s.word() == word).unwrap_or_default()
    }
}

impl Serialize for Source {
    fn serialize<S: Serializer>(&self, to: S) -> Result<S::Ok, S::Error> {
        to.serialize_str(self.word())
    }
}

/// What would happen, for the question before it.
#[derive(Default, Serialize)]
pub struct Plan {
    adds: Vec<Value>,
    pub removes: Vec<String>,
    download: u64,
    size: i64,
    ask: bool,
    refuse: String,
    error: String,
}

impl Plan {
    pub fn refused(word: &str, detail: &str) -> Plan {
        let f = Fault { word: word.into(), detail: detail.into() };
        Plan { refuse: util::told(&f), error: f.word, ..Plan::default() }
    }
}

fn unseen(name: String, seen: &str) -> Result<Work, Fault> {
    if seen.is_empty() { fault("unseen", "") } else { Ok(Work::Aur(name, seen.into())) }
}

impl Source {
    /// What it calls this program; empty when it does not offer it.
    pub fn id(self, cat: &Catalog, e: &Entry) -> String {
        match self {
            Source::System => e.pkgs.iter().find(|p| cat.pkgs.is_empty() || cat.package(p).is_some()).cloned().unwrap_or_default(),
            Source::Flathub => e.flat.clone(),
            Source::Aur => e.aur.clone(),
            Source::Other | Source::Unknown => String::new(),
        }
    }

    /// One program more on top of old lists would be half an update.
    fn waits(self, l: &Local) -> bool {
        l.stale && self != Source::Flathub
    }

    pub fn install(self, l: &Local, id: String, seen: &str) -> Result<Work, Fault> {
        match self {
            // Said before the password is asked for nothing
            _ if self.waits(l) => fault("stale", ""),
            Source::System => Ok(Work::System(id)),
            Source::Flathub if l.remote == Remote::None => fault("missing", "flathub"),
            Source::Flathub => Ok(Work::Flat(id)),
            Source::Aur => unseen(id, seen),
            Source::Other | Source::Unknown => fault("gone", id),
        }
    }

    pub fn update(self, l: &Local, name: String, one: &Installed, seen: &str) -> Result<Work, Fault> {
        match self {
            Source::Flathub => Ok(Work::UpdateFlat(name, one.mine)),
            Source::Aur if self.waits(l) => fault("stale", ""),
            Source::Aur => unseen(name, seen),
            // One package alone is half an update
            Source::System | Source::Other | Source::Unknown => fault("request", "updateAll"),
        }
    }

    pub fn remove(self, l: &Local, name: String, one: &Installed, data: bool) -> Result<Work, Fault> {
        match self {
            Source::Flathub => Ok(Work::RemoveFlat(name, data, one.mine)),
            _ if l.stays(self, &name, one) => fault("protected", name),
            _ => Ok(Work::RemoveSystem(name)),
        }
    }

    pub fn plan_install(self, cat: &Catalog, l: &Local, e: &Entry, id: &str) -> Result<Plan, Fault> {
        if self.waits(l) {
            return Ok(Plan::refused("stale", ""));
        }
        match self {
            Source::System => {
                let (good, out, err) = ask("pacman", &["-Sp", "--noconfirm", "--print-format", "%n", "--", id], 30);
                if !good {
                    return Ok(Plan::refused(util::pacman(&err), &err));
                }
                let all: Vec<_> = out.lines().filter_map(|n| cat.package(n.trim())).collect();
                let adds = all.iter().filter(|p| p.name != id).map(|p| json!({"name": p.name, "size": p.size})).collect();
                Ok(Plan { adds, download: all.iter().map(|p| p.download).sum(), size: all.iter().map(|p| p.size as i64).sum(), ..Plan::default() })
            }
            Source::Flathub => {
                let more = app::slow(l, e);
                Ok(Plan { download: more.get("download").and_then(Value::as_u64).unwrap_or(0), size: more.get("size").and_then(Value::as_i64).unwrap_or(0), ..Plan::default() })
            }
            Source::Aur => {
                let p = aur::plan(cat, id)?;
                let own = p.built.iter().filter(|i| i.name != id).map(|i| json!({"name": i.name, "size": 0}));
                let needed: Vec<_> = p.needed.iter().filter_map(|n| cat.package(n)).collect();
                let adds = own.chain(needed.iter().map(|p| json!({"name": p.name, "size": p.size}))).collect();
                Ok(Plan { adds, download: needed.iter().map(|p| p.download).sum(), size: needed.iter().map(|p| p.size as i64).sum(), ask: true, ..Plan::default() })
            }
            Source::Other | Source::Unknown => fault("gone", id),
        }
    }

    pub fn plan_remove(self, l: &Local, name: &str, one: &Installed) -> Plan {
        if self == Source::Flathub {
            return Plan { size: -(one.size as i64), ask: true, ..Plan::default() };
        }
        if l.stays(self, name, one) {
            return Plan::refused("protected", "");
        }
        let (_, out, err) = ask(&helper().to_string_lossy(), &["look", name], 30);
        let look: Value = serde_json::from_str(out.trim()).unwrap_or_default();
        if look["ok"] != true {
            return Plan::refused(look["error"].as_str().unwrap_or("other"), look["detail"].as_str().unwrap_or(&err));
        }
        let all: Vec<String> = look["removes"].as_array().into_iter().flatten().filter_map(|n| Some(n.as_str()?.to_string())).collect();
        let size: u64 = all.iter().filter_map(|n| l.pkgs.get(n)).map(|p| p.size).sum();
        Plan { removes: all.into_iter().filter(|n| n != name).collect(), size: -(size as i64), ask: true, ..Plan::default() }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_word_and_its_place_are_the_same_both_ways() {
        for source in [Source::System, Source::Flathub, Source::Aur, Source::Other, Source::Unknown] {
            assert_eq!(Source::from(source.word().to_string()), source);
            assert_eq!(json!(source), json!(source.word()));
        }
        assert_eq!(serde_json::from_str::<Source>("\"snap\"").unwrap(), Source::Unknown);
    }

    #[test]
    fn nothing_is_installed_on_old_lists_or_unread() {
        let l = Local { stale: true, remote: Remote::User, ..Local::default() };
        let word = |w: Result<Work, Fault>| w.map_err(|f| f.word);
        assert_eq!(word(Source::System.install(&l, "bee".into(), "")), Err("stale".into()));
        assert_eq!(word(Source::Flathub.install(&l, "org.bee.Bee".into(), "")), Ok(Work::Flat("org.bee.Bee".into())));
        let l = Local::default();
        assert_eq!(word(Source::Aur.install(&l, "bee".into(), "")), Err("unseen".into()));
        assert_eq!(word(Source::Flathub.install(&l, "org.bee.Bee".into(), "")), Err("missing".into()));
        assert_eq!(word(Source::System.update(&l, "bee".into(), &Installed::default(), "")), Err("request".into()));
        assert_eq!(word(Source::System.remove(&l, "bee".into(), &Installed::default(), false)), Err("protected".into()));
    }
}
