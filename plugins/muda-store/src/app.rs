// SPDX-License-Identifier: GPL-3.0-or-later
//! The page of one program: its sources, its pictures, and in plain words what it may do.
use crate::{
    aur,
    catalog::{Catalog, Entry, PICTURES, categories, card},
    local::{self, Local},
    source::Source,
    util::{self, Fault, ask, fault},
};
use serde_json::{Map, Value, json};
use sha2::{Digest, Sha256};

pub fn hex(bytes: &[u8]) -> String {
    let sum = Sha256::digest(bytes);
    sum.iter().map(|b| format!("{b:02x}")).collect()
}

/// A version as people read it: without the "1:" and "-2" that only pacman needs.
pub fn short(version: &str) -> String {
    let v = version.split_once(':').filter(|(n, _)| n.chars().all(|c| c.is_ascii_digit())).map_or(version, |x| x.1);
    v.rsplit_once('-').filter(|(_, n)| n.chars().all(|c| c.is_ascii_digit() || c == '.')).map_or(v, |x| x.0).to_string()
}

/// Everybody who offers it, the best first.
pub fn sources(cat: &Catalog, l: &Local, e: &Entry, d_flat: &str) -> Vec<Value> {
    let here = l.copies(e);
    let best = here.first().map_or_else(|| l.best(e), |h| h.0);
    let one = |source: Source, name: &str, id: &str, version: &str, size: u64, verified: bool| {
        let there = here.iter().find(|h| h.0 == source);
        let (id, version, size) = there.map_or((id.to_string(), version.to_string(), size), |h| (h.1.clone(), short(&h.2.version), h.2.size));
        json!({"source": source, "name": name, "id": id, "version": version, "size": size, "installed": there.is_some(), "best": source == best, "verified": verified, "unsafe": source == Source::Aur})
    };
    let mut all = Vec::new();
    if let Some(p) = e.pkgs.iter().find_map(|p| cat.package(p)) {
        all.push(one(Source::System, "The system", &p.name, &short(&p.version), p.size, true));
    }
    if !e.flat.is_empty() {
        all.push(one(Source::Flathub, "Flathub", &e.flat, d_flat, 0, e.verified));
    }
    let made = if e.aur.is_empty() { l.foreign.get(&e.key).cloned().unwrap_or_default() } else { e.aur.clone() };
    if !made.is_empty() {
        all.push(one(Source::Aur, "Made by other users", &made, "", 0, false));
    }
    all
}

/// Everything about it that is known without the network.
pub fn page(cat: &Catalog, l: &Local, e: &Entry, info: Option<&aur::Info>) -> Value {
    let (state, source) = l.state(e);
    let d = cat.detail(e);
    let here = l.of(e);
    let mut said = card(e, state, source);
    let p = e.pkgs.iter().find_map(|p| cat.package(p));
    let offered = match source {
        Source::System => p.map(|p| p.version.clone()).unwrap_or_default(),
        Source::Flathub => d.flat_version.clone(),
        Source::Aur => info.map(|i| i.version.clone()).unwrap_or_default(),
        _ => String::new(),
    };
    let version = here.as_ref().map_or(offered, |h| h.2.version.clone());
    let entry = here.as_ref().filter(|_| l.copies(e).len() == 1).map_or_else(String::new, |(source, name, one)| match source {
        Source::Flathub => name.clone(),
        _ => local::menu_file(e, one).and_then(|f| Some(f.file_stem()?.to_string_lossy().into_owned())).unwrap_or_default(),
    });
    let newer = here.as_ref().and_then(|h| l.newer.get(&h.1)).cloned().unwrap_or_default();
    let licence = if e.licence.is_empty() { p.map(|p| p.licence.clone()).unwrap_or_default() } else { e.licence.clone() };
    let closed = licence.is_empty() || ["proprietary", "custom", "unknown", "non-free", "nonfree"].iter().any(|w| licence.to_lowercase().contains(w));
    let pictures: Vec<Value> = d.pictures.iter().enumerate().map(|(i, p)| json!({"index": i, "width": p.width, "height": p.height, "caption": p.caption})).collect();
    let more = json!({
        "about": if d.about.is_empty() { e.summary.clone() } else { d.about }, "developer": d.developer, "licence": licence.replace("LicenseRef-", ""), "free": !closed,
        "homepage": e.homepage, "version": short(&version), "newVersion": short(&newer), "released": d.news.first().map_or(0, |n| n.at),
        "download": if source == Source::System { p.map_or(0, |p| p.download) } else { 0 },
        "size": here.as_ref().map_or_else(|| if source == Source::System { p.map_or(0, |p| p.size) } else { 0 }, |h| h.2.size),
        "categories": categories(e), "open": here.is_some() && e.app, "entry": entry, "keep": here.as_ref().is_some_and(|h| l.stays(h.0, &h.1, &h.2)),
        "sandbox": source == Source::Flathub, "pictures": pictures,
        "news": d.news.iter().filter(|n| !n.text.is_empty()).map(|n| json!(n)).collect::<Vec<_>>(),
        "permissions": [], "sources": sources(cat, l, e, &d.flat_version), "aur": if source == Source::Aur { info.map_or(Value::Null, aur::Info::page) } else { Value::Null },
    });
    if let (Value::Object(a), Value::Object(b)) = (&mut said, more) {
        a.extend(b);
    }
    said
}

/// What takes a while: Flathub is asked for the size and for what the program may do; of one that is here counts what the user has changed too.
pub fn slow(l: &Local, e: &Entry) -> Map<String, Value> {
    let mut said = Map::new();
    let here = l.flats.contains_key(&e.flat);
    let (good, text, _) = if here { ask("flatpak", &["info", "--show-permissions", &e.flat], 20) } else { ask("flatpak", &["remote-info", "--cached", "--show-metadata", "flathub", &e.flat], 30) };
    if good && (here || text.contains("[Application]")) {
        said.insert("permissions".into(), json!(permissions(&text)));
        said.insert("sandbox".into(), json!(!escapes(&text)));
    }
    if !here {
        let (_, text, _) = ask("flatpak", &["remote-info", "--cached", "flathub", &e.flat], 30);
        for line in text.lines() {
            match line.trim().split_once(':') {
                Some(("Download", v)) => drop(said.insert("download".into(), json!(util::bytes(v)))),
                Some(("Installed", v)) => drop(said.insert("size".into(), json!(util::bytes(v)))),
                _ => {}
            }
        }
    }
    said
}

fn values<'a>(text: &'a str, section: &str, key: &str) -> Vec<&'a str> {
    let line = util::part(text, section).find(|(k, _)| *k == key).map_or("", |(_, value)| value);
    line.split(';').map(str::trim).filter(|v| !v.is_empty()).collect()
}

/// It can start programs outside of its sandbox, so the sandbox holds nothing.
fn escapes(text: &str) -> bool {
    let starts_others = |name: &str| ["*", "org.*", "org.freedesktop.*"].contains(&name) || ["org.freedesktop.Flatpak", "org.freedesktop.systemd1"].iter().any(|n| name.strip_prefix(n).is_some_and(|rest| rest.is_empty() || rest.starts_with('.')));
    let reaches = |(name, how): (&str, &str)| ["talk", "own"].contains(&how) && starts_others(name);
    values(text, "Context", "sockets").contains(&"session-bus") || util::part(text, "Session Bus Policy").any(reaches)
}

pub fn permissions(text: &str) -> Vec<Value> {
    let mut all: Vec<(&str, &str, &str)> = Vec::new();
    let context = |key: &str| values(text, "Context", key);
    if escapes(text) {
        all.push(("system", "Can start any program outside of its own space", "care"));
    }
    let files: Vec<&str> = context("filesystems").into_iter().filter(|f| !f.starts_with('!')).collect();
    let is = |f: &str, what: &[&str]| what.contains(&f.trim_end_matches(":ro").trim_end_matches(":rw").trim_end_matches(":create"));
    let writes = |what: &[&str]| files.iter().any(|f| is(f, what) && !f.ends_with(":ro"));
    let reads = |what: &[&str]| files.iter().any(|f| is(f, what));
    let (all_of_it, home) = (["host", "/"], ["home", "~"]);
    if writes(&all_of_it) || writes(&home) {
        all.push(("folder", "Can read and change all your files", "care"));
    } else if reads(&all_of_it) || reads(&home) {
        all.push(("folder", "Can read all your files", "care"));
    } else {
        let known = [
            ("xdg-documents", "Can use your documents"),
            ("xdg-download", "Can use your downloads"),
            ("xdg-pictures", "Can use your pictures"),
            ("xdg-music", "Can use your music"),
            ("xdg-videos", "Can use your videos"),
            ("xdg-desktop", "Can use the files on your desktop"),
        ];
        for (name, said) in known {
            if files.iter().any(|f| f.starts_with(name)) {
                all.push(("folder", said, "note"));
            }
        }
        if files.iter().any(|f| f.starts_with("/media") || f.starts_with("/run/media") || f.starts_with("/mnt")) {
            all.push(("folder", "Can use drives that you plug in", "note"));
        }
    }
    let devices = context("devices");
    if devices.contains(&"all") {
        all.push(("camera", "Can use the camera and all other devices", "care"));
    } else if devices.contains(&"input") {
        all.push(("devices", "Can use game controllers", "fine"));
    }
    let sockets = context("sockets");
    if sockets.contains(&"x11") && !sockets.contains(&"wayland") {
        all.push(("screen", "Uses the old way to draw windows, which lets it see other programs that do too", "note"));
    }
    if sockets.contains(&"system-bus") || sockets.contains(&"session-bus") {
        all.push(("system", "Can talk to all other programs", "care"));
    }
    if sockets.contains(&"ssh-auth") || sockets.contains(&"gpg-agent") {
        all.push(("system", "Can use your keys", "care"));
    }
    if sockets.contains(&"pulseaudio") {
        all.push(("sound", "Can play sound and use the microphone", "note"));
    }
    if context("shared").contains(&"network") {
        all.push(("network", "Can use the network", "fine"));
    } else {
        all.push(("safe", "Has no access to the network", "fine"));
    }
    if !all.iter().any(|a| a.0 == "folder" || a.0 == "system") {
        all.push(("safe", "Sees only the files that you open with it", "fine"));
    }
    all.into_iter().map(|(icon, text, level)| json!({"icon": icon, "text": text, "level": level})).collect()
}

/// A picture of the page, from the cache or fetched into it.
pub fn picture(cat: &Catalog, e: &Entry, index: usize, large: bool) -> Result<String, Fault> {
    let d = cat.detail(e);
    let Some(p) = d.pictures.get(index) else { return fault("gone", "") };
    let url = if large { &p.large } else { &p.small };
    if !url.starts_with(PICTURES) || url.contains("..") {
        return fault("request", url);
    }
    let folder = util::cache().join("pictures");
    let name = &hex(url.as_bytes())[..32];
    for end in ["png", "webp", "jpg"] {
        let path = folder.join(format!("{name}.{end}"));
        if path.is_file() {
            // Noted as used, so that the oldest go first
            let _ = std::fs::File::options().append(true).open(&path).and_then(|f| f.set_modified(std::time::SystemTime::now()));
            return Ok(path.to_string_lossy().into_owned());
        }
    }
    let got = util::fetch(url, 8 << 20)?;
    let end = match &got[..] {
        [0x89, b'P', b'N', b'G', ..] => "png",
        [0xff, 0xd8, 0xff, ..] => "jpg",
        [b'R', b'I', b'F', b'F', _, _, _, _, b'W', b'E', b'B', b'P', ..] => "webp",
        _ => return fault("download", "not a picture"),
    };
    let path = folder.join(format!("{name}.{end}"));
    if let Err(e) = util::write(&path, &got) {
        return fault("space", e);
    }
    Ok(path.to_string_lossy().into_owned())
}

/// Keeps the pictures under 200 MB, the oldest go.
pub fn tidy() {
    let all = std::fs::read_dir(util::cache().join("pictures")).into_iter().flatten().flatten();
    let mut all: Vec<_> = all.filter_map(|f| Some((f.metadata().ok()?.modified().ok()?, f.metadata().ok()?.len(), f.path()))).collect();
    all.sort_by_key(|f| std::cmp::Reverse(f.0));
    let mut sum = 0;
    for (_, size, path) in all {
        sum += size;
        if sum > 200 << 20 {
            let _ = std::fs::remove_file(path);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_version_is_what_people_read() {
        for (long, read) in [("1:4.2.1-2", "4.2.1"), ("26.12-1.1", "26.12"), ("128.0", "128.0"), ("5.3.0-beta1", "5.3.0-beta1"), ("", "")] {
            assert_eq!(short(long), read);
        }
    }

    #[test]
    fn permissions_are_said_in_plain_words() {
        let said = |t: &str| permissions(t).iter().map(|p| p["text"].as_str().unwrap().to_string()).collect::<Vec<_>>().join("|");
        assert!(said("[Application]\n[Context]\nshared=network;\nfilesystems=home;!~/x;\n").contains("change all your files"));
        assert!(said("[Context]\nfilesystems=host:ro;\n").contains("Can read all your files"));
        assert!(said("[Context]\nsockets=wayland;\n").contains("only the files that you open"));
        let out = "[Context]\nsockets=wayland;\n\n[Session Bus Policy]\norg.freedesktop.Flatpak=talk\n";
        for way in ["[Session Bus Policy]\norg.freedesktop.systemd1=talk\n", "[Session Bus Policy]\norg.freedesktop.*=own\n", "[Context]\nsockets=wayland;session-bus;\n"] {
            assert!(escapes(way), "{way}");
        }
        assert!(!escapes("[Session Bus Policy]\norg.freedesktop.Notifications=talk\norg.freedesktop.Flatpak=none\n"));
        assert!(escapes(out) && said(out).starts_with("Can start any program") && !said(out).contains("only the files"));
    }
}
