// SPDX-License-Identifier: GPL-3.0-or-later
//! Whose home folders are in a tree, where their Pictures and Documents are, and which wallpaper they had.
// New: looked at xdg-user-dirs (knows only the language of here) and muda-install (looks at partitions, not into homes)

use super::dconf;
use super::tree::{Kind, Tree};
use serde_json::{json, Value};
use std::path::{Component, Path, PathBuf};

pub const FOLDERS: [&str; 6] = ["desktop", "documents", "downloads", "music", "pictures", "videos"];

// From: https://gitlab.freedesktop.org/xdg/xdg-user-dirs/-/tree/master/po (the names as the desktops wrote them)
const NAMES: [&[&str]; 6] = [
    &["Desktop", "Escritorio", "Bureau", "Schreibtisch", "Arbeitsfläche", "Área de Trabalho", "Área de trabalho", "Ambiente de Trabalho", "Scrivania", "Bureaublad", "Pulpit", "Рабочий стол", "Стільниця", "Masaüstü", "Skrivbord", "Skrivebord", "Työpöytä", "Plocha", "Asztal", "Escriptori", "デスクトップ", "桌面", "바탕화면", "سطح المكتب"],
    &["Documents", "Documentos", "Dokumente", "Documenti", "Documenten", "Dokumenty", "Документы", "Документи", "Belgeler", "Dokument", "Dokumenter", "Asiakirjat", "Dokumentumok", "ドキュメント", "文档", "文件", "문서", "المستندات"],
    &["Downloads", "Descargas", "Téléchargements", "Transferências", "Scaricati", "Pobrane", "Загрузки", "Завантаження", "İndirilenler", "Hämtningar", "Nedlastinger", "Hentet", "Lataukset", "Stažené", "Letöltések", "Baixades", "ダウンロード", "下载", "下載", "다운로드", "التنزيلات"],
    &["Music", "Música", "Musique", "Musik", "Músicas", "Musica", "Muziek", "Muzyka", "Музыка", "Музика", "Müzik", "Musikk", "Musiikki", "Hudba", "Zenék", "ミュージック", "音乐", "音樂", "음악", "الموسيقى"],
    &["Pictures", "Imágenes", "Images", "Bilder", "Imagens", "Immagini", "Afbeeldingen", "Obrazy", "Изображения", "Зображення", "Resimler", "Billeder", "Kuvat", "Obrázky", "Képek", "Imatges", "画像", "图片", "圖片", "사진", "الصور"],
    &["Videos", "Vídeos", "Vidéos", "Video", "Video's", "Wideo", "Видео", "Відео", "Videolar", "Videor", "Videoer", "Videot", "Videók", "ビデオ", "视频", "影片", "비디오", "فيديوهات", "Movies"],
];
const XDG: [&str; 6] = ["DESKTOP", "DOCUMENTS", "DOWNLOAD", "MUSIC", "PICTURES", "VIDEOS"];
const NOBODY: [&str; 5] = ["Public", "Default", "Default User", "All Users", "defaultuser0"];

pub struct Home {
    pub name: String,
    pub system: &'static str,
    pub path: PathBuf,
    pub closed: bool,
}

fn inside(path: &str) -> Option<PathBuf> {
    let path = PathBuf::from(path);
    let plain = path.components().all(|c| matches!(c, Component::Normal(_)));
    (plain && path.components().count() > 0).then_some(path)
}

pub fn named(file: &str, index: usize) -> Option<PathBuf> {
    let key = format!("XDG_{}_DIR=", XDG[index]);
    let value = file.lines().rev().find_map(|l| l.trim().strip_prefix(&key))?;
    inside(value.trim().trim_matches('"').strip_prefix("$HOME/")?.trim_end_matches('/'))
}

fn hidden(path: &Path) -> bool {
    path.components().any(|part| part.as_os_str().to_string_lossy().starts_with('.'))
}

fn has_folders(tree: &Tree, path: &Path) -> bool {
    NAMES.iter().any(|names| names.iter().any(|n| tree.is_folder(&path.join(n))))
}

fn name_of(path: &Path, usual: &str) -> String {
    path.file_name().map_or_else(|| usual.into(), |n| n.to_string_lossy().into_owned())
}

pub fn homes(tree: &Tree, label: &str) -> Vec<Home> {
    let home = |path: PathBuf, system| Home { name: name_of(&path, label), system, closed: tree.list(&path).is_err_and(|e| e.kind() == std::io::ErrorKind::PermissionDenied), path };
    let mut found: Vec<Home> = tree
        .folders(Path::new("Users"))
        .into_iter()
        .filter(|p| !NOBODY.iter().any(|n| p.ends_with(n)))
        .map(|p| home(p, "windows"))
        .filter(|h| h.closed || has_folders(tree, &h.path))
        .collect();
    for place in ["home", "@home", "@/home", "var/home", "@home/home"] {
        found.extend(tree.folders(Path::new(place)).into_iter().filter(|p| !p.ends_with("lost+found")).map(|p| home(p, "linux")).filter(|h| h.closed || has_folders(tree, &h.path)));
    }
    if found.is_empty() && has_folders(tree, Path::new("")) {
        found.push(home(PathBuf::new(), "folder"));
    }
    if found.is_empty() {
        found.extend(tree.folders(Path::new("")).into_iter().map(|p| home(p, "folder")).filter(|h| has_folders(tree, &h.path) || h.closed && tree.unix && !h.path.ends_with("lost+found")));
    }
    found
}

/// Where the files of one of FOLDERS are. Windows moves them into OneDrive and leaves the old folder behind
pub fn places(tree: &Tree, home: &Home, index: usize) -> Vec<PathBuf> {
    if home.system != "windows" {
        if let Some(own) = named(&tree.text(&home.path.join(".config/user-dirs.dirs")), index).filter(|p| !hidden(p)).map(|p| home.path.join(p)) {
            if tree.is_folder(&own) {
                return vec![own];
            }
        }
    }
    let clouds = tree.folders(&home.path).into_iter().filter(|p| p.file_name().is_some_and(|n| n.to_string_lossy().starts_with("OneDrive")));
    std::iter::once(home.path.clone())
        .chain(clouds)
        .flat_map(|base| NAMES[index].iter().map(move |n| base.join(n)))
        .filter(|p| tree.is_folder(p))
        .collect()
}

fn decoded(address: &str) -> Option<String> {
    let Some(path) = address.strip_prefix("file://") else { return Some(address.into()) };
    let bytes = path.as_bytes();
    let mut out = Vec::new();
    let mut at = 0;
    while at < bytes.len() {
        if bytes[at] == b'%' {
            out.push(u8::from_str_radix(path.get(at + 1..at + 3)?, 16).ok()?);
            at += 3;
        } else {
            out.push(bytes[at]);
            at += 1;
        }
    }
    String::from_utf8(out).ok()
}

fn translated(tree: &Tree, home: &Home, said: &str) -> Option<PathBuf> {
    let said = decoded(said.trim())?;
    let own = said.strip_prefix("~/").or_else(|| said.strip_prefix("$HOME/")).or_else(|| said.strip_prefix(&format!("/home/{}/", home.name)));
    let path = match own {
        Some(rest) => home.path.join(inside(rest)?),
        None => {
            let place = home.path.parent()?.parent()?;
            place.join(inside(said.strip_prefix('/')?)?)
        }
    };
    tree.file(&path).is_ok().then_some(path)
}

fn kde(text: &str) -> Vec<String> {
    let mut picture = false;
    let mut out = Vec::new();
    for line in text.lines().map(str::trim) {
        if line.starts_with('[') {
            picture = line.ends_with("[Wallpaper][org.kde.image][General]");
        } else if let Some(path) = line.strip_prefix("Image=").filter(|_| picture) {
            out.push(path.into());
        }
    }
    out
}

fn hyprpaper(text: &str) -> Vec<String> {
    let mut block = false;
    let mut out = Vec::new();
    for line in text.lines().map(|l| l.split('#').next().unwrap_or("").trim()) {
        let (key, value) = line.split_once('=').map_or((line, ""), |(k, v)| (k.trim(), v.trim()));
        match key {
            "wallpaper" => out.extend(value.split_once(',').map(|(_, path)| path.trim().trim_start_matches("contain:").into())),
            "path" if block => out.push(value.into()),
            _ => {}
        }
        block = (block || key.starts_with("wallpaper {") || key == "wallpaper{") && !line.contains('}');
    }
    out
}

pub fn wallpapers(tree: &Tree, home: &Home) -> Vec<(&'static str, PathBuf)> {
    if home.system == "windows" {
        let kept = home.path.join("AppData/Roaming/Microsoft/Windows/Themes/TranscodedWallpaper");
        return if tree.file(&kept).is_ok() { vec![("Windows", kept)] } else { Vec::new() };
    }
    let read = |path: &str| tree.text(&home.path.join(path));
    let gnome = || {
        use std::io::Read;
        let mut all = Vec::new();
        tree.file(&home.path.join(".config/dconf/user")).ok()?.take(16 << 20).read_to_end(&mut all).ok()?;
        dconf::text(&all, "/org/gnome/desktop/background/picture-uri")
    };
    let said = [
        ("Muda", vec![read(".local/state/caelestia/wallpaper/path.txt")]),
        ("GNOME", gnome().into_iter().collect()),
        ("KDE", kde(&read(".config/plasma-org.kde.plasma.desktop-appletsrc"))),
        ("Hyprland", hyprpaper(&read(".config/hypr/hyprpaper.conf"))),
    ];
    let mut out: Vec<(&'static str, PathBuf)> = Vec::new();
    for (system, path) in said.into_iter().flat_map(|(s, all)| all.into_iter().map(move |p| (s, p))) {
        let Some(path) = translated(tree, home, &path) else { continue };
        if out.len() < 4 && !out.iter().any(|(_, p)| *p == path) {
            out.push((system, path));
        }
    }
    out
}

#[derive(Default, Clone, Copy)]
pub struct Amount {
    pub files: u64,
    pub bytes: u64,
    pub cloud: u64,
    pub new: u64,
}

pub fn count(tree: &Tree, path: &Path, to: &Path, depth: usize, stop: &dyn Fn() -> bool, sum: &mut Amount) {
    if depth == 0 || stop() {
        return;
    }
    for item in tree.list(path).unwrap_or_default() {
        match item.kind {
            Kind::Folder => count(tree, &path.join(&item.name), &to.join(&item.name), depth - 1, stop, sum),
            Kind::File => {
                sum.files += 1;
                sum.bytes += item.size;
                if to.join(&item.name).metadata().map_or(true, |m| m.len() != item.size) {
                    sum.new += item.size;
                }
            }
            Kind::Cloud => sum.cloud += 1,
            _ => {}
        }
    }
}

pub fn told(homes: &[Home]) -> Vec<Value> {
    homes.iter().enumerate().map(|(i, h)| json!({"id": i, "name": h.name, "system": h.system, "closed": h.closed})).collect()
}
