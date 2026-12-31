// SPDX-License-Identifier: GPL-3.0-or-later
//! Files from a tree into a folder of the user. Nothing that is there is written over, and a file has its name only when it is whole.
// New: looked at rsync (its --ignore-existing drops a file whose content differs), cp --update=none and KIO (both write under the real name)

use super::tree::{Kind, Tree};
use super::{pulse, Shared};
use serde_json::{json, Value};
use std::collections::BTreeMap;
use std::ffi::{CString, OsStr, OsString};
use std::fs::{self, File, FileTimes, OpenOptions};
use std::io::{self, Read, Write};
use std::os::fd::AsRawFd;
use std::os::unix::ffi::{OsStrExt, OsStringExt};
use std::os::unix::fs::{MetadataExt, OpenOptionsExt};
use std::path::{Path, PathBuf};
use std::sync::atomic::Ordering::Relaxed;

const ASIDE: &str = ".muda-part-";
const LONGEST_NAME: usize = 255;
const DEEPEST: usize = 128;
const NAMED: usize = 50;
const BATCH_FILES: usize = 400;
const BATCH_BYTES: u64 = 256 << 20;

#[derive(Default)]
pub struct Some50 {
    count: u64,
    names: Vec<String>,
}

impl Some50 {
    pub fn add(&mut self, name: impl Into<String>) {
        self.count += 1;
        if self.names.len() < NAMED {
            self.names.push(name.into());
        }
    }

    fn told(&self) -> Value {
        json!({"count": self.count, "names": self.names})
    }
}

#[derive(Default)]
pub struct Report {
    pub files: u64,
    pub bytes: u64,
    pub there: u64,
    pub renamed: Some50,
    pub links: Some50,
    pub special: Some50,
    pub hidden: Some50,
    pub cloud: Some50,
    pub closed: Some50,
    pub failed: Some50,
}

impl Report {
    pub fn told(&self) -> Value {
        json!({"files": self.files, "bytes": self.bytes, "there": self.there, "renamed": self.renamed.told(), "links": self.links.told(), "special": self.special.told(),
               "hidden": self.hidden.told(), "cloud": self.cloud.told(), "closed": self.closed.told(), "failed": self.failed.told()})
    }
}

#[derive(Debug, PartialEq, Clone, Copy)]
pub enum End {
    Stopped,
    Gone,
    Full,
}

struct Waiting {
    aside: PathBuf,
    folder: PathBuf,
    name: OsString,
    size: u64,
}

pub struct Copier<'a> {
    pub shared: &'a Shared,
    pub report: Report,
    from: String,
    batch: Vec<Waiting>,
    batch_bytes: u64,
    number: u64,
}

fn text(path: &Path) -> String {
    path.to_string_lossy().chars().map(|c| if c.is_control() { '\u{fffd}' } else { c }).collect()
}

fn cut(bytes: &[u8], most: usize) -> &[u8] {
    let mut end = bytes.len().min(most);
    while end > 0 && end < bytes.len() && bytes[end] & 0xC0 == 0x80 {
        end -= 1;
    }
    &bytes[..end]
}

fn with_ending(name: &OsStr, ending: &str) -> OsString {
    let all = name.as_bytes();
    let dot = all.iter().rposition(|b| *b == b'.').filter(|at| *at > 0 && all.len() - at <= 12).unwrap_or(all.len());
    let (stem, extension) = all.split_at(dot);
    let stem = cut(stem, LONGEST_NAME - ending.len() - extension.len());
    OsString::from_vec([stem, ending.as_bytes(), extension].concat())
}

fn rename_to_free(from: &Path, to: &Path) -> io::Result<()> {
    let (from, to) = (CString::new(from.as_os_str().as_bytes())?, CString::new(to.as_os_str().as_bytes())?);
    let done = unsafe { libc::renameat2(libc::AT_FDCWD, from.as_ptr(), libc::AT_FDCWD, to.as_ptr(), libc::RENAME_NOREPLACE) };
    if done == 0 { Ok(()) } else { Err(io::Error::last_os_error()) }
}

fn write_out(folder: &Path) -> io::Result<()> {
    let folder = File::open(folder)?;
    if unsafe { libc::syncfs(folder.as_raw_fd()) } == 0 { Ok(()) } else { Err(io::Error::last_os_error()) }
}

impl<'a> Copier<'a> {
    pub fn new(shared: &'a Shared, from: &str) -> Copier<'a> {
        let plain: String = from.chars().filter(|c| !c.is_control() && *c != '/').take(40).collect();
        Copier { shared, report: Report::default(), from: if plain.trim().is_empty() { "old".into() } else { plain.trim().into() }, batch: Vec::new(), batch_bytes: 0, number: 0 }
    }

    fn names(&self, name: &OsStr) -> impl Iterator<Item = OsString> {
        let (name, from) = (name.to_os_string(), self.from.clone());
        (0..1000).map(move |n| match n {
            0 => with_ending(&name, ""),
            1 => with_ending(&name, &format!(" (from {from})")),
            n => with_ending(&name, &format!(" (from {from} {n})")),
        })
    }

    fn same(&self, a: &mut File, b: &Path, buffers: &mut (Vec<u8>, Vec<u8>)) -> io::Result<bool> {
        let mut b = File::open(b)?;
        loop {
            if self.shared.stopped() {
                return Err(io::ErrorKind::Interrupted.into());
            }
            pulse();
            let got = a.read(&mut buffers.0)?;
            if got == 0 {
                return Ok(b.read(&mut buffers.1[..1])? == 0);
            }
            if b.read_exact(&mut buffers.1[..got]).is_err() || buffers.0[..got] != buffers.1[..got] {
                return Ok(false);
            }
        }
    }

    fn is_there(&self, folder: &Path, name: &OsStr, size: u64, mut open: impl FnMut() -> io::Result<File>) -> io::Result<bool> {
        let mut buffers = (Vec::new(), Vec::new());
        for name in self.names(name) {
            let here = folder.join(&name);
            if fs::symlink_metadata(&here).is_err() {
                return Ok(false);
            }
            if here.metadata().is_ok_and(|m| m.is_file() && m.len() == size) {
                if buffers.0.is_empty() {
                    buffers = (vec![0; 1 << 18], vec![0; 1 << 18]);
                }
                if self.same(&mut open()?, &here, &mut buffers)? {
                    return Ok(true);
                }
            }
        }
        Err(io::ErrorKind::AlreadyExists.into())
    }

    fn folder(&mut self, to: &Path, name: &OsStr) -> io::Result<PathBuf> {
        for name in self.names(name) {
            let here = to.join(name);
            match fs::create_dir(&here) {
                Ok(()) => return Ok(here),
                Err(e) if e.kind() == io::ErrorKind::AlreadyExists && here.is_dir() => return Ok(here),
                Err(e) if e.kind() == io::ErrorKind::AlreadyExists => {}
                Err(e) => return Err(e),
            }
        }
        Err(io::ErrorKind::AlreadyExists.into())
    }

    fn remove_left_over(folder: &Path) {
        for entry in fs::read_dir(folder).into_iter().flatten().flatten() {
            let ours = entry.file_name().as_bytes().strip_prefix(ASIDE.as_bytes()).is_some_and(|n| !n.is_empty() && n.iter().all(u8::is_ascii_digit));
            if ours && entry.file_type().is_ok_and(|t| t.is_file()) {
                let _ = fs::remove_file(entry.path());
            }
        }
    }

    fn write_aside(&mut self, folder: &Path, source: &mut dyn Read, times: Option<FileTimes>, runs: bool) -> io::Result<(PathBuf, u64)> {
        self.number += 1;
        let aside = folder.join(format!("{ASIDE}{}", self.number));
        let mut out = OpenOptions::new().write(true).create_new(true).mode(if runs { 0o777 } else { 0o666 }).open(&aside)?;
        let mut size = 0;
        let mut buffer = vec![0; 1 << 20];
        let done = loop {
            if self.shared.stopped() {
                break Err(io::ErrorKind::Interrupted.into());
            }
            pulse();
            let got = match source.read(&mut buffer) {
                Ok(0) => break Ok(()),
                Ok(got) => got,
                Err(e) => break Err(e),
            };
            super::rest();
            if let Err(e) = out.write_all(&buffer[..got]) {
                break Err(if e.kind() == io::ErrorKind::StorageFull || e.raw_os_error() == Some(libc::EDQUOT) { io::ErrorKind::StorageFull.into() } else { e });
            }
            size += got as u64;
            self.shared.bytes.fetch_add(got as u64, Relaxed);
        };
        super::rest();
        if let Err(e) = done {
            let _ = fs::remove_file(&aside);
            return Err(e);
        }
        if let Some(times) = times {
            let _ = out.set_times(times);
        }
        Ok((aside, size))
    }

    pub fn give_names(&mut self) -> Vec<PathBuf> {
        let mut out = Vec::new();
        let batch = std::mem::take(&mut self.batch);
        self.batch_bytes = 0;
        let mut written: BTreeMap<u64, Option<String>> = BTreeMap::new();
        for one in batch {
            let device = one.folder.metadata().map_or(0, |m| m.dev());
            let lost = written.entry(device).or_insert_with(|| write_out(&one.folder).err().map(|e| e.to_string())).clone();
            let mut last: io::Error = lost.map_or_else(|| io::ErrorKind::AlreadyExists.into(), io::Error::other);
            let mut given = None;
            for name in self.names(&one.name).take_while(|_| last.kind() == io::ErrorKind::AlreadyExists).collect::<Vec<_>>() {
                let to = one.folder.join(&name);
                match rename_to_free(&one.aside, &to) {
                    Ok(()) => {
                        given = Some((to, name));
                        break;
                    }
                    Err(e) if e.kind() == io::ErrorKind::AlreadyExists => {}
                    Err(e) => {
                        last = e;
                        break;
                    }
                }
            }
            if let Some((to, name)) = given {
                self.report.files += 1;
                self.report.bytes += one.size;
                if name != one.name {
                    self.report.renamed.add(text(&to));
                }
                out.push(to);
            } else {
                let _ = fs::remove_file(&one.aside);
                self.report.failed.add(format!("{}: {last}", text(&one.folder.join(&one.name))));
            }
        }
        out
    }

    fn one(&mut self, tree: &Tree, path: &Path, folder: &Path, name: &OsStr, size: u64) -> io::Result<()> {
        let there = self.is_there(folder, name, size, || tree.file(path));
        super::rest();
        if there? {
            self.report.there += 1;
            self.shared.bytes.fetch_add(size, Relaxed);
            return Ok(());
        }
        let mut source = tree.file(path)?;
        let about = source.metadata()?;
        let times = about.modified().ok().map(|t| FileTimes::new().set_modified(t));
        let runs = tree.unix && about.mode() & 0o100 != 0;
        let (aside, size) = self.write_aside(folder, &mut source, times, runs)?;
        self.batch.push(Waiting { aside, folder: folder.into(), name: name.into(), size });
        self.batch_bytes += size;
        if self.batch.len() >= BATCH_FILES || self.batch_bytes >= BATCH_BYTES {
            self.give_names();
        }
        Ok(())
    }

    fn ended(&self, error: &io::Error) -> Option<End> {
        if self.shared.stopped() {
            Some(End::Stopped)
        } else if error.kind() == io::ErrorKind::StorageFull {
            Some(End::Full)
        } else if !self.shared.there() {
            Some(End::Gone)
        } else {
            None
        }
    }

    pub fn bring(&mut self, tree: &Tree, from: &Path, to: &Path, depth: usize) -> Result<(), End> {
        let listed = tree.list(from);
        super::rest();
        let items = match listed {
            Ok(items) => items,
            Err(e) => {
                if let Some(end) = self.ended(&e) {
                    return Err(end);
                }
                match e.kind() {
                    io::ErrorKind::PermissionDenied => self.report.closed.add(text(from)),
                    _ => self.report.failed.add(format!("{}: {e}", text(from))),
                }
                return Ok(());
            }
        };
        Self::remove_left_over(to);
        for item in items {
            if self.shared.stopped() {
                return Err(End::Stopped);
            }
            let path = from.join(&item.name);
            match item.kind {
                Kind::Hidden => self.report.hidden.add(text(&path)),
                Kind::Link => self.report.links.add(text(&path)),
                Kind::Special => self.report.special.add(text(&path)),
                Kind::Cloud => self.report.cloud.add(text(&path)),
                Kind::Folder if depth >= DEEPEST => self.report.failed.add(format!("{}: too deep", text(&path))),
                Kind::Folder => match self.folder(to, &item.name) {
                    Ok(folder) => self.bring(tree, &path, &folder, depth + 1)?,
                    Err(e) => match self.ended(&e) {
                        Some(end) => return Err(end),
                        None => self.report.failed.add(format!("{}: {e}", text(&path))),
                    },
                },
                Kind::File => {
                    self.shared.say_now(&item.name.to_string_lossy());
                    let Err(e) = self.one(tree, &path, to, &item.name, item.size) else { continue };
                    match self.ended(&e) {
                        Some(end) => return Err(end),
                        None if e.kind() == io::ErrorKind::PermissionDenied => self.report.closed.add(text(&path)),
                        None => self.report.failed.add(format!("{}: {e}", text(&path))),
                    }
                }
            }
        }
        Ok(())
    }

    pub fn bring_one(&mut self, bytes: &[u8], to: &Path, name: &OsStr) -> io::Result<PathBuf> {
        fs::create_dir_all(to)?;
        Self::remove_left_over(to);
        for name in self.names(name) {
            let here = to.join(&name);
            if fs::symlink_metadata(&here).is_err() {
                break;
            }
            if here.metadata().is_ok_and(|m| m.is_file() && m.len() == bytes.len() as u64) && fs::read(&here)? == bytes {
                self.report.there += 1;
                return Ok(here);
            }
        }
        let (aside, size) = self.write_aside(to, &mut &bytes[..], None, false)?;
        self.batch.push(Waiting { aside, folder: to.into(), name: name.into(), size });
        self.give_names().pop().ok_or_else(|| io::ErrorKind::AlreadyExists.into())
    }
}
