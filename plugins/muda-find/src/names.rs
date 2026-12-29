// SPDX-License-Identifier: GPL-3.0-or-later
//! The names of all files, in memory

use crate::{hands, Hit, Question};
use ignore::{WalkBuilder, WalkState};
use std::sync::Mutex;

const MOST: usize = 2_000_000;
const MOST_BYTES: usize = 400 << 20;
/// Folders of programs, never wanted: huge, and no name in them was given by a person
const SKIP: [&str; 4] = ["node_modules", "__pycache__", "lost+found", "site-packages"];

struct Entry {
    start: usize,       // of the path in `paths`
    folded: usize,      // of the path in `folded`
    folded_name: usize, // of the name in `folded`
    len: u32,
    folded_len: u32,
    depth: u16,
    dir: bool,
}

#[derive(Default)]
pub struct List {
    entries: Vec<Entry>,
    paths: String,
    folded: String,
}

pub fn kind(name: &str) -> &'static str {
    let ext = match name.rsplit_once('.') {
        Some((stem, ext)) if !stem.is_empty() && ext.len() <= 9 => ext.to_ascii_lowercase(),
        _ => return "",
    };
    match ext.as_str() {
        "pdf" | "doc" | "docx" | "odt" | "ods" | "odp" | "xls" | "xlsx" | "ppt" | "pptx" | "rtf" | "txt" | "md" | "epub" | "csv" | "tex" | "log" | "djvu" | "org" => "document",
        "jpg" | "jpeg" | "png" | "gif" | "webp" | "avif" | "heic" | "heif" | "svg" | "bmp" | "tif" | "tiff" | "jxl" | "ico" | "raw" | "cr2" | "nef" | "dng" | "xcf" | "psd" | "kra" => "picture",
        "mp4" | "mkv" | "webm" | "mov" | "avi" | "m4v" | "mpg" | "mpeg" | "wmv" | "flv" | "ogv" => "film",
        "mp3" | "flac" | "ogg" | "opus" | "m4a" | "wav" | "aac" | "wma" | "mid" => "sound",
        "zip" | "rar" | "7z" | "tar" | "gz" | "xz" | "zst" | "bz2" | "tgz" | "txz" | "iso" | "img" | "deb" | "rpm" | "jar" => "archive",
        "py" | "rs" | "c" | "h" | "cpp" | "hpp" | "js" | "ts" | "tsx" | "jsx" | "qml" | "lua" | "sh" | "go" | "java" | "kt" | "rb" | "php" | "html" | "css" | "json" | "toml" | "yaml" | "yml" | "xml" | "sql" | "nix" | "conf" | "ini" => "code",
        _ => "",
    }
}

/// Small letters without accents, so "camion" finds "Camión"
pub fn fold(text: &str, into: &mut String) {
    for c in text.chars() {
        if c.is_ascii() {
            into.push(c.to_ascii_lowercase());
            continue;
        }
        for c in c.to_lowercase() {
            into.push(match c {
                'á' | 'à' | 'â' | 'ã' | 'ä' | 'å' => 'a',
                'é' | 'è' | 'ê' | 'ë' => 'e',
                'í' | 'ì' | 'î' | 'ï' => 'i',
                'ó' | 'ò' | 'ô' | 'õ' | 'ö' => 'o',
                'ú' | 'ù' | 'û' | 'ü' => 'u',
                'ç' => 'c',
                'ñ' => 'n',
                '\u{300}'..='\u{36f}' => continue, // accents written as letters of their own
                c => c,
            });
        }
    }
}

fn walk(root: &str, all: bool, each: &(dyn Fn(String, u16, bool) -> bool + Sync)) {
    WalkBuilder::new(root)
        .standard_filters(!all)
        .parents(false)
        .follow_links(false)
        .same_file_system(true) // no waiting for a disk in the network
        .threads(hands(12))
        .filter_entry(move |e| all || !SKIP.iter().any(|s| e.file_name() == *s))
        .build_parallel()
        .run(|| {
            Box::new(|found| {
                let Ok(found) = found else { return WalkState::Continue };
                let Some(kind) = found.file_type() else { return WalkState::Continue };
                if found.depth() == 0 || !(kind.is_dir() || kind.is_file()) {
                    return WalkState::Continue;
                }
                let depth = found.depth().min(999) as u16;
                match found.into_path().into_os_string().into_string() {
                    Ok(path) => if each(path, depth, kind.is_dir()) { WalkState::Continue } else { WalkState::Quit },
                    Err(_) => WalkState::Continue, // a name that is not text cannot be shown
                }
            })
        });
}

/// Every file below a folder, hidden ones too
pub fn plain_files(root: &str) -> Vec<String> {
    let found = Mutex::new(Vec::new());
    walk(root, true, &|path, _, dir| {
        let mut found = found.lock().unwrap();
        if !dir {
            found.push(path);
        }
        found.len() < MOST
    });
    found.into_inner().unwrap()
}

impl List {
    pub fn read(root: &str) -> List {
        let root = if root.len() > 1 { root.trim_end_matches('/') } else { root };
        let list = Mutex::new(List::default());
        walk(root, false, &|path, depth, dir| {
            // The place of the home folder is the same for all: only what comes after it is searched
            let rest = &path[root.len().min(path.len())..];
            let cut = rest.rfind('/').map_or(0, |i| i + 1);
            let (mut folder, mut name) = (String::with_capacity(cut), String::new());
            fold(&rest[..cut], &mut folder);
            fold(&rest[cut..], &mut name);
            let mut guard = list.lock().unwrap();
            let l = &mut *guard;
            l.entries.push(Entry {
                start: l.paths.len(),
                folded: l.folded.len(),
                folded_name: l.folded.len() + folder.len(),
                len: path.len() as u32,
                folded_len: (folder.len() + name.len()) as u32,
                depth,
                dir,
            });
            l.paths.push_str(&path);
            l.folded.push_str(&folder);
            l.folded.push_str(&name);
            l.entries.len() < MOST && l.paths.len() + l.folded.len() < MOST_BYTES
        });
        list.into_inner().unwrap()
    }

    fn path(&self, e: &Entry) -> &str {
        &self.paths[e.start..e.start + e.len as usize]
    }

    fn fits(&self, e: &Entry, kind_wanted: &str) -> bool {
        match kind_wanted {
            "" => true,
            "folder" => e.dir,
            k => !e.dir && kind(self.path(e)) == k,
        }
    }

    /// Files to look into: what a person wrote first, then the rest, near before deep
    pub fn files(&self, kind_wanted: &str) -> Vec<&str> {
        let mut files: Vec<(u8, u16, &str)> = self.entries.iter().filter(|e| !e.dir && self.fits(e, kind_wanted))
            .map(|e| (e, self.path(e)))
            .map(|(e, p)| (match kind(p) { "document" => 0, "code" => 2, _ => 1 }, e.depth, p)).collect();
        files.sort_unstable();
        files.into_iter().map(|f| f.2).collect()
    }

    fn score(&self, e: &Entry, words: &[&str], whole: &str) -> Option<i32> {
        let path = &self.folded[e.folded..e.folded + e.folded_len as usize];
        let name = &self.folded[e.folded_name..e.folded + e.folded_len as usize];
        let mut score = 0;
        let mut named = false;
        for word in words {
            if let Some(at) = name.find(word) {
                named = true;
                score += if at == 0 { 300 } else if !name.as_bytes()[at - 1].is_ascii_alphanumeric() { 200 } else { 80 };
            } else if !path.contains(word) {
                return None;
            }
        }
        if !named {
            return None;
        }
        score /= words.len() as i32;
        if name == whole || name.rsplit_once('.').is_some_and(|(stem, _)| stem == whole) {
            score += 400;
        } else if name.starts_with(whole) {
            score += 150;
        }
        Some(score + if e.dir { 20 } else { 0 } - 12 * i32::from(e.depth) - (name.len() as i32 / 4).min(40))
    }

    pub fn find(&self, ask: &Question) -> Vec<Hit> {
        let mut whole = String::new();
        fold(ask.q.trim(), &mut whole);
        let words: Vec<&str> = whole.split_whitespace().collect();
        let part = self.entries.len().div_ceil(hands(8)).max(1);
        let mut found: Vec<(i32, &Entry)> = std::thread::scope(|s| {
            let jobs: Vec<_> = self.entries.chunks(part).map(|chunk| {
                let (words, whole) = (&words, &whole);
                s.spawn(move || chunk.iter().filter_map(|e| Some((self.score(e, words, whole)?, e)))
                    .filter(|(_, e)| self.fits(e, &ask.kind)).collect::<Vec<_>>())
            }).collect();
            jobs.into_iter().flat_map(|j| j.join().unwrap_or_default()).collect()
        });
        found.sort_unstable_by_key(|f| (-f.0, f.1.start));
        // The date of a file has to be asked from the disk, so only for the best ones
        found.truncate(if ask.since > 0 { 20_000 } else { ask.limit * 5 });
        let now = crate::now();
        let mut hits: Vec<(i32, Hit)> = found.into_iter().filter_map(|(score, e)| {
            let hit = Hit::of(self.path(e), ask.since, String::new())?;
            let days = now.saturating_sub(hit.time) / 86_400_000;
            Some((score + match days { 0..=1 => 120, 2..=7 => 90, 8..=31 => 60, 32..=365 => 25, _ => 0 }, hit))
        }).collect();
        hits.sort_by_key(|h| -h.0);
        hits.truncate(ask.limit);
        hits.into_iter().map(|h| h.1).collect()
    }

}
