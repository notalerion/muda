// SPDX-License-Identifier: GPL-3.0-or-later
//! What folders take on the disk, as `du -xs -B1` says it, with several threads.
//!
//!   muda-core sizes [--skip PATH]... -- PATH...     a line each: BYTES, a tab, PATH
//!
//! Stays on the disk of each path and follows no link. A file with several names counts once, for the first
//! path that has it. What cannot be read is left out. It only reads.

use std::collections::{HashMap, HashSet};
use std::ffi::OsString;
use std::io::Write;
use std::os::unix::ffi::OsStrExt;
use std::os::unix::fs::MetadataExt;
use std::path::PathBuf;
use std::process::ExitCode;
use std::sync::{Condvar, Mutex};

struct Folder {
    path: PathBuf,
    /// Which of the asked paths it belongs to, and the disk of that
    of: usize,
    disk: u64,
}

#[derive(Default)]
struct Work {
    folders: Vec<Folder>,
    /// Threads that read a folder now and may still find others
    busy: usize,
}

#[derive(Default)]
struct Found {
    bytes: Vec<u64>,
    /// Files with several names: by disk and number, the first path that has it and the size
    shared: HashMap<(u64, u64), (usize, u64)>,
}

fn read(folder: &Folder, skip: &HashSet<PathBuf>, found: &mut Found) -> Vec<Folder> {
    let mut deeper = Vec::new();
    for entry in std::fs::read_dir(&folder.path).into_iter().flatten().flatten() {
        let Ok(info) = entry.metadata() else { continue };
        if !skip.is_empty() && skip.contains(&entry.path()) {
            continue;
        }
        let size = info.blocks() * 512;
        if info.is_dir() {
            if info.dev() == folder.disk {
                found.bytes[folder.of] += size;
                deeper.push(Folder { path: entry.path(), ..*folder });
            }
        } else if info.nlink() > 1 {
            let first = found.shared.entry((info.dev(), info.ino())).or_insert((folder.of, size));
            first.0 = first.0.min(folder.of);
        } else {
            found.bytes[folder.of] += size;
        }
    }
    deeper
}

fn walk(work: &Mutex<Work>, more: &Condvar, skip: &HashSet<PathBuf>, asked: usize) -> Found {
    let mut found = Found { bytes: vec![0; asked], ..Found::default() };
    let mut now = work.lock().unwrap();
    loop {
        if let Some(folder) = now.folders.pop() {
            now.busy += 1;
            drop(now);
            let deeper = read(&folder, skip, &mut found);
            now = work.lock().unwrap();
            now.busy -= 1;
            now.folders.extend(deeper);
            if now.folders.len() > 1 || now.busy == 0 {
                more.notify_all();
            }
        } else if now.busy == 0 {
            return found;
        } else {
            now = more.wait(now).unwrap();
        }
    }
}

/// Bytes of each path
pub fn of(paths: &[PathBuf], skip: &HashSet<PathBuf>) -> Vec<u64> {
    let infos: Vec<_> = paths.iter().map(|p| p.symlink_metadata().ok()).collect();
    let mut bytes: Vec<u64> = infos.iter().map(|i| i.as_ref().map_or(0, |i| i.blocks() * 512)).collect();
    let first = infos.iter().enumerate().filter_map(|(of, i)| Some((of, i.as_ref().filter(|i| i.is_dir())?.dev())));
    let folders = first.map(|(of, disk)| Folder { path: paths[of].clone(), of, disk }).collect();

    let (work, more) = (Mutex::new(Work { folders, busy: 0 }), Condvar::new());
    let threads = std::thread::available_parallelism().map_or(1, |n| n.get()).min(8);
    let mut shared: HashMap<(u64, u64), (usize, u64)> = HashMap::new();
    std::thread::scope(|scope| {
        let all: Vec<_> = (0..threads).map(|_| scope.spawn(|| walk(&work, &more, skip, paths.len()))).collect();
        for found in all.into_iter().filter_map(|t| t.join().ok()) {
            bytes.iter_mut().zip(found.bytes).for_each(|(all, own)| *all += own);
            for (file, (of, size)) in found.shared {
                let first = shared.entry(file).or_insert((of, size));
                first.0 = first.0.min(of);
            }
        }
    });
    shared.into_values().for_each(|(of, size)| bytes[of] += size);
    bytes
}

pub fn main(args: impl Iterator<Item = OsString>) -> ExitCode {
    let (mut skip, mut paths, mut args) = (HashSet::new(), Vec::new(), args);
    while let Some(arg) = args.next() {
        match arg.to_str() {
            Some("--skip") => skip.extend(args.next().map(PathBuf::from)),
            Some("--") => paths.extend(args.by_ref().map(PathBuf::from)),
            _ => {
                eprintln!("usage: muda-core sizes [--skip PATH]... -- PATH...");
                return ExitCode::from(2);
            }
        }
    }
    let bytes = of(&paths, &skip);

    let mut out = Vec::new();
    for (path, size) in paths.iter().zip(bytes) {
        if path.symlink_metadata().is_ok() {
            out.extend(format!("{size}\t").bytes());
            out.extend(path.as_os_str().as_bytes());
            out.push(b'\n');
        }
    }
    match std::io::stdout().write_all(&out) {
        Ok(()) => ExitCode::SUCCESS,
        Err(_) => ExitCode::FAILURE,
    }
}
