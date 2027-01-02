// SPDX-License-Identifier: GPL-3.0-or-later
//! All programs that are offered, one entry for each, whoever offers it. Read once from the lists of the system and of
//! Flathub, and kept as one small file with what a search needs and one with the long texts, which are read one at a time.
use crate::source::Source;
use crate::util::{self, ask, fold, has};
use roxmltree::{Document, Node};
use serde::{Deserialize, Serialize};
use serde_json::json;
use std::{
    collections::HashMap,
    fs::{self, File},
    io::{Read, Seek, SeekFrom, Write},
    path::{Path, PathBuf},
};

const FORMAT: u32 = 2;
const OFFERED: usize = 3;
/// The part of a list's address that its pictures come from. The system's list only names pictures on servers of strangers.
pub const PICTURES: &str = "https://dl.flathub.org/";
const KINDS: [&str; 4] = ["desktop-application", "desktop", "console-application", "web-application"];

#[derive(Clone, Debug, Default, Serialize, Deserialize)]
pub struct Entry {
    pub key: String,
    pub name: String,
    pub summary: String,
    pub icon: String,
    /// It has a window; otherwise a command, a library, a font.
    pub app: bool,
    pub verified: bool,
    /// Packages of the system that have it, the preferred one first.
    pub pkgs: Vec<String>,
    /// Its id at Flathub.
    pub flat: String,
    /// Its name in the AUR, known only after a search there or when it is installed.
    #[serde(skip)]
    pub aur: String,
    /// What the menu starts.
    pub desktop: String,
    pub cats: Vec<String>,
    /// More words to be found by, in lower case.
    pub words: String,
    pub licence: String,
    pub homepage: String,
    /// Where its long texts are.
    pub at: (u64, u32),
    #[serde(skip)]
    pub opens: Vec<String>,
    #[serde(skip)]
    pub lname: String,
    #[serde(skip)]
    pub lsum: String,
}

#[derive(Clone, Debug, Default, Serialize, Deserialize)]
pub struct Pkg {
    pub name: String,
    pub repo: String,
    pub version: String,
    pub desc: String,
    pub url: String,
    pub licence: String,
    pub provides: Vec<String>,
    pub download: u64,
    pub size: u64,
    pub built: i64,
}

#[derive(Clone, Debug, Default, Serialize, Deserialize)]
pub struct Picture {
    pub small: String,
    pub large: String,
    pub width: u32,
    pub height: u32,
    pub caption: String,
}

#[derive(Clone, Debug, Default, Serialize, Deserialize)]
pub struct News {
    pub version: String,
    pub at: i64,
    pub text: String,
}

/// The long texts of one entry.
#[derive(Clone, Debug, Default, Serialize, Deserialize)]
pub struct Detail {
    pub about: String,
    pub developer: String,
    pub pictures: Vec<Picture>,
    pub news: Vec<News>,
    /// What is new at Flathub, when the entry is also in the system's list
    pub flat_version: String,
}

#[derive(Default, Serialize, Deserialize)]
pub struct Catalog {
    pub format: u32,
    pub lang: String,
    pub stamp: String,
    pub entries: Vec<Entry>,
    pub pkgs: Vec<Pkg>,
    #[serde(skip)]
    pub by_id: HashMap<String, usize>,
    #[serde(skip)]
    pub by_slug: HashMap<String, usize>,
    #[serde(skip)]
    pub by_pkg: HashMap<String, usize>,
    #[serde(skip)]
    pub pkg: HashMap<String, usize>,
    #[serde(skip)]
    pub icons: crate::icons::CatalogIcons,
}

/// One component of a list, before entries that are the same are put together.
#[derive(Default)]
struct Found {
    entry: Entry,
    ids: Vec<String>,
    detail: Detail,
}

// --- Where the lists are ---

fn swcatalog_roots() -> [PathBuf; 4] {
    ["/usr/share/swcatalog", "/var/cache/swcatalog", "/usr/share/app-info", "/var/cache/app-info"].map(PathBuf::from)
}

fn swcatalog_icon_dirs() -> Vec<PathBuf> {
    let mut dirs: Vec<PathBuf> = swcatalog_roots()
        .into_iter()
        .flat_map(|r| fs::read_dir(r.join("icons")).into_iter().flatten().flatten())
        .map(|e| e.path())
        .filter(|p| p.is_dir())
        .collect();
    let rank = |p: &Path| match p.file_name().and_then(|n| n.to_str()).unwrap_or("") {
        "archlinux-arch-core" => 0,
        "archlinux-arch-extra" => 1,
        "archlinux-arch-multilib" => 2,
        _ => 3,
    };
    dirs.sort_by(|a, b| rank(a).cmp(&rank(b)).then_with(|| a.cmp(b)));
    dirs
}

/// The newest list of Flathub, of the system or of the user.
pub fn flathub() -> Option<PathBuf> {
    let arch = std::env::consts::ARCH;
    [PathBuf::from("/var/lib/flatpak"), util::data().join("flatpak")]
        .into_iter()
        .map(|p| p.join(format!("appstream/flathub/{arch}/active")))
        .find(|p| p.join("appstream.xml.gz").is_file())
}

fn lists() -> Vec<PathBuf> {
    let mut seen = std::collections::HashSet::new();
    let mut found: Vec<PathBuf> = swcatalog_roots()
        .into_iter()
        .flat_map(|r| [r.join("xml"), r.join("xmls")])
        .flat_map(|d| fs::read_dir(d).into_iter().flatten().flatten())
        .map(|f| f.path())
        .filter(|p| p.to_string_lossy().ends_with(".xml.gz") || p.extension().is_some_and(|e| e == "xml"))
        .filter(|p| seen.insert(p.file_name().unwrap_or_default().to_os_string()))
        .collect();
    found.sort();
    found
}

/// Changes whenever one of the lists did.
pub fn stamp() -> String {
    let dbs = fs::read_dir("/var/lib/pacman/sync").into_iter().flatten().flatten().map(|f| f.path()).filter(|p| p.extension().is_some_and(|e| e == "db"));
    let mut all: Vec<PathBuf> = dbs.chain(lists()).chain(swcatalog_icon_dirs()).collect();
    all.sort();
    all.push("/etc/pacman.conf".into());
    let flat = flathub().and_then(|p| fs::read_link(&p).ok()).unwrap_or_default();
    let times: Vec<String> = all.iter().map(|p| format!("{}:{}", p.file_name().unwrap_or_default().to_string_lossy(), util::mtime(p))).collect();
    format!("{} {}", times.join(" "), flat.display())
}

// --- Reading ---

fn read(path: &Path) -> String {
    let Ok(file) = File::open(path) else { return String::new() };
    let mut all = Vec::new();
    // Longer than any list there is, so that a wrong one cannot fill the memory
    let most = 400 << 20;
    let _ = if path.extension().is_some_and(|e| e == "gz") {
        flate2::read::MultiGzDecoder::new(file).take(most).read_to_end(&mut all)
    } else {
        file.take(most).read_to_end(&mut all)
    };
    String::from_utf8(all).unwrap_or_else(|e| String::from_utf8_lossy(e.as_bytes()).into_owned())
}

fn pieces(xml: &str) -> Vec<&str> {
    let mut found = Vec::new();
    let mut rest = xml;
    while let Some(start) = rest.find("<component ") {
        let Some(end) = rest[start..].find("</component>") else { break };
        found.push(&rest[start..start + end + 12]);
        rest = &rest[start + end + 12..];
    }
    found
}

/// Which translations fit, the best first. Portuguese of Portugal falls back on that of Brazil, and so on.
pub fn languages(lang: &str) -> Vec<String> {
    let full = lang.split(['.', '@']).next().unwrap_or("").replace('-', "_");
    let short = full.split('_').next().unwrap_or("").to_string();
    if short.is_empty() || short == "C" || short == "POSIX" || short == "en" {
        return Vec::new();
    }
    vec![full, short]
}

fn lang_of<'a>(n: Node<'a, '_>) -> Option<&'a str> {
    n.attribute(("http://www.w3.org/XML/1998/namespace", "lang"))
}

/// The child with this name in the language that fits best.
fn best<'a, 'i>(n: Node<'a, 'i>, tag: &str, langs: &[String]) -> Option<Node<'a, 'i>> {
    let all: Vec<_> = n.children().filter(|c| c.has_tag_name(tag)).collect();
    let is = |c: &Node, l: &str| lang_of(*c).is_some_and(|x| x.replace('-', "_") == l);
    for l in langs {
        if let Some(c) = all.iter().find(|c| is(c, l)) {
            return Some(*c);
        }
    }
    if let Some(short) = langs.last() {
        if let Some(c) = all.iter().find(|c| lang_of(**c).is_some_and(|x| x.replace('-', "_").starts_with(&format!("{short}_")))) {
            return Some(*c);
        }
    }
    all.iter().find(|c| lang_of(**c).is_none()).copied()
}

fn words(n: Node) -> String {
    let all: String = n.descendants().filter(|d| d.is_text()).filter_map(|d| d.text()).collect();
    all.split_whitespace().collect::<Vec<_>>().join(" ")
}

fn text(n: Option<Node>) -> String {
    n.map(words).unwrap_or_default()
}

/// A description as plain lines.
fn plain(n: Option<Node>, most: usize) -> String {
    let mut lines: Vec<String> = Vec::new();
    for c in n.iter().flat_map(|n| n.children()).filter(|c| c.is_element() && lang_of(*c).is_none()) {
        if c.has_tag_name("ul") || c.has_tag_name("ol") {
            lines.extend(c.children().filter(|l| l.has_tag_name("li") && lang_of(*l).is_none()).map(|l| format!("• {}", words(l))));
        } else {
            lines.push(words(c));
        }
    }
    let mut all = lines.into_iter().filter(|l| !l.is_empty()).collect::<Vec<_>>().join("\n");
    if let Some((end, _)) = all.char_indices().nth(most) {
        all.truncate(end);
        all.push('…');
    }
    all
}

/// An id as it is compared: some lists add ".desktop".
pub fn norm(id: &str) -> String {
    let id = id.to_lowercase();
    id.strip_suffix(".desktop").unwrap_or(&id).to_string()
}

/// A name without what is written differently from list to list: "visual-studio-code-bin" and "Visual Studio Code".
pub fn slug(name: &str) -> String {
    let mut name = fold(name);
    for end in ["-bin", "-git", "-appimage", "-electron"] {
        if let Some(short) = name.strip_suffix(end) {
            name = short.to_string();
        }
    }
    name.chars().filter(|c| c.is_alphanumeric() || *c == '+').collect()
}

/// Whose page an address is; on the large shared places the owner belongs to it.
pub fn site(url: &str) -> String {
    let rest = url.split_once("://").map_or(url, |x| x.1).to_lowercase();
    let mut parts = rest.split('/');
    let host = parts.next().unwrap_or("").trim_start_matches("www.").to_string();
    if ["github.com", "gitlab.com", "codeberg.org", "sourceforge.net", "apps.kde.org", "apps.gnome.org", "invent.kde.org", "gitlab.gnome.org", "sr.ht"].contains(&host.as_str()) {
        return format!("{host}/{}", parts.next().unwrap_or(""));
    }
    host
}

fn component(xml: &str, flat: Option<&Path>, langs: &[String], icon_dirs: &[PathBuf]) -> Option<Found> {
    let doc = Document::parse(xml).ok()?;
    let c = doc.root_element();
    if !KINDS.contains(&c.attribute("type")?) {
        return None;
    }
    let child = |tag: &str| c.children().find(|n| n.has_tag_name(tag));
    let id = text(child("id"));
    let mut e = Entry { app: true, name: text(best(c, "name", langs)), summary: text(best(c, "summary", langs)), licence: text(child("project_license")), ..Entry::default() };
    if id.is_empty() || e.name.is_empty() {
        return None;
    }
    e.homepage = c.children().find(|n| n.has_tag_name("url") && n.attribute("type") == Some("homepage")).map(words).filter(|u| u.starts_with("http")).unwrap_or_default();
    e.desktop = c.children().find(|n| n.has_tag_name("launchable") && n.attribute("type") == Some("desktop-id")).map(words).unwrap_or_default();
    let list = |tag: &str, item: &str| -> Vec<String> { child(tag).iter().flat_map(|n| n.children()).filter(|n| n.has_tag_name(item)).map(words).collect() };
    e.cats = list("categories", "category");
    e.opens = c.descendants().filter(|n| n.has_tag_name("mediatype") || n.has_tag_name("mimetype")).map(words).collect();
    // Words in the user's language, and the English ones, which many people type
    let mut more: Vec<String> = best(c, "keywords", langs).iter().flat_map(|n| n.children()).filter(|n| n.is_element()).map(words).collect();
    more.extend(list("keywords", "keyword").into_iter().take(40));
    more.push(text(c.children().find(|n| n.has_tag_name("name") && lang_of(*n).is_none())));
    more.push(id.clone());
    let icons = c.children().filter(|n| n.has_tag_name("icon") && n.attribute("type") == Some("cached") && n.attribute("scale").unwrap_or("1") == "1");
    let mut icons: Vec<(u32, String)> = icons.map(|n| (n.attribute("width").and_then(|w| w.parse().ok()).unwrap_or(0), words(n))).filter(|(_, n)| !n.contains("..")).collect();
    icons.sort_by_key(|(w, _)| std::cmp::Reverse(*w));
    let mut ids = vec![norm(&id)];
    ids.extend(list("provides", "id").iter().map(|i| norm(i)));
    if !e.desktop.is_empty() {
        ids.push(norm(&e.desktop));
    }
    let mut detail = Detail { about: plain(best(c, "description", langs), 6000), ..Detail::default() };
    detail.developer = c.children().find(|n| n.has_tag_name("developer")).map(|n| text(best(n, "name", langs))).filter(|t| !t.is_empty()).unwrap_or_else(|| text(best(c, "developer_name", langs)));
    for r in child("releases").iter().flat_map(|n| n.children()).filter(|n| n.has_tag_name("release") && n.attribute("type") != Some("development")).take(4) {
        let at = r.attribute("timestamp").and_then(|t| t.parse().ok()).unwrap_or(0);
        detail.news.push(News { version: r.attribute("version").unwrap_or("").into(), at, text: plain(best(r, "description", langs), 1500) });
    }
    if let Some(root) = flat {
        let bundle = c.children().find(|n| n.has_tag_name("bundle") && n.attribute("type") == Some("flatpak")).map(words)?;
        let mut parts = bundle.split('/');
        if parts.next() != Some("app") {
            return None;
        }
        e.flat = parts.next().filter(|i| is_flat(i))?.to_string();
        e.key = e.flat.clone();
        ids.push(norm(&e.flat));
        e.verified = c.descendants().any(|n| n.has_tag_name("value") && n.attribute("key") == Some("flathub::verification::verified") && n.text() == Some("true"));
        e.icon = icons.iter().map(|(w, n)| root.join(format!("icons/{w}x{w}/{n}"))).find(|p| p.is_file()).map(|p| p.to_string_lossy().into_owned()).unwrap_or_default();
        detail.flat_version = detail.news.first().map(|n| n.version.clone()).unwrap_or_default();
        let shots = c.children().filter(|n| n.has_tag_name("screenshots")).flat_map(|n| n.children()).filter(|n| n.has_tag_name("screenshot"));
        for s in shots.take(10) {
            let number = |n: Node, a: &str| n.attribute(a).and_then(|w| w.parse::<u32>().ok()).unwrap_or(0);
            let images = s.children().filter(|n| n.has_tag_name("image") && n.attribute("type") == Some("thumbnail") && lang_of(*n).is_none());
            let images: Vec<(u32, u32, String)> = images.map(|n| (number(n, "width"), number(n, "height"), words(n))).filter(|i| i.2.starts_with(PICTURES)).collect();
            let Some(large) = images.iter().max_by_key(|i| i.0) else { continue };
            let small = images.iter().filter(|i| i.0 >= 500).min_by_key(|i| i.0).unwrap_or(large);
            detail.pictures.push(Picture { small: small.2.clone(), large: large.2.clone(), width: large.0, height: large.1, caption: text(best(s, "caption", langs)) });
        }
    } else {
        e.pkgs = c.children().filter(|n| n.has_tag_name("pkgname")).map(words).filter(|n| is_pkg(n)).collect();
        if e.pkgs.is_empty() {
            return None;
        }
        e.key = id.strip_suffix(".desktop").unwrap_or(&id).to_string();
        more.extend(e.pkgs.iter().cloned());
        let sizes = |w: u32| if w > 0 { vec![w] } else { vec![128, 64, 48] };
        let origin = icons.iter().flat_map(|(w, n)| sizes(*w).into_iter().flat_map(move |s| icon_dirs.iter().map(move |d| d.join(format!("{s}x{s}/{n}")))));
        e.icon = origin.into_iter().find(|p| p.is_file()).map(|p| p.to_string_lossy().into_owned()).unwrap_or_default();
        if e.icon.is_empty() {
            let stock = c.children().find(|n| n.has_tag_name("icon") && n.attribute("type") == Some("stock")).map(words).filter(|n| !n.contains('/')).unwrap_or_default();
            let resolved = crate::icons::resolve_stock(&stock);
            e.icon = if resolved.is_empty() { stock } else { resolved };
        }
    }
    e.words = fold(&more.join(" "));
    Some(Found { entry: e, ids, detail })
}

/// Names that are given to pacman. The administrator's part looks at them again.
pub fn is_pkg(name: &str) -> bool {
    let first = |c: char| c.is_ascii_lowercase() || c.is_ascii_digit() || "@_+".contains(c);
    name.len() < 128 && name.starts_with(first) && name.chars().all(|c| first(c) || ".-".contains(c))
}

pub fn is_flat(id: &str) -> bool {
    let part = |p: &str| !p.is_empty() && !p.starts_with('-') && p.chars().all(|c| c.is_ascii_alphanumeric() || "_-".contains(c));
    id.len() < 256 && id.split('.').count() > 1 && id.split('.').all(part)
}

/// What `pacman -Si` says of every package, the lists in the order of pacman.conf.
fn packages() -> Vec<Pkg> {
    if !has("pacman") {
        return Vec::new();
    }
    let (_, mut out, _) = ask("pacman", &["-Si"], 60);
    if out.is_empty() {
        // Where its own user is missing, as in a sandbox, it does not even read
        let own = util::cache().join("pacman.conf");
        let usual = fs::read_to_string("/etc/pacman.conf").unwrap_or_default();
        let usual: Vec<&str> = usual.lines().filter(|l| !l.trim_start().starts_with("DownloadUser")).collect();
        if util::write(&own, usual.join("\n").as_bytes()).is_ok() {
            out = ask("pacman", &["--config", &own.to_string_lossy(), "-Si"], 60).1;
        }
    }
    let mut all: Vec<Pkg> = Vec::new();
    let mut known = std::collections::HashSet::new();
    let mut p = Pkg::default();
    for line in out.lines() {
        if line.is_empty() {
            let done = std::mem::take(&mut p);
            if is_pkg(&done.name) && known.insert(done.name.clone()) {
                all.push(done);
            }
            continue;
        }
        let Some((key, value)) = line.split_once(" : ") else { continue };
        let value = if value == "None" { "" } else { value.trim() };
        match key.trim() {
            "Repository" => p.repo = value.into(),
            "Name" => p.name = value.into(),
            "Version" => p.version = value.into(),
            "Description" => p.desc = value.into(),
            "URL" => p.url = value.into(),
            "Licenses" => p.licence = value.split("  ").collect::<Vec<_>>().join(", "),
            "Provides" => p.provides = value.split_whitespace().map(|v| v.split(['=', '<', '>']).next().unwrap_or(v).to_string()).collect(),
            "Download Size" => p.download = util::bytes(value),
            "Installed Size" => p.size = util::bytes(value),
            _ => {}
        }
    }
    all
}

fn parse(xml: &str, flat: Option<&Path>, langs: &[String]) -> Vec<Found> {
    let all = pieces(xml);
    let part = all.len().div_ceil(4).max(1);
    let icon_dirs = if flat.is_none() { swcatalog_icon_dirs() } else { Vec::new() };
    let dirs = icon_dirs.as_slice();
    std::thread::scope(|s| {
        let work: Vec<_> = all.chunks(part).map(|c| s.spawn(move || c.iter().filter_map(|x| component(x, flat, langs, dirs)).collect::<Vec<_>>())).collect();
        work.into_iter().flat_map(|w| w.join().unwrap_or_default()).collect()
    })
}

/// Entries of both lists that are one program become one.
fn merge(system: Vec<Found>, flat: Vec<Found>, pkgs: &[Pkg]) -> Vec<Found> {
    let mut all: Vec<Found> = Vec::new();
    let mut by_id: HashMap<String, usize> = HashMap::new();
    for f in system {
        // Two packages can bring the same program, such as an old and a new edition of it
        if let Some(&i) = by_id.get(&f.ids[0]) {
            let old: &mut Vec<String> = &mut all[i].entry.pkgs;
            old.extend(f.entry.pkgs.into_iter().filter(|p| !old.contains(p)).collect::<Vec<_>>());
            continue;
        }
        for id in &f.ids {
            by_id.entry(id.clone()).or_insert(all.len());
        }
        all.push(f);
    }
    let url: HashMap<&str, &Pkg> = pkgs.iter().map(|p| (p.name.as_str(), p)).collect();
    let mut by_name: HashMap<String, Vec<usize>> = HashMap::new();
    for (i, f) in all.iter().enumerate() {
        by_name.entry(slug(&f.entry.name)).or_default().push(i);
    }
    let mut slugs: HashMap<String, &Pkg> = HashMap::new();
    for p in pkgs {
        slugs.entry(slug(&p.name)).or_insert(p);
    }
    for mut f in flat {
        let e = &f.entry;
        let home = site(&e.homepage);
        let same_site = |other: &Entry| {
            !home.is_empty() && (site(&other.homepage) == home || other.pkgs.iter().any(|p| url.get(p.as_str()).is_some_and(|p| site(&p.url) == home)))
        };
        let hit = f.ids.iter().find_map(|id| by_id.get(id)).copied();
        // Flathub lists each branch of a program
        if hit.is_some_and(|i| all[i].entry.flat == e.flat) {
            continue;
        }
        let hit = hit.or_else(|| by_name.get(&slug(&e.name))?.iter().copied().find(|&i| same_site(&all[i].entry)));
        if let Some(i) = hit.filter(|&i| all[i].entry.flat.is_empty()) {
            let old = &mut all[i];
            old.entry.flat = f.entry.flat;
            old.entry.key = f.entry.key;
            old.entry.verified = f.entry.verified;
            if !f.entry.icon.is_empty() {
                old.entry.icon = f.entry.icon;
            }
            old.entry.words += &format!(" {}", f.entry.words);
            old.entry.opens.append(&mut f.entry.opens);
            old.detail.pictures = std::mem::take(&mut f.detail.pictures);
            old.detail.flat_version = std::mem::take(&mut f.detail.flat_version);
            let newest = |d: &Detail| d.news.first().map_or(0, |n| n.at);
            if newest(&f.detail) > newest(&old.detail) || old.detail.news.iter().all(|n| n.text.is_empty()) {
                old.detail.news = f.detail.news;
            }
            if old.detail.about.is_empty() {
                old.detail.about = f.detail.about;
            }
            if old.detail.developer.is_empty() {
                old.detail.developer = f.detail.developer;
            }
            if old.entry.homepage.is_empty() {
                old.entry.homepage = f.entry.homepage;
            }
            for id in f.ids {
                by_id.entry(id).or_insert(i);
            }
            continue;
        }
        // A package without a page of its own in the system's list
        let last = e.flat.rsplit('.').next().unwrap_or("");
        let fits = |p: &&&Pkg| !home.is_empty() && site(&p.url) == home;
        if let Some(p) = slugs.get(&slug(&e.name)).filter(fits).or_else(|| slugs.get(&slug(last)).filter(fits)) {
            f.entry.pkgs.push(p.name.clone());
        }
        for id in &f.ids {
            by_id.entry(id.clone()).or_insert(all.len());
        }
        all.push(f);
    }
    all
}

// --- Keeping ---

fn index() -> PathBuf {
    util::cache().join("index.json")
}

fn texts() -> PathBuf {
    util::cache().join("texts.jsonl")
}

fn openers() -> PathBuf {
    util::cache().join("kinds.json")
}

fn name_by_alias() -> HashMap<String, String> {
    let all = fs::read_to_string("/usr/share/mime/aliases").unwrap_or_default();
    all.lines().filter_map(|l| l.split_once(' ')).map(|(a, b)| (a.to_string(), b.to_string())).collect()
}

impl Catalog {
    /// What was kept last time, if it is in this language. It can be older than the lists.
    pub fn kept(lang: &str) -> Option<Catalog> {
        let mut c: Catalog = serde_json::from_slice(&fs::read(index()).ok()?).ok()?;
        if c.format != FORMAT || c.lang != lang || !texts().is_file() {
            return None;
        }
        c.link();
        Some(c)
    }

    pub fn build(lang: &str) -> Catalog {
        let stamp = stamp();
        let langs = languages(lang);
        let (pkgs, system, flat) = std::thread::scope(|s| {
            let pkgs = s.spawn(packages);
            let system: Vec<Found> = lists().iter().flat_map(|p| parse(&read(p), None, &langs)).collect();
            let flat = flathub().map(|root| parse(&read(&root.join("appstream.xml.gz")), Some(&root), &langs)).unwrap_or_default();
            (pkgs.join().unwrap_or_default(), system, flat)
        });
        // Before the first update there are no lists of pacman: all are shown, and installing says "Update first".
        // Only packages that can be had: the list with the pictures is a little older or newer than the one of pacman
        let there: std::collections::HashSet<&str> = pkgs.iter().map(|p| p.name.as_str()).collect();
        let system = system.into_iter().filter_map(|mut f| {
            f.entry.pkgs.retain(|p| there.is_empty() || there.contains(p.as_str()));
            (!f.entry.pkgs.is_empty()).then_some(f)
        });
        let mut lines = Vec::new();
        let mut entries = Vec::new();
        for mut f in merge(system.collect(), flat, &pkgs) {
            let line = serde_json::to_vec(&f.detail).unwrap_or_default();
            f.entry.at = (lines.len() as u64, line.len() as u32);
            lines.extend(line);
            lines.push(b'\n');
            entries.push(f.entry);
        }
        let mut c = Catalog { format: FORMAT, lang: lang.into(), stamp, entries, pkgs, ..Catalog::default() };
        // Nothing is kept of a system without lists, so that the next start looks again
        if !c.entries.is_empty() || !c.pkgs.is_empty() {
            let kept = util::write(&texts(), &lines).and_then(|()| util::write(&index(), &serde_json::to_vec(&c).unwrap_or_default()));
            if let Err(e) = kept {
                let _ = writeln!(std::io::stderr(), "muda-store: the lists cannot be kept: {e}");
            }
        }
        c.link();
        if !c.entries.is_empty() {
            let _ = util::write(&openers(), json!({"lang": lang, "stamp": c.stamp, "kinds": c.by_kind(&name_by_alias())}).to_string().as_bytes());
        }
        c.entries.iter_mut().for_each(|e| e.opens = Vec::new());
        c
    }

    fn by_kind(&self, other: &HashMap<String, String>) -> HashMap<String, Vec<serde_json::Value>> {
        let chosen: HashMap<usize, usize> = crate::openers().iter().filter_map(|k| self.by_id.get(&norm(k)).copied()).enumerate().map(|(place, i)| (i, place)).collect();
        let mut kinds: HashMap<String, Vec<usize>> = HashMap::new();
        for (i, e) in self.entries.iter().enumerate() {
            let own: std::collections::HashSet<&String> = e.opens.iter().map(|k| other.get(k).unwrap_or(k)).collect();
            own.into_iter().for_each(|k| kinds.entry(k.clone()).or_default().push(i));
        }
        let card = |e: &Entry| {
            let system = e.pkgs.iter().find_map(|p| self.package(p));
            let mut said = card(e, "none", if e.pkgs.is_empty() { Source::Flathub } else { Source::System });
            said["size"] = json!(system.map_or(0, |p| p.size));
            said
        };
        let best = |mut all: Vec<usize>| {
            all.sort_by_key(|&i| {
                let e = &self.entries[i];
                let our_place = chosen.get(&i).copied().unwrap_or(usize::MAX);
                let nobody_answers_for_it = e.pkgs.is_empty() && !e.verified;
                (our_place, nobody_answers_for_it, e.opens.len(), i)
            });
            let mut seen = std::collections::HashSet::new();
            all.retain(|&i| seen.insert(self.entries[i].pkgs.first().map_or_else(|| self.entries[i].key.clone(), |p| format!("package:{p}"))));
            all.into_iter().take(OFFERED).map(|i| card(&self.entries[i])).collect()
        };
        kinds.into_iter().map(|(kind, all)| (kind, best(all))).collect()
    }

    /// The programs for one kind of file. Only the lists on this computer; they are read again when they changed.
    pub fn openers(kind: &str, lang: &str) -> serde_json::Value {
        let kept = || serde_json::from_slice::<serde_json::Value>(&fs::read(openers()).ok()?).ok();
        let fresh = kept().filter(|k| k["lang"] == lang && k["stamp"] == stamp());
        let said = fresh.or_else(|| {
            Catalog::build(lang);
            kept()
        });
        let kind = name_by_alias().remove(kind).unwrap_or_else(|| kind.to_string());
        said.map(|mut s| s["kinds"][kind.as_str()].take()).filter(|a| a.is_array()).unwrap_or_else(|| json!([]))
    }

    fn link(&mut self) {
        let short = crate::short_names();
        self.icons = crate::icons::CatalogIcons::build(&self.entries, &short);
        for (i, e) in self.entries.iter_mut().enumerate() {
            if let Some(name) = short.get(&e.key) {
                e.name = name.clone();
            }
            e.lname = fold(&e.name);
            e.lsum = fold(&e.summary);
            if e.icon.is_empty() {
                e.icon = e.pkgs.iter().map(|p| crate::icons::resolve(&self.icons, p)).find(|i| !i.is_empty()).unwrap_or_else(|| crate::icons::resolve(&self.icons, &e.key));
            }
            self.by_id.entry(norm(&e.key)).or_insert(i);
            self.by_slug.entry(slug(&e.name)).or_insert(i);
        }
        for (i, e) in self.entries.iter().enumerate() {
            // Of several programs in one package the one with its name stands for it
            for p in &e.pkgs {
                self.by_slug.entry(slug(p)).or_insert(i);
                let own = slug(&e.name) == slug(p) || norm(&e.key).rsplit('.').next().map(slug) == Some(slug(p));
                if own || !self.by_pkg.contains_key(p) {
                    self.by_pkg.insert(p.clone(), i);
                }
            }
        }
        self.pkg = self.pkgs.iter().enumerate().map(|(i, p)| (p.name.clone(), i)).collect();
    }

    pub fn icon_for(&self, name: &str) -> String {
        crate::icons::resolve(&self.icons, name)
    }

    pub fn package(&self, name: &str) -> Option<&Pkg> {
        self.pkg.get(name).map(|&i| &self.pkgs[i])
    }

    /// The package that has what another one needs, by its name or by what it stands for.
    pub fn providing(&self, need: &str) -> Option<&Pkg> {
        let name = need.split(['=', '<', '>', ':']).next().unwrap_or(need);
        self.package(name).or_else(|| self.pkgs.iter().find(|p| p.provides.iter().any(|x| x == name)))
    }

    pub fn detail(&self, e: &Entry) -> Detail {
        let read = || -> Option<Detail> {
            let mut f = File::open(texts()).ok()?;
            f.seek(SeekFrom::Start(e.at.0)).ok()?;
            let mut line = vec![0; e.at.1 as usize];
            f.read_exact(&mut line).ok()?;
            serde_json::from_slice(&line).ok()
        };
        if e.at.1 == 0 { Detail::default() } else { read().unwrap_or_default() }
    }

    /// A package as an entry of its own.
    pub fn bare(&self, p: &Pkg) -> Entry {
        Entry { key: format!("package:{}", p.name), name: p.name.clone(), summary: p.desc.clone(), icon: self.icon_for(&p.name), pkgs: vec![p.name.clone()], licence: p.licence.clone(), homepage: p.url.clone(), lname: fold(&p.name), ..Entry::default() }
    }

    /// A Flatpak that is here and in no list.
    pub fn unlisted(id: &str) -> Entry {
        let name = id.rsplit('.').next().unwrap_or(id);
        let resolved = crate::icons::resolve_stock(id);
        let icon = if resolved.is_empty() { id.into() } else { resolved };
        Entry { key: id.into(), name: name.into(), lname: fold(name), flat: id.into(), icon, app: true, ..Entry::default() }
    }

    /// The best first. All words have to be somewhere.
    pub fn search(&self, asked: &str, more: &[Entry], most: usize) -> (usize, Vec<Entry>) {
        let asked = fold(asked.trim());
        let parts: Vec<&str> = asked.split_whitespace().collect();
        if parts.is_empty() {
            return (0, Vec::new());
        }
        let mut hits: Vec<(i32, usize, bool)> = Vec::new();
        let mine: Vec<&Entry> = self.entries.iter().chain(more).collect();
        for (i, e) in mine.iter().enumerate() {
            if let Some(n) = score(&asked, &parts, &e.lname, &e.words, &e.lsum) {
                hits.push((n + 30 * i32::from(e.app) + 8 * i32::from(!e.pkgs.is_empty() || e.verified), i, false));
            }
        }
        let own: std::collections::HashSet<&str> = more.iter().flat_map(|e| &e.pkgs).map(String::as_str).collect();
        for (i, p) in self.pkgs.iter().enumerate() {
            if self.by_pkg.contains_key(&p.name) || own.contains(p.name.as_str()) || p.name.ends_with("-debug") {
                continue;
            }
            if let Some(n) = score(&asked, &parts, &p.name, "", &fold(&p.desc)) {
                hits.push((n - 400 * i32::from(is_part(&p.name)), i, true));
            }
        }
        if hits.is_empty() && asked.chars().count() > 3 {
            // One letter wrong
            let near = mine.iter().enumerate().filter(|(_, e)| e.lname.split_whitespace().chain([e.lname.as_str()]).any(|w| one_off(&asked, w)));
            hits.extend(near.map(|(i, _)| (0, i, false)));
        }
        hits.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| a.2.cmp(&b.2)).then_with(|| {
            let len = |h: &(i32, usize, bool)| if h.2 { self.pkgs[h.1].name.len() } else { mine[h.1].lname.len() };
            len(a).cmp(&len(b))
        }));
        let found = hits.iter().take(most).map(|h| if h.2 { self.bare(&self.pkgs[h.1]) } else { mine[h.1].clone() });
        (hits.len(), found.collect())
    }
}

/// Something that belongs to another program: shown, but after everything else.
fn is_part(name: &str) -> bool {
    let inside = ["-i18n-", "-l10n-", "-langpack", "-lang-", "-spell-", "-dict-", "-plugin", "-addon", "-extension-", "-theme-", "-language-pack"];
    let ends = ["-docs", "-doc", "-debug", "-devel", "-headers", "-common", "-data", "-libs", "-i18n", "-l10n", "-lang", "-src", "-dkms", "-samples", "-examples"];
    name.starts_with("lib32-") || inside.iter().any(|p| name.contains(p)) || ends.iter().any(|p| name.ends_with(p))
}

fn score(asked: &str, parts: &[&str], name: &str, words: &str, summary: &str) -> Option<i32> {
    let mut sum = match () {
        () if name == asked => 200,
        () if name.starts_with(asked) => 120,
        () => 0,
    };
    for p in parts {
        let begins = |t: &str| t.split(|c: char| !c.is_alphanumeric()).any(|w| w.starts_with(p));
        sum += match () {
            () if name.contains(p) => if begins(name) { 60 } else { 30 },
            () if words.contains(p) => if begins(words) { 25 } else { 8 },
            () if summary.contains(p) => if begins(summary) { 15 } else { 4 },
            () => return None,
        };
    }
    Some(sum)
}

/// Whether one letter more, less, other or two swapped make them the same.
fn one_off(a: &str, b: &str) -> bool {
    let (a, b): (Vec<char>, Vec<char>) = (a.chars().collect(), b.chars().collect());
    if a.len().abs_diff(b.len()) > 1 {
        return false;
    }
    let front = a.iter().zip(&b).take_while(|(x, y)| x == y).count();
    let (x, y) = (&a[front..], &b[front..]);
    let tail = |v: &[char], n: usize| v.get(n..).unwrap_or(&[]).to_vec();
    if a.len() == b.len() {
        tail(x, 1) == tail(y, 1) || (x.len() > 1 && x[0] == y[1] && x[1] == y[0] && tail(x, 2) == tail(y, 2))
    } else if a.len() > b.len() {
        tail(x, 1) == y
    } else {
        tail(y, 1) == x
    }
}

pub fn categories(e: &Entry) -> Vec<&'static str> {
    let known = [
        (&["WebBrowser"][..], "Browse the web"),
        (&["InstantMessaging", "Chat", "Telephony", "VideoConference", "Email", "IRCClient", "ContactManagement"][..], "Talk"),
        (&["Graphics", "AudioVideoEditing", "Photography", "2DGraphics", "3DGraphics"][..], "Create"),
        (&["Office"][..], "Work"),
        (&["Development"][..], "Code"),
        (&["Audio", "Video", "Music", "Player", "TV", "AudioVideo"][..], "Listen and watch"),
        (&["Game"][..], "Games"),
        (&["Network"][..], "Internet"),
        (&["Education", "Science"][..], "Learn"),
        (&["Utility", "System", "Settings"][..], "Tools"),
    ];
    known.iter().filter(|(all, _)| e.cats.iter().any(|c| all.contains(&c.as_str()))).map(|k| k.1).collect()
}

pub fn card(e: &Entry, state: &str, source: Source) -> serde_json::Value {
    let verified = match source {
        Source::System => true,
        Source::Flathub => e.verified,
        _ => false,
    };
    // Qt reads this kind of picture only with kimageformats
    let icon = if e.icon.ends_with(".jxl") && !crate::icons::jxl_supported() { "" } else { &e.icon };
    json!({"key": e.key, "name": e.name, "summary": e.summary, "icon": icon, "state": state, "source": source, "verified": verified, "kind": if e.app { "app" } else { "package" }})
}

#[cfg(test)]
mod tests {
    use super::*;

    fn found(xml: &str, flat: bool) -> Found {
        component(xml, flat.then(|| Path::new("/nowhere")), &languages("pt_PT.UTF-8"), &[]).unwrap()
    }

    #[test]
    fn a_component_is_read_in_the_language_of_the_user_and_without_strange_pictures() {
        let f = found(
            r#"<component type="desktop-application"><id>org.a.B.desktop</id><name>Bee</name><name xml:lang="pt-BR">Abelha</name><summary>S</summary>
            <description><p>One <em>two</em></p><ul><li>x</li></ul></description><bundle type="flatpak">app/org.a.B/x86_64/stable</bundle>
            <screenshots><screenshot><image type="thumbnail" width="600" height="300">https://evil.example/a.png</image></screenshot>
            <screenshot><image type="thumbnail" width="600" height="300">https://dl.flathub.org/a.png</image></screenshot></screenshots></component>"#,
            true,
        );
        assert_eq!((f.entry.name.as_str(), f.entry.key.as_str(), f.detail.about.as_str()), ("Abelha", "org.a.B", "One two\n• x"));
        assert_eq!(f.detail.pictures.len(), 1);
    }

    #[test]
    fn one_program_of_two_lists_is_one_entry() {
        let system = r#"<component type="desktop-application"><id>bee.desktop</id><name>Bee</name><pkgname>bee</pkgname><url type="homepage">https://bee.org/x</url></component>"#;
        let flat = r#"<component type="desktop"><id>org.bee.Bee</id><name>Bee</name><url type="homepage">https://www.bee.org</url><bundle type="flatpak">app/org.bee.Bee/x86_64/stable</bundle></component>"#;
        let other = r#"<component type="desktop"><id>com.other.Bee</id><name>Bee</name><url type="homepage">https://other.com</url><bundle type="flatpak">app/com.other.Bee/x86_64/stable</bundle></component>"#;
        let all = merge(vec![found(system, false)], vec![found(flat, true), found(other, true)], &[]);
        assert_eq!(all.len(), 2, "another program of the same name stays by itself");
        assert_eq!((all[0].entry.pkgs.len(), all[0].entry.flat.as_str(), all[0].entry.key.as_str()), (1, "org.bee.Bee", "org.bee.Bee"));
    }

    #[test]
    fn a_kind_leads_to_one_program_of_each_package_under_all_its_names() {
        let one = |id: &str, pkg: &str, kind: &str| found(&format!(r#"<component type="desktop"><id>{id}</id><name>{id}</name><pkgname>{pkg}</pkgname><provides><mediatype>{kind}</mediatype></provides></component>"#), false).entry;
        let mut c = Catalog { entries: vec![one("a", "p", "image/x-psd"), one("b", "p", "image/psd"), one("c", "q", "image/psd"), one("d", "r", "text/x")], ..Catalog::default() };
        c.link();
        let other = ["image/x-psd", "image/psd"].map(|k| (k.to_string(), "image/P".to_string())).into();
        let all = c.by_kind(&other);
        let keys: Vec<&str> = all["image/P"].iter().filter_map(|a| a["key"].as_str()).collect();
        assert_eq!((keys, all.len()), (vec!["a", "c"], 2));
    }

    #[test]
    fn only_names_go_to_other_programs() {
        for good in ["gtk+", "libc++", "7zip", "ttf-a_b.c"] {
            assert!(is_pkg(good), "{good}");
        }
        for bad in ["", "-Syu", ".a", "a b", "a;b", "a/b", "A", "--root=/x"] {
            assert!(!is_pkg(bad), "{bad}");
        }
        assert!(is_flat("org.gimp.GIMP") && is_flat("com.a._b-c"));
        for bad in ["org", "-y.a", "a..b", "a.b/c", "a.b c", "org.--x"] {
            assert!(!is_flat(bad), "{bad}");
        }
    }

    #[test]
    fn the_branches_of_a_program_are_one_entry() {
        let branch = || Found { entry: Entry { key: "org.bee.Bee".into(), name: "Bee".into(), flat: "org.bee.Bee".into(), ..Entry::default() }, ids: vec!["org.bee.bee".into()], ..Found::default() };
        assert_eq!(merge(Vec::new(), vec![branch(), branch()], &[]).len(), 1);
    }

    #[test]
    fn an_installed_package_is_found_once() {
        let c = Catalog { pkgs: vec![Pkg { name: "cowsay".into(), ..Pkg::default() }], ..Catalog::default() };
        let here = c.bare(&c.pkgs[0]);
        assert_eq!(c.search("cowsay", &[], 9).0, 1);
        assert_eq!(c.search("cowsay", &[here], 9).0, 1);
    }

    #[test]
    fn a_wrong_letter_is_forgiven() {
        assert!(one_off("firefix", "firefox") && one_off("gmip", "gimp") && one_off("kritta", "krita") && one_off("krta", "krita"));
        assert!(!one_off("word", "wine"));
    }

    #[test]
    fn swcatalog_custom_repo_icons_and_bare_variant_icons_are_resolved() {
        let dir = std::env::temp_dir().join(format!("muda-store-swcat-test-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        let cachy_icons = dir.join("cachyos/128x128");
        fs::create_dir_all(&cachy_icons).unwrap();
        let icon_file = cachy_icons.join("ladybird_ladybird.png");
        fs::write(&icon_file, b"png").unwrap();
        let xml = r#"<component type="desktop-application"><id>org.ladybird.Ladybird</id><name>Ladybird</name><pkgname>ladybird</pkgname><icon type="cached" width="128" height="128">ladybird_ladybird.png</icon></component>"#;
        let f = component(xml, None, &[], &[dir.join("cachyos")]).unwrap();
        assert_eq!(f.entry.icon, icon_file.to_string_lossy());
        let mut c = Catalog { entries: vec![f.entry], pkgs: vec![Pkg { name: "ladybird-bin".into(), ..Pkg::default() }], ..Catalog::default() };
        c.link();
        assert_eq!(c.bare(&c.pkgs[0]).icon, icon_file.to_string_lossy());
        let _ = fs::remove_dir_all(&dir);
    }
}
