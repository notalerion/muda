// SPDX-License-Identifier: GPL-3.0-or-later
//! The folders of deleted files: the one at home and one on each drive that is plugged in.
//! New: looked at `gio trash --empty` (gvfs 1.62, deletes in the background after it has answered) and trashimpl.cpp of KIO 6.33
//!
//!   muda-core bins ask [PLACE]            { ok, count, token, bins: [{ place, count }] }, place: "" at home, else where the drive is
//!   muda-core bins measure [PLACE]        the same with `size` in bytes, for each and together
//!   muda-core bins empty TOKEN [PLACE]    deletes for ever exactly what the token of the same question named: { ok, left }.
//!                                         Something else is there by now: { ok: false, askAgain, ... } and a new token
//!
//! https://specifications.freedesktop.org/trash/latest/. On a drive only folders of this user count, and none that is a link:
//! somebody else may have written the drive. Network folders and drives that can only be read are left out.

use crate::{sizes, util};
use serde_json::{json, Value};
use sha2::{Digest, Sha256};
use std::collections::HashSet;
use std::ffi::{OsStr, OsString};
use std::fs::{self, File, OpenOptions};
use std::io;
use std::os::fd::AsRawFd;
use std::os::unix::ffi::{OsStrExt, OsStringExt};
use std::os::unix::fs::{MetadataExt, OpenOptionsExt, PermissionsExt};
use std::path::{Path, PathBuf};
use std::process::ExitCode;

#[derive(Clone, PartialEq, Eq, PartialOrd, Ord)]
pub struct Drive {
    pub id: String,
    pub place: PathBuf,
}

pub struct Bin {
    pub place: PathBuf,
    pub path: PathBuf,
    files: File,
    info: Option<File>,
}

pub fn me() -> u32 {
    rustix::process::getuid().as_raw()
}

fn unescaped(text: &str) -> PathBuf {
    let bytes = text.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut at = 0;
    while at < bytes.len() {
        let octal = (bytes[at] == b'\\').then(|| text.get(at + 1..at + 4)).flatten().and_then(|o| u8::from_str_radix(o, 8).ok());
        out.push(octal.unwrap_or(bytes[at]));
        at += if octal.is_some() { 4 } else { 1 };
    }
    OsString::from_vec(out).into()
}

/// A line of https://man7.org/linux/man-pages/man5/proc_pid_mountinfo.5.html
pub struct Mount {
    id: String,
    pub place: PathBuf,
    pub asked: String,
    pub kind: String,
    pub source: String,
    pub state: String,
}

pub fn mounts() -> Vec<Mount> {
    let one = |line: &str| {
        let (mount, system) = line.split_once(" - ")?;
        let [id, _, _, _, place, asked, ..] = mount.split(' ').collect::<Vec<_>>()[..] else { return None };
        let [kind, source, state] = system.splitn(3, ' ').collect::<Vec<_>>()[..] else { return None };
        Some(Mount { id: id.into(), place: unescaped(place), asked: asked.into(), kind: kind.into(), source: source.into(), state: state.into() })
    };
    util::read("/proc/self/mountinfo").lines().filter_map(one).collect()
}

pub fn has(options: &str, word: &str) -> bool {
    options.split(',').any(|o| o == word)
}

/// Disks of this computer and what is plugged in, where something can be written.
pub fn drives(mounts: &[Mount]) -> Vec<Drive> {
    let open = mounts.iter().filter(|m| m.source.starts_with("/dev/") && !has(&m.asked, "ro") && !has(&m.state, "ro"));
    open.map(|m| Drive { id: m.id.clone(), place: m.place.clone() }).filter(|drive| drive.place.is_dir()).collect()
}

fn held(folder: &File) -> PathBuf {
    format!("/proc/self/fd/{}", folder.as_raw_fd()).into()
}

fn folder(path: &Path, flags: i32) -> io::Result<File> {
    OpenOptions::new().read(true).custom_flags(libc::O_DIRECTORY | flags).open(path)
}

fn within(parent: &File, name: impl AsRef<Path>) -> io::Result<File> {
    folder(&held(parent).join(name), libc::O_NOFOLLOW)
}

fn bin(place: &Path, path: PathBuf, whole: &File) -> io::Result<Bin> {
    Ok(Bin { place: place.into(), path, files: within(whole, "files")?, info: within(whole, "info").ok() })
}

pub fn at_home() -> Option<Bin> {
    let path = util::data_home().join("Trash").canonicalize().ok()?;
    bin(Path::new(""), path.clone(), &folder(&path, 0).ok()?).ok()
}

pub fn on_drive(place: &Path) -> Vec<Bin> {
    let Ok(top) = folder(place, libc::O_NOFOLLOW) else { return vec![] };
    let disk = top.metadata().map_or(0, |m| m.dev());
    let own = |whole: &File| whole.metadata().is_ok_and(|m| m.uid() == me() && m.dev() == disk);
    let (shared, alone) = (Path::new(".Trash").join(me().to_string()), PathBuf::from(format!(".Trash-{}", me())));
    let of_all = within(&top, ".Trash").ok().filter(|f| f.metadata().is_ok_and(|m| m.mode() & libc::S_ISVTX != 0));
    let whole = [(shared, of_all.and_then(|f| within(&f, me().to_string()).ok())), (alone.clone(), within(&top, &alone).ok())];
    whole.into_iter().filter_map(|(name, f)| bin(place, place.join(name), &f.filter(own)?).ok()).collect()
}

fn all(only: Option<&Path>) -> Vec<Bin> {
    let mounts = mounts();
    let drives = drives(&mounts).into_iter().map(|d| d.place).filter(|p| only.is_none_or(|o| o == p));
    let mut seen = HashSet::new();
    let holds_a_disk = |bin: &Bin| mounts.iter().any(|m| m.place != bin.path && m.place.starts_with(&bin.path));
    let home = if only.is_none() { at_home() } else { None };
    home.into_iter()
        .chain(drives.flat_map(|p| on_drive(&p)))
        .filter(|b| b.files.metadata().is_ok_and(|m| seen.insert((m.dev(), m.ino()))) && !holds_a_disk(b))
        .collect()
}

impl Bin {
    fn names(&self) -> Vec<OsString> {
        let mut names: Vec<_> = fs::read_dir(held(&self.files)).into_iter().flatten().flatten().map(|e| e.file_name()).collect();
        names.sort();
        names
    }

    pub fn count(&self) -> usize {
        fs::read_dir(held(&self.files)).map_or(0, |all| all.flatten().count())
    }
}

struct Question {
    bins: Vec<(Bin, Vec<OsString>)>,
    token: String,
}

fn question(only: Option<&Path>) -> Question {
    let mut sum = Sha256::new();
    let mut add = |part: &[u8]| {
        sum.update(part.len().to_le_bytes());
        sum.update(part);
    };
    let bins: Vec<_> = all(only).into_iter().map(|b| (b.names(), b)).map(|(names, b)| (b, names)).collect();
    for (bin, names) in &bins {
        add(bin.path.as_os_str().as_bytes());
        add(&names.len().to_le_bytes());
        for name in names {
            let about = fs::symlink_metadata(held(&bin.files).join(name)).map_or([0; 3], |m| [m.mtime(), m.mtime_nsec(), m.size() as i64]);
            add(name.as_bytes());
            about.iter().for_each(|n| add(&n.to_le_bytes()));
        }
    }
    Question { bins, token: sum.finalize().iter().map(|b| format!("{b:02x}")).collect() }
}

fn told(asked: &Question, measured: bool) -> Value {
    let sizes = if measured { sizes::of(&asked.bins.iter().map(|(b, _)| b.path.join("files")).collect::<Vec<_>>(), &HashSet::new()) } else { vec![] };
    let mut bins: Vec<Value> = vec![];
    for (at, (bin, names)) in asked.bins.iter().enumerate().filter(|(_, (_, names))| !names.is_empty()) {
        let place = bin.place.to_string_lossy();
        let size = sizes.get(at).copied().unwrap_or(0);
        match bins.iter_mut().find(|b| b["place"] == *place) {
            Some(same) => {
                same["count"] = json!(same["count"].as_u64().unwrap_or(0) + names.len() as u64);
                same["size"] = json!(same["size"].as_u64().unwrap_or(0) + size);
            }
            None => bins.push(json!({ "place": place, "count": names.len(), "size": size })),
        }
    }
    let sum = |key: &str| bins.iter().filter_map(|b| b[key].as_u64()).sum::<u64>();
    let (count, size) = (sum("count"), sum("size"));
    if !measured {
        bins.iter_mut().filter_map(Value::as_object_mut).for_each(|b| drop(b.remove("size")));
        return json!({ "ok": true, "count": count, "token": asked.token, "bins": bins });
    }
    json!({ "ok": true, "count": count, "size": size, "token": asked.token, "bins": bins })
}

fn allow_deleting_in(path: &Path) {
    let Ok(here) = folder(path, libc::O_NOFOLLOW) else { return };
    if let Ok(about) = here.metadata() {
        let _ = here.set_permissions(fs::Permissions::from_mode(about.mode() | 0o700));
    }
    for entry in fs::read_dir(held(&here)).into_iter().flatten().flatten() {
        if entry.file_type().is_ok_and(|t| t.is_dir()) {
            allow_deleting_in(&entry.path());
        }
    }
}

fn delete(path: &Path) -> io::Result<()> {
    if !fs::symlink_metadata(path)?.is_dir() {
        return fs::remove_file(path);
    }
    fs::remove_dir_all(path).or_else(|_| {
        allow_deleting_in(path);
        fs::remove_dir_all(path)
    })
}

fn info_name(name: &OsStr) -> OsString {
    let mut name = name.to_owned();
    name.push(".trashinfo");
    name
}

fn empty(token: &str, only: Option<&Path>) -> Value {
    let asked = question(only);
    if asked.token != token {
        let mut said = told(&asked, false);
        said["ok"] = json!(false);
        said["askAgain"] = json!(true);
        said["error"] = json!("The Recycle Bin has changed");
        return said;
    }
    let mut left = 0;
    for (bin, names) in &asked.bins {
        for name in names {
            match delete(&held(&bin.files).join(name)) {
                Err(error) if error.kind() != io::ErrorKind::NotFound => left += 1,
                _ => {
                    if let Some(info) = &bin.info {
                        let _ = fs::remove_file(held(info).join(info_name(name)));
                    }
                }
            }
        }
    }
    if left > 0 {
        return json!({ "ok": false, "left": left, "error": "Not everything in the Recycle Bin could be deleted" });
    }
    json!({ "ok": true, "left": 0 })
}

pub fn main(args: &[String]) -> ExitCode {
    let args: Vec<&str> = args.iter().map(String::as_str).collect();
    let said = match args[..] {
        ["ask"] => told(&question(None), false),
        ["ask", place] => told(&question(Some(Path::new(place))), false),
        ["measure"] => told(&question(None), true),
        ["measure", place] => told(&question(Some(Path::new(place))), true),
        ["empty", token] => empty(token, None),
        ["empty", token, place] => empty(token, Some(Path::new(place))),
        _ => json!({ "ok": false, "error": "usage: muda-core bins ask [PLACE] | measure [PLACE] | empty TOKEN [PLACE]" }),
    };
    println!("{said}");
    if said["ok"] == true { ExitCode::SUCCESS } else { ExitCode::FAILURE }
}
