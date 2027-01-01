// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at sizes.rs, at dust, dua and gdu (one row for each folder of a tree) and at Storage of macOS (files only)
//! What is largest in a folder, as rows that never lie inside each other.
//!
//!   muda-core largest [--skip PATH]... -- FOLDER     each second and at the end one line:
//!       { ok, done, size, more, rows: [{ path, name, folder, id, size, changed, kept, open }] }, the largest first
//!
//! A file of 100 MB and more is a row; the folders around it are opened. A folder without one is a row as a whole.
//! `kept` says why a row is not the person's to throw away: hidden, steam, machine (a virtual one), name (no text).
//! `open` is a program that has it open. `id` is disk and number, to know it again. Follows no link and stays on
//! the disk; a folder that holds another disk or a skipped path is never a row. It only reads.

use crate::util;
use serde_json::{json, Value};
use std::collections::HashSet;
use std::ffi::OsString;
use std::io::Write;
use std::os::unix::ffi::OsStrExt;
use std::os::unix::fs::MetadataExt;
use std::path::{Path, PathBuf};
use std::process::ExitCode;
use std::time::{Duration, Instant};

const LARGE: u64 = 100 << 20;
const WORTH_A_ROW: u64 = 1 << 20;
const MOST_ROWS: usize = 100;
const PAUSE: Duration = Duration::from_secs(1);
const MACHINES: [&str; 5] = ["qcow2", "vdi", "vmdk", "vhd", "vhdx"];
const SHELVES_OF_PROGRAMS: [&str; 5] = [".local", ".local/share", ".config", ".var", ".var/app"];

#[derive(Clone, Copy, PartialEq)]
enum Kept {
    No,
    Hidden,
    Steam,
    Machine,
}

struct Row {
    path: PathBuf,
    folder: bool,
    id: (u64, u64),
    size: u64,
    changed: i64,
    kept: Kept,
}

struct Seen {
    size: u64,
    changed: i64,
    opened: bool,
}

struct OpenFile {
    path: PathBuf,
    program: String,
}

struct Search {
    disk: u64,
    home: PathBuf,
    skip: HashSet<PathBuf>,
    rows: Vec<Row>,
    several_names: HashSet<u64>,
    counted: u64,
    open: Vec<OpenFile>,
    told: Instant,
}

fn kept(path: &Path, folder: bool, around: Kept) -> Kept {
    let name = path.file_name().unwrap_or_default().as_bytes();
    let ending = path.extension().and_then(|e| e.to_str()).unwrap_or("").to_ascii_lowercase();
    if folder && name.eq_ignore_ascii_case(b"steamapps") {
        Kept::Steam
    } else if around != Kept::No {
        around
    } else if name.starts_with(b".") {
        Kept::Hidden
    } else if !folder && MACHINES.contains(&ending.as_str()) {
        Kept::Machine
    } else {
        Kept::No
    }
}

fn is_shelf(path: &Path, home: &Path) -> bool {
    let steam = |p: Option<&Path>| p.and_then(Path::file_name).is_some_and(|n| n.eq_ignore_ascii_case("steamapps"));
    let common = path.file_name().is_some_and(|n| n == "common") && steam(path.parent());
    steam(Some(path)) || common || path.strip_prefix(home).is_ok_and(|p| SHELVES_OF_PROGRAMS.iter().any(|s| p == Path::new(s)))
}

fn open_files(below: &Path) -> Vec<OpenFile> {
    let list = |p: PathBuf| std::fs::read_dir(p).into_iter().flatten().flatten();
    let mut found = Vec::new();
    for process in list("/proc".into()).filter(|e| e.file_name().as_bytes()[0].is_ascii_digit()) {
        for file in list(process.path().join("fd")) {
            if let Some(path) = std::fs::read_link(file.path()).ok().filter(|p| p != below && p.starts_with(below)) {
                found.push(OpenFile { path, program: util::read(process.path().join("comm")).trim().to_owned() });
            }
        }
    }
    found
}

impl Search {
    fn walk(&mut self, folder: &Path, around: Kept) -> std::io::Result<Seen> {
        let mut seen = Seen { size: 0, changed: 0, opened: is_shelf(folder, &self.home) };
        let mut deeper = Vec::new();
        for entry in std::fs::read_dir(folder).into_iter().flatten().flatten() {
            let Ok(info) = entry.metadata() else { continue };
            let size = info.blocks() * 512;
            if info.is_dir() {
                let path = entry.path();
                if info.dev() != self.disk || self.skip.contains(&path) {
                    seen.opened = true;
                } else {
                    deeper.push((path, info));
                }
                continue;
            }
            if !info.is_file() || (info.nlink() > 1 && !self.several_names.insert(info.ino())) {
                continue;
            }
            seen.size += size;
            self.counted += size;
            seen.changed = seen.changed.max(info.mtime());
            if size >= WORTH_A_ROW {
                let path = entry.path();
                let kept = kept(&path, false, around);
                seen.opened |= kept == Kept::Machine || (kept == Kept::No && size >= LARGE);
                self.rows.push(Row { path, folder: false, id: (info.dev(), info.ino()), size, changed: info.mtime(), kept });
            }
        }
        self.tell_in_time()?;
        for (path, info) in deeper {
            let first = self.rows.len();
            let kept = kept(&path, true, around);
            let own = info.blocks() * 512;
            self.counted += own;
            let inside = self.walk(&path, kept)?;
            let size = inside.size + own;
            let changed = inside.changed.max(info.mtime());
            seen.size += size;
            seen.changed = seen.changed.max(changed);
            seen.opened |= inside.opened;
            if !inside.opened {
                self.rows.truncate(first);
                if size >= WORTH_A_ROW {
                    self.rows.push(Row { path, folder: true, id: (info.dev(), info.ino()), size, changed, kept });
                }
            }
        }
        Ok(seen)
    }

    fn tell_in_time(&mut self) -> std::io::Result<()> {
        if self.told.elapsed() < PAUSE {
            return Ok(());
        }
        self.tell(false)?;
        self.told = Instant::now();
        Ok(())
    }

    fn tell(&self, done: bool) -> std::io::Result<()> {
        let stays_a_row = |r: &&Row| done || r.size >= LARGE;
        let mut rows: Vec<&Row> = self.rows.iter().filter(stays_a_row).collect();
        rows.sort_by(|a, b| b.size.cmp(&a.size).then_with(|| a.path.cmp(&b.path)));
        let more = rows.len().saturating_sub(MOST_ROWS);
        let rows: Vec<Value> = rows.into_iter().take(MOST_ROWS).map(|r| self.said(r)).collect();
        let line = json!({ "ok": true, "done": done, "size": self.counted, "more": more, "rows": rows });
        writeln!(std::io::stdout().lock(), "{line}")
    }

    fn said(&self, row: &Row) -> Value {
        let kept = match row.kept {
            _ if row.path.to_str().is_none() => "name",
            Kept::No => "",
            Kept::Hidden => "hidden",
            Kept::Steam => "steam",
            Kept::Machine => "machine",
        };
        let open = self.open.iter().find(|o| o.path.starts_with(&row.path)).map_or("", |o| o.program.as_str());
        json!({
            "path": row.path.to_string_lossy(), "name": row.path.file_name().unwrap_or_default().to_string_lossy(), "folder": row.folder,
            "id": format!("{}:{}", row.id.0, row.id.1), "size": row.size, "changed": row.changed, "kept": kept, "open": open
        })
    }
}

fn search(folder: &Path, skip: HashSet<PathBuf>) -> std::io::Result<()> {
    let info = folder.symlink_metadata()?;
    if !info.is_dir() {
        return Err(std::io::Error::other("This is no folder"));
    }
    std::fs::read_dir(folder)?;
    let home = util::home().canonicalize().unwrap_or_else(|_| util::home());
    let mut search = Search {
        disk: info.dev(),
        home,
        skip,
        rows: Vec::new(),
        several_names: HashSet::new(),
        counted: 0,
        open: open_files(folder),
        told: Instant::now(),
    };
    search.walk(folder, Kept::No)?;
    search.open = open_files(folder);
    search.tell(true)
}

pub fn main(args: impl Iterator<Item = OsString>) -> ExitCode {
    let (mut skip, mut folder, mut args) = (HashSet::new(), None, args);
    while let Some(arg) = args.next() {
        match arg.to_str() {
            Some("--skip") => skip.extend(args.next().map(PathBuf::from)),
            Some("--") => folder = args.next().map(PathBuf::from),
            _ => folder = None,
        }
    }
    let Some(folder) = folder else {
        eprintln!("usage: muda-core largest [--skip PATH]... -- FOLDER");
        return ExitCode::from(2);
    };
    match search(&folder, skip) {
        Ok(()) => ExitCode::SUCCESS,
        Err(error) => util::answer(Err(error)),
    }
}
