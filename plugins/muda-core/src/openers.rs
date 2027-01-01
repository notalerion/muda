// SPDX-License-Identifier: GPL-3.0-or-later
//! Programs that are new since the last look and can open a type that already had one, and what opens the common kinds.
//!
//!   muda-core openers [JOBS]         { ok, new: [{ id, name }] }. The first time it only writes down what there is.
//!                                    JOBS (shell/assets/programs.json) names the common kinds: whoever opens one goes on doing so
//!                                    when others come, by a list of ours behind every choice of the person and of the style
//!   muda-core openers JOBS can ID    { ok, jobs: [{ job, kinds }] }: the common jobs this program could take from another one
//!
//! New: looked at the order of https://specifications.freedesktop.org/mime-apps-spec/latest/ and at InitialPreference of KDE

use crate::{desktop, util};
use serde_json::{json, Value};
use std::cmp::Reverse;
use std::collections::{BTreeMap, BTreeSet, HashMap, HashSet};
use std::path::{Path, PathBuf};
use std::process::ExitCode;

const COMMON: [&str; 7] = ["photos", "pdf", "text-editor", "video", "music", "web-browser", "mail"];
const WEB: &str = "x-scheme-handler/https";
const USUAL_PREFERENCE: i32 = 1;

struct Program {
    name: String,
    types: Vec<String>,
    preference: i32,
}

impl Program {
    fn opens(&self, kind: &str) -> bool {
        self.types.iter().any(|t| t == kind)
    }

    fn is_browser_beside_its_job(&self, kind: &str) -> bool {
        self.opens(WEB) && !matches!(kind, WEB | "x-scheme-handler/http" | "text/html" | "application/xhtml+xml")
    }
}

type Programs = BTreeMap<String, Program>;
type Lines = HashMap<String, Vec<String>>;

fn words(value: &str) -> Vec<String> {
    value.split(';').map(str::trim).filter(|t| !t.is_empty()).map(str::to_owned).collect()
}

fn programs() -> Programs {
    let mut out = BTreeMap::new();
    for folder in std::iter::once(util::data_home()).chain(util::shared_data()) {
        let folder = folder.join("applications");
        for file in desktop::files(&folder) {
            let Some(entry) = desktop::entry(&file) else { continue };
            let is = |key: &str| entry.get(key).is_some_and(|v| v == "true");
            let types = if is("NoDisplay") || is("Hidden") { vec![] } else { entry.get("MimeType").map_or(vec![], |m| words(m)) };
            let name = entry.get("Name").cloned().unwrap_or_else(|| file.file_stem().unwrap_or_default().to_string_lossy().into_owned());
            let preference = entry.get("InitialPreference").and_then(|p| p.parse().ok()).unwrap_or(USUAL_PREFERENCE);
            out.entry(desktop::ident(&file, &folder)).or_insert(Program { name, types, preference });
        }
    }
    out
}

fn programs_by_type(text: &str, section: &str) -> Lines {
    desktop::section(text, section).into_iter().map(|(kind, ids)| (kind, words(&ids))).collect()
}

fn defaults(folders: &[PathBuf]) -> Lines {
    let desktops = util::var("XDG_CURRENT_DESKTOP").unwrap_or_default().to_lowercase();
    let names: Vec<String> = desktops.split(':').filter(|d| !d.is_empty()).map(|d| format!("{d}-mimeapps.list")).chain(["mimeapps.list".into()]).collect();
    let mut out = Lines::new();
    for file in folders.iter().flat_map(|folder| names.iter().map(move |name| folder.join(name))) {
        for (kind, ids) in programs_by_type(&util::read(file), "Default Applications") {
            out.entry(kind).or_default().extend(ids);
        }
    }
    out
}

fn first(lines: &Lines, kind: &str, suits: impl Fn(&String) -> bool) -> Option<String> {
    lines.get(kind)?.iter().find(|id| suits(id)).cloned()
}

struct Lists {
    ours: PathBuf,
    kept: Lines,
    asked_before_ours: Lines,
    asked_after_ours: Lines,
    added: Lines,
    removed: Lines,
}

impl Lists {
    fn read() -> Self {
        let home = util::data_home();
        let folder = home.join("muda/openers/applications");
        let style = home.join("muda/apps/current/applications");
        let shared = util::shared_data().into_iter().map(|d| d.join("applications")).filter(|d| *d != folder);
        let (of_style, behind): (Vec<_>, Vec<_>) = shared.partition(|d| *d == style);
        let config = util::xdg("XDG_CONFIG_HOME", ".config");
        let before: Vec<_> = std::iter::once(config.clone()).chain(util::folders("XDG_CONFIG_DIRS", "/etc/xdg")).chain([home.join("applications")]).chain(of_style).collect();
        let own = util::read(config.join("mimeapps.list"));
        let ours = folder.join("mimeapps.list");
        Lists {
            kept: programs_by_type(&util::read(&ours), "Default Applications"),
            ours,
            asked_before_ours: defaults(&before),
            asked_after_ours: defaults(&behind),
            added: programs_by_type(&own, "Added Associations"),
            removed: programs_by_type(&own, "Removed Associations"),
        }
    }

    fn opener(&self, kind: &str, now: &Programs) -> Option<String> {
        [&self.asked_before_ours, &self.kept, &self.asked_after_ours].into_iter().find_map(|lines| first(lines, kind, |id| now.contains_key(id)))
    }
}

struct Job {
    name: &'static str,
    kinds: Vec<String>,
    best_first: Vec<String>,
}

fn common_jobs(file: &str) -> Vec<Job> {
    let all: Value = serde_json::from_str(&util::read(file)).unwrap_or_default();
    let job = |name: &'static str| {
        let job = &all["roles"][name];
        let kinds = job["types"].as_array().into_iter().flatten().filter_map(|t| t.as_str().map(str::to_owned)).collect();
        let programs = job["programs"].as_array().into_iter().flatten().filter_map(|p| p["id"].as_str()).map(|id| format!("{id}.desktop")).collect();
        Job { name, kinds, best_first: programs }
    };
    COMMON.into_iter().map(job).collect()
}

/// Nobody has a say yet: the best one Muda knows, then the one that KDE takes. Ours come and go with the style
fn choose(kind: &str, job: &Job, now: &Programs, suits: impl Fn(&String) -> bool) -> Option<String> {
    let able = |id: &str, p: &Program| !id.starts_with("muda-") && suits(&id.to_owned()) && p.opens(kind) && !(job.name == "mail" && p.is_browser_beside_its_job(kind));
    let known = job.best_first.iter().find(|id| now.get(*id).is_some_and(|p| able(id, p)));
    known.cloned().or_else(|| now.iter().filter(|(id, p)| able(id, p)).min_by_key(|(_, p)| (p.is_browser_beside_its_job(kind), Reverse(p.preference))).map(|(id, _)| id.clone()))
}

fn keeps(kind: &str, job: &Job, now: &Programs, lists: &Lists) -> Vec<String> {
    let removed = lists.removed.get(kind);
    let suits = |id: &String| now.contains_key(id) && !removed.is_some_and(|r| r.contains(id));
    if let Some(id) = first(&lists.added, kind, suits) {
        return vec![id];
    }
    let next = first(&lists.kept, kind, suits).or_else(|| first(&lists.asked_after_ours, kind, suits)).or_else(|| choose(kind, job, now, suits));
    match lists.kept.get(kind).map_or(&[][..], Vec::as_slice) {
        // An update takes a program away for a moment: its place is held until the look after this one
        [gone] if !now.contains_key(gone) => std::iter::once(gone.clone()).chain(next).collect(),
        _ => next.into_iter().collect(),
    }
}

fn keep_openers(jobs: &[Job], now: &Programs, lists: &Lists) -> std::io::Result<()> {
    let lines: BTreeMap<&String, Vec<String>> =
        jobs.iter().flat_map(|job| job.kinds.iter().map(move |kind| (kind, keeps(kind, job, now, lists)))).filter(|(_, ids)| !ids.is_empty()).collect();
    let text = lines.iter().fold("[Default Applications]\n".to_owned(), |text, (kind, ids)| text + &format!("{kind}={};\n", ids.join(";")));
    if lines.is_empty() || text == util::read(&lists.ours) {
        return Ok(());
    }
    std::fs::create_dir_all(lists.ours.parent().unwrap_or(Path::new("/")))?;
    util::replace(&lists.ours, text.as_bytes(), 0o666)
}

fn can(id: &str, jobs: &[Job], now: &Programs, lists: &Lists) -> Value {
    let Some(program) = now.get(id) else { return json!({ "ok": true, "jobs": [] }) };
    let offers = jobs.iter().filter_map(|job| {
        let main = job.kinds.first()?;
        let taken = lists.opener(main, now).is_some_and(|by| by != id);
        let kinds: Vec<&String> = job.kinds.iter().filter(|k| program.opens(k)).collect();
        (taken && program.opens(main) && !program.is_browser_beside_its_job(main)).then(|| json!({ "job": job.name, "kinds": kinds }))
    });
    json!({ "ok": true, "jobs": offers.collect::<Vec<_>>() })
}

fn keep_known(file: &Path, ids: &BTreeSet<&String>) -> std::io::Result<()> {
    std::fs::create_dir_all(file.parent().unwrap_or(Path::new("/")))?;
    util::replace(file, json!(ids).to_string().as_bytes(), 0o666)
}

fn look(jobs: &[Job], now: &Programs) -> std::io::Result<Value> {
    if !jobs.is_empty() {
        keep_openers(jobs, now, &Lists::read())?;
    }
    let file = util::state_home().join("muda/openers.json");
    let known: Option<BTreeSet<String>> = serde_json::from_str(&util::read(&file)).ok();
    let mut new: Vec<Value> = vec![];
    if let Some(known) = &known {
        let before: HashSet<&String> = now.iter().filter(|(id, _)| known.contains(*id)).flat_map(|(_, p)| &p.types).collect();
        new = now
            .iter()
            .filter(|(id, p)| !known.contains(*id) && p.types.iter().any(|t| before.contains(t)))
            .map(|(id, p)| json!({ "id": id, "name": p.name }))
            .collect();
    }
    if known.as_ref().is_none_or(|k| now.keys().any(|id| !k.contains(id))) {
        // Programs that went away stay known: an update takes them away for a moment
        let all: BTreeSet<&String> = now.keys().chain(known.iter().flatten()).collect();
        keep_known(&file, &all)?;
    }
    Ok(json!({ "ok": true, "new": new }))
}

pub fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(2).collect();
    let jobs = args.first().map_or(vec![], |file| common_jobs(file));
    let now = programs();
    match args.get(1..).unwrap_or_default() {
        [word, id] if word == "can" => util::answer(Ok::<_, String>(can(&format!("{id}.desktop"), &jobs, &now, &Lists::read()))),
        _ => util::answer(look(&jobs, &now)),
    }
}
