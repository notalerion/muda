// SPDX-License-Identifier: GPL-3.0-or-later
//! Programs that are new since the last look and can open a type that already had one.
//!
//!   muda-core openers    { ok, new: [{ id, name }] }. The first time it only writes down what there is.

use crate::{desktop, util};
use serde_json::{json, Value};
use std::collections::{BTreeMap, BTreeSet, HashSet};
use std::path::Path;
use std::process::ExitCode;

fn programs() -> BTreeMap<String, (String, Vec<String>)> {
    let mut out = BTreeMap::new();
    for folder in std::iter::once(util::data_home()).chain(util::shared_data()) {
        let folder = folder.join("applications");
        for file in desktop::files(&folder) {
            let Some(entry) = std::fs::read(&file).ok().and_then(|b| desktop::entry(&util::text(b), &['=', ':'], &['#', ';'])) else { continue };
            let is = |key: &str| entry.get(key).is_some_and(|v| v == "true");
            let types = if is("NoDisplay") || is("Hidden") {
                vec![]
            } else {
                entry.get("MimeType").map_or(vec![], |m| m.split(';').filter(|t| !t.is_empty()).map(str::to_owned).collect())
            };
            let name = entry.get("Name").cloned().unwrap_or_else(|| file.file_stem().unwrap_or_default().to_string_lossy().into_owned());
            out.entry(desktop::ident(&file, &folder)).or_insert((name, types));
        }
    }
    out
}

fn keep(file: &Path, ids: &BTreeSet<&String>) -> std::io::Result<()> {
    std::fs::create_dir_all(file.parent().unwrap_or(Path::new("/")))?;
    util::replace(file, json!(ids).to_string().as_bytes(), 0o666)
}

pub fn main() -> ExitCode {
    let file = util::state_home().join("muda/openers.json");
    let now = programs();
    let known: Option<BTreeSet<String>> = serde_json::from_str(&util::read(&file)).ok();
    let mut new: Vec<Value> = vec![];
    if let Some(known) = &known {
        let before: HashSet<&String> = now.iter().filter(|(id, _)| known.contains(*id)).flat_map(|(_, (_, types))| types).collect();
        new = now
            .iter()
            .filter(|(id, (_, types))| !known.contains(*id) && types.iter().any(|t| before.contains(t)))
            .map(|(id, (name, _))| json!({ "id": id, "name": name }))
            .collect();
    }
    if known.as_ref().is_none_or(|k| now.keys().any(|id| !k.contains(id))) {
        // Programs that went away stay known: an update takes them away for a moment
        let all: BTreeSet<&String> = now.keys().chain(known.iter().flatten()).collect();
        if let Err(e) = keep(&file, &all) {
            return util::answer(Err(e));
        }
    }
    util::answer(Ok::<_, String>(json!({ "ok": true, "new": new })))
}
