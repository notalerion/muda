// SPDX-License-Identifier: GPL-3.0-or-later
//! `muda-store serve`: the engine behind the window of the store. The contract is modules/store/PROTOCOL.md.
mod app;
mod aur;
mod catalog;
mod jobs;
mod local;
mod mine;
mod util;
mod world;

use catalog::{Catalog, Entry, card, categories};
use jobs::Work;
use local::{Local, Remote};
use serde::Deserialize;
use serde_json::{Value, json};
use std::{
    io::{BufRead, Write},
    process::Stdio,
    sync::Mutex,
};
use util::{Fault, ask, fault, sentence};

static OUT: Mutex<()> = Mutex::new(());
static LIST: Mutex<Vec<mine::Program>> = Mutex::new(Vec::new());

pub fn say(line: &Value) {
    let _one = OUT.lock();
    let mut out = std::io::stdout().lock();
    // The window may be gone; the work goes on to its end
    let _ = writeln!(out, "{line}").and_then(|()| out.flush());
}

#[derive(Deserialize)]
struct Home {
    /// Short names, as people say them, where the lists have a long one.
    names: std::collections::HashMap<String, String>,
    hero: Vec<Hero>,
    rows: Vec<Row>,
}

#[derive(Deserialize)]
struct Hero {
    key: String,
    line: String,
}

#[derive(Deserialize)]
struct Row {
    id: String,
    title: String,
    apps: Vec<String>,
}

pub fn short_names() -> std::collections::HashMap<String, String> {
    chosen().names
}

fn chosen() -> Home {
    serde_json::from_str(include_str!("home.json")).expect("home.json")
}

fn cards<'a>(l: &Local, all: impl IntoIterator<Item = &'a Entry>) -> Vec<Value> {
    all.into_iter().map(|e| { let (state, source) = l.state(e); card(e, state, source) }).collect()
}

fn pick<'a>(cat: &'a Catalog, keys: &[String]) -> Vec<&'a Entry> {
    keys.iter().filter_map(|k| cat.by_id.get(&catalog::norm(k)).map(|&i| &cat.entries[i])).collect()
}

fn home() -> Value {
    let (cat, l) = world::newest();
    let home = chosen();
    // Something new, with a wide picture; chosen once a day, so that it stays when it is installed
    let day = util::now() / 86400;
    let file = util::cache().join("today.json");
    let kept: (i64, Vec<String>) = std::fs::read(&file).ok().and_then(|t| serde_json::from_slice(&t).ok()).unwrap_or_default();
    let mut today = kept.1;
    if kept.0 != day || today.is_empty() {
        let fits = |h: &&Hero| pick(&cat, std::slice::from_ref(&h.key)).first().is_some_and(|e| {
            l.of(e).is_none() && cat.detail(e).pictures.first().is_some_and(|p| p.width >= 900 && p.width > p.height)
        });
        today = home.hero.iter().filter(fits).map(|h| h.key.clone()).collect();
        if !today.is_empty() {
            let first = day as usize % today.len();
            today.rotate_left(first);
            today.truncate(5);
            let _ = util::write(&file, json!([day, today]).to_string().as_bytes());
        }
    }
    let hero: Vec<Value> = today.iter().filter_map(|k| {
        let e = *pick(&cat, std::slice::from_ref(k)).first()?;
        let line = &home.hero.iter().find(|h| h.key == *k)?.line;
        Some(json!({"card": cards(&l, [e])[0], "line": line, "picture": {"key": e.key, "index": 0}}))
    }).collect();
    let rows: Vec<Value> = home.rows.iter().map(|r| json!({"id": r.id, "title": r.title, "apps": cards(&l, pick(&cat, &r.apps).into_iter().filter(|e| !e.icon.is_empty()))})).filter(|r| r["apps"] != json!([])).collect();
    json!({"hero": hero, "rows": rows})
}

fn row(id: &str, from: usize, count: usize) -> Result<Value, Fault> {
    let (cat, l) = world::both();
    let home = chosen();
    let Some(r) = home.rows.iter().find(|r| r.id == id) else { return fault("request", id) };
    let mut all = pick(&cat, &r.apps);
    let first: std::collections::HashSet<&str> = all.iter().map(|e| e.key.as_str()).collect();
    let mut rest: Vec<&Entry> = cat.entries.iter().filter(|e| !first.contains(e.key.as_str()) && categories(e).first() == Some(&r.title.as_str())).collect();
    // What its maker looks after, then the rest, each by name
    rest.sort_by(|a, b| b.verified.cmp(&a.verified).then_with(|| a.lname.cmp(&b.lname)));
    all.extend(rest);
    Ok(json!({"title": r.title, "total": all.len(), "apps": cards(&l, all.into_iter().skip(from).take(count))}))
}

fn library() -> Value {
    let (cat, l) = world::newest();
    let mut all: Vec<(Entry, &'static str)> = Vec::new();
    let mut seen = std::collections::HashSet::new();
    for (name, p) in &l.pkgs {
        let Some(&i) = cat.by_pkg.get(name) else { continue };
        // Also what came along with something else, when it is a program with a window
        if (p.asked || !l.kept.contains(name)) && seen.insert(i) {
            all.push((cat.entries[i].clone(), "system"));
        }
    }
    for e in cat.entries.iter().enumerate().filter(|(i, e)| l.flats.contains_key(&e.flat) && !seen.contains(i)).map(|x| x.1) {
        all.push((e.clone(), "flathub"));
    }
    let listed: std::collections::HashSet<&str> = cat.entries.iter().filter(|e| !e.flat.is_empty()).map(|e| e.flat.as_str()).collect();
    for id in l.flats.keys().filter(|id| !listed.contains(id.as_str())) {
        all.push((Entry { key: id.clone(), name: id.rsplit('.').next().unwrap_or(id).into(), flat: id.clone(), icon: id.clone(), app: true, ..Entry::default() }, "flathub"));
    }
    all.extend(l.foreign.keys().filter_map(|k| Some((world::entry(&cat, &l, k)?, "aur"))));
    all.extend(l.more.iter().filter(|e| e.app).map(|e| (e.clone(), "")));
    all.sort_by_key(|(e, _)| util::fold(&e.name));
    let rows: Vec<Value> = all.iter().filter_map(|(e, _)| {
        let (source, name, one) = l.of(e)?;
        let mut c = cards(&l, [e]).remove(0);
        let more = json!({"version": app::short(&one.version), "newVersion": app::short(l.newer.get(&name).map_or("", |v| v)), "size": one.size, "at": one.at, "open": e.app,
                          "keep": l.stays(source, &name, &one)});
        if let (Value::Object(a), Value::Object(b)) = (&mut c, more) {
            a.extend(b);
        }
        Some(c)
    }).collect();
    json!({"apps": rows, "updates": l.newer.len()})
}

/// The entry, where it would come from, and its name there.
fn target(cat: &Catalog, l: &Local, r: &Value) -> Result<(Entry, String, String), Fault> {
    let key = r["key"].as_str().unwrap_or("");
    let Some(e) = world::entry(cat, l, key) else { return fault("gone", key) };
    let source = r["source"].as_str().filter(|s| !s.is_empty()).unwrap_or(l.best(&e)).to_string();
    let id = match source.as_str() {
        "system" => e.pkgs.iter().find(|p| cat.pkgs.is_empty() || cat.package(p).is_some()).cloned().unwrap_or_default(),
        "flathub" => e.flat.clone(),
        "aur" => e.aur.clone(),
        _ => String::new(),
    };
    if id.is_empty() { fault("gone", key) } else { Ok((e, source, id)) }
}

fn plan(r: &Value) -> Result<Value, Fault> {
    let (cat, l) = world::newest();
    let said = |adds: Vec<Value>, removes: Vec<String>, download: u64, size: i64, ask: bool, f: Option<Fault>| {
        let refuse = f.as_ref().map(util::told).unwrap_or_default();
        let word = f.map(|f| f.word).unwrap_or_default();
        json!({"adds": adds, "removes": removes, "download": download, "size": size, "ask": ask, "refuse": refuse, "error": word})
    };
    if r["verb"] == "remove" {
        let Some(e) = world::entry(&cat, &l, r["key"].as_str().unwrap_or("")) else { return fault("gone", "") };
        let Some((source, name, one)) = l.of(&e) else { return fault("gone", "") };
        if source == "flathub" {
            return Ok(said(vec![], vec![], 0, -(one.size as i64), true, None));
        }
        if l.stays(source, &name, &one) {
            return Ok(said(vec![], vec![], 0, 0, false, Some(Fault { word: "protected".into(), detail: String::new() })));
        }
        let (_, out, err) = ask(&local::helper().to_string_lossy(), &["look", &name], 30);
        let look: Value = serde_json::from_str(out.trim()).unwrap_or_default();
        if look["ok"] != true {
            let word = look["error"].as_str().unwrap_or("other").to_string();
            let detail = look["detail"].as_str().unwrap_or(&err).to_string();
            return Ok(said(vec![], vec![], 0, 0, false, Some(Fault { word, detail })));
        }
        let all: Vec<String> = look["removes"].as_array().into_iter().flatten().filter_map(|n| Some(n.as_str()?.to_string())).collect();
        let size: u64 = all.iter().filter_map(|n| l.pkgs.get(n)).map(|p| p.size).sum();
        return Ok(said(vec![], all.into_iter().filter(|n| *n != name).collect(), 0, -(size as i64), true, None));
    }
    let (e, source, id) = target(&cat, &l, r)?;
    if l.stale && source != "flathub" {
        return Ok(said(vec![], vec![], 0, 0, false, Some(Fault { word: "stale".into(), detail: String::new() })));
    }
    match source.as_str() {
        "system" => {
            let (good, out, err) = ask("pacman", &["-Sp", "--noconfirm", "--print-format", "%n", "--", &id], 30);
            if !good {
                let word = util::pacman(&err);
                return Ok(said(vec![], vec![], 0, 0, false, Some(Fault { word: word.into(), detail: err })));
            }
            let all: Vec<_> = out.lines().filter_map(|n| cat.package(n.trim())).collect();
            let adds = all.iter().filter(|p| p.name != id).map(|p| json!({"name": p.name, "size": p.size})).collect();
            Ok(said(adds, vec![], all.iter().map(|p| p.download).sum(), all.iter().map(|p| p.size as i64).sum(), false, None))
        }
        "flathub" => {
            let more = app::slow(&l, &e);
            Ok(said(vec![], vec![], more.get("download").and_then(Value::as_u64).unwrap_or(0), more.get("size").and_then(Value::as_i64).unwrap_or(0), false, None))
        }
        _ => {
            let p = aur::plan(&cat, &id)?;
            let own = p.built.iter().filter(|i| i.name != id).map(|i| json!({"name": i.name, "size": 0}));
            let needed: Vec<_> = p.needed.iter().filter_map(|n| cat.package(n)).collect();
            let adds = own.chain(needed.iter().map(|p| json!({"name": p.name, "size": p.size}))).collect();
            Ok(said(adds, vec![], needed.iter().map(|p| p.download).sum(), needed.iter().map(|p| p.size as i64).sum(), true, None))
        }
    }
}

fn change(verb: &str, r: &Value) -> Result<Value, Fault> {
    let (cat, l) = world::newest();
    let seen = r["seen"].as_str().unwrap_or("").to_string();
    if verb == "updateAll" {
        return Ok(json!({"job": jobs::add(None, verb, Work::All)?}));
    }
    if verb == "install" {
        let (e, source, id) = target(&cat, &l, r)?;
        let work = match source.as_str() {
            // Said before the password is asked for nothing
            "system" | "aur" if l.stale => return fault("stale", ""),
            "system" => Work::System(id),
            "flathub" if l.remote == Remote::None => return fault("missing", "flathub"),
            "flathub" => Work::Flat(id),
            _ if seen.is_empty() => return fault("unseen", ""),
            _ => Work::Aur(id, seen),
        };
        return Ok(json!({"job": jobs::add(Some(&e), verb, work)?}));
    }
    let key = r["key"].as_str().unwrap_or("");
    let Some((e, (source, name, one))) = world::entry(&cat, &l, key).and_then(|e| Some((e.clone(), l.of(&e)?))) else { return fault("gone", key) };
    let work = match (verb, source) {
        ("remove", "flathub") => Work::RemoveFlat(name, r["data"] == true, one.mine),
        ("remove", _) if l.stays(source, &name, &one) => return fault("protected", name),
        ("remove", _) => Work::RemoveSystem(name),
        ("update", "flathub") => Work::UpdateFlat(name, one.mine),
        ("update", "aur") if l.stale => return fault("stale", ""),
        ("update", "aur") if seen.is_empty() => return fault("unseen", ""),
        ("update", "aur") => Work::Aur(name, seen),
        // One package alone is half an update
        _ => return fault("request", "updateAll"),
    };
    Ok(json!({"job": jobs::add(Some(&e), verb, work)?}))
}

fn open(key: &str) -> Result<Value, Fault> {
    let (cat, l) = world::newest();
    let Some((e, (source, name, one))) = world::entry(&cat, &l, key).and_then(|e| Some((e.clone(), l.of(&e)?))) else { return fault("gone", key) };
    let mut args: Vec<String> = Vec::new();
    if source == "flathub" {
        args.extend(["flatpak".into(), "run".into(), name]);
    } else {
        let own = [util::data().join("applications"), "/usr/local/share/applications".into(), "/usr/share/applications".into()];
        let file = own.iter().map(|f| f.join(&e.desktop)).find(|p| !e.desktop.is_empty() && !e.desktop.contains('/') && p.is_file());
        let Some(file) = file.or_else(|| local::desktops(&one).into_iter().next()) else { return fault("gone", name) };
        args.extend(["gio".into(), "launch".into(), file.to_string_lossy().into_owned()]);
    }
    let mut c = std::process::Command::new("setsid");
    c.arg("-f").args(&args).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).current_dir(util::home_dir());
    // These are meant for the window of the store
    for name in std::env::vars_os().map(|v| v.0).filter(|n| n.to_string_lossy().starts_with("MUDA_STORE") || n == "QT_QUICK_CONTROLS_STYLE" || n.to_string_lossy().starts_with("QS_")) {
        c.env_remove(name);
    }
    match c.status() {
        Ok(s) if s.success() => Ok(json!({})),
        _ => fault("missing", "util-linux"),
    }
}

fn text(r: &Value, name: &str) -> String {
    r[name].as_str().unwrap_or("").to_string()
}

fn texts(r: &Value, name: &str) -> Vec<String> {
    r[name].as_array().into_iter().flatten().filter_map(|t| Some(t.as_str()?.to_string())).collect()
}

fn number(r: &Value, name: &str, other: usize) -> usize {
    r[name].as_u64().map_or(other, |n| n as usize)
}

fn answer(r: &Value) -> Result<Value, Fault> {
    let key = text(r, "key");
    // One of the AUR that no search brought, such as from a list of another computer
    if let Some(name) = key.strip_prefix("aur:").filter(|n| catalog::is_pkg(n) && ["app", "script", "plan", "install"].contains(&r["do"].as_str().unwrap_or("")) && world::info(n).is_none()) {
        let (_, l) = world::both();
        if !l.pkgs.contains_key(name) {
            aur::info(&[name.to_string()])?.into_iter().for_each(world::learn);
        }
    }
    match r["do"].as_str().unwrap_or("") {
        "hello" => {
            let ready = world::ready();
            let there = |p: &str| util::has(p);
            let lists_at = ["core", "extra"].iter().map(|n| util::mtime(format!("/var/lib/pacman/sync/{n}.db"))).max();
            let mut said = json!({"protocol": 1, "ready": ready, "updates": 0, "stale": false,
                "sources": {"system": there("pacman"), "flathub": there("flatpak") && catalog::flathub().is_some(), "aur": there("makepkg") && there("bwrap")},
                "listsAt": lists_at});
            if ready {
                let (_, l) = world::both();
                said["updates"] = json!(l.newer.len());
                said["stale"] = json!(l.stale);
                said["sources"]["flathub"] = json!(l.remote != Remote::None);
            }
            Ok(said)
        }
        "home" => Ok(home()),
        "row" => row(&text(r, "row"), number(r, "from", 0), number(r, "count", 60)),
        "search" => {
            let (cat, l) = world::both();
            let (total, found) = cat.search(&text(r, "text"), &l.more, number(r, "count", 60));
            Ok(json!({"text": r["text"], "total": total, "apps": cards(&l, &found)}))
        }
        "searchAur" => {
            let (cat, l) = world::both();
            let found = world::found(&cat, &l, aur::search(&text(r, "text"))?);
            Ok(json!({"text": r["text"], "total": found.len(), "apps": cards(&l, found.iter().take(number(r, "count", 60)))}))
        }
        "app" => {
            let (cat, l) = world::newest();
            let Some(e) = world::entry(&cat, &l, &key) else { return fault("gone", key) };
            let source = l.state(&e).1;
            let said = app::page(&cat, &l, &e, world::info(&e.aur).as_ref());
            if source == "flathub" || source == "aur" && said["aur"].is_null() {
                std::thread::spawn(move || {
                    let mut more = serde_json::Map::new();
                    if source == "flathub" {
                        more = app::slow(&l, &e);
                    } else if let Some(i) = aur::info(std::slice::from_ref(&e.aur)).ok().and_then(|mut i| i.pop()) {
                        more.insert("aur".into(), i.page());
                        world::learn(i);
                    }
                    if !more.is_empty() {
                        more.insert("event".into(), json!("more"));
                        more.insert("key".into(), json!(e.key));
                        say(&Value::Object(more));
                    }
                });
            }
            Ok(said)
        }
        "picture" => {
            let (cat, l) = world::both();
            let Some(e) = world::entry(&cat, &l, &key) else { return fault("gone", key) };
            Ok(json!({"path": app::picture(&cat, &e, number(r, "index", 0), r["size"] == "large")?}))
        }
        "plan" => plan(r),
        verb @ ("install" | "remove" | "update" | "updateAll") => change(verb, r),
        "cancel" => {
            jobs::cancel(r["job"].as_u64().unwrap_or(0));
            Ok(json!({}))
        }
        "clear" => {
            jobs::clear();
            Ok(json!({}))
        }
        "jobs" => Ok(json!({"jobs": jobs::list()})),
        "library" => Ok(library()),
        "open" => open(&key),
        "script" => {
            let (cat, l) = world::both();
            let Some(e) = world::entry(&cat, &l, &key).filter(|e| !e.aur.is_empty()) else { return fault("gone", key) };
            aur::script(&cat, &e.aur)
        }
        "mine" => {
            let (cat, l) = world::newest();
            Ok(mine::mine(&cat, &l))
        }
        "export" => {
            let (cat, l) = world::newest();
            mine::export(&cat, &l, &text(r, "path"), &texts(r, "without"), r["replace"] == true)
        }
        "import" => {
            let (cat, l) = world::newest();
            let (all, said) = mine::import(&cat, &l, &text(r, "path"))?;
            *LIST.lock().unwrap() = all;
            Ok(said)
        }
        "installList" => {
            let (cat, l) = world::newest();
            Ok(mine::install(&cat, &l, &LIST.lock().unwrap(), &texts(r, "refs")))
        }
        "refresh" => {
            let (good, _, err) = ask("flatpak", &["update", "--appstream", "flathub"], 120);
            let updates = util::modules().join("updates/updates.py");
            let looked = !updates.is_file() || ask("python3", &["-I", &updates.to_string_lossy(), "look"], 300).0;
            world::again();
            if good || looked { Ok(json!({})) } else { fault("offline", err) }
        }
        other => fault("request", other),
    }
}

extern "C" fn end(_: libc::c_int) {
    // The input ends, and with it the program, in order
    unsafe { libc::close(0) };
}

fn main() {
    if std::env::args().nth(1).as_deref() != Some("serve") {
        eprintln!("muda-store serve    one JSON object a line in and out, see modules/store/PROTOCOL.md");
        std::process::exit(2);
    }
    // Every thread would keep a store of memory of its own
    unsafe { libc::mallopt(libc::M_ARENA_MAX, 2) };
    for signal in [libc::SIGTERM, libc::SIGHUP, libc::SIGINT] {
        unsafe { libc::signal(signal, end as *const () as libc::sighandler_t) };
    }
    std::thread::spawn(jobs::work);
    std::thread::spawn(app::tidy);
    std::thread::spawn(aur::clear_leftovers);
    let own = ["LC_ALL", "LC_MESSAGES", "LANG"].iter().filter_map(|n| std::env::var(n).ok()).find(|v| !v.is_empty()).unwrap_or_default();
    for line in std::io::stdin().lock().lines().map_while(Result::ok) {
        let Ok(r) = serde_json::from_str::<Value>(&line) else { continue };
        let asked = text(&r, "lang");
        world::start(&asked, &own);
        std::thread::spawn(move || {
            let mut said = match answer(&r) {
                Ok(v) => v,
                Err(f) => json!({"ok": false, "error": f.word, "text": util::told(&f), "detail": f.detail.chars().take(3000).collect::<String>()}),
            };
            said["id"] = r["id"].clone();
            if said.get("ok").is_none() {
                said["ok"] = json!(true);
            }
            say(&said);
        });
    }
    jobs::close();
}
