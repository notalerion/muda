// SPDX-License-Identifier: GPL-3.0-or-later
//! Looking into a folder that somebody else filled. The kernel follows no link in it and does not leave it (openat2).
// New: looked at the crates cap-std and openat2 (more than the one call that is needed) and at sizes.rs (follows mounts, only counts)

use rustix::fs::{openat2, Mode, OFlags, ResolveFlags};
use std::ffi::{OsStr, OsString};
use std::fs::{self, File};
use std::io;
use std::os::fd::AsRawFd;
use std::os::unix::ffi::OsStrExt;
use std::os::unix::fs::{FileTypeExt, MetadataExt};
use std::path::{Path, PathBuf};

// https://learn.microsoft.com/en-us/windows/win32/fileio/file-attribute-constants (OFFLINE, RECALL_ON_OPEN, RECALL_ON_DATA_ACCESS)
const CLOUD: u32 = 0x1000 | 0x4_0000 | 0x40_0000;
// https://learn.microsoft.com/en-us/windows/win32/fileio/master-file-table (small files lie in the table itself and take no block)
const LARGEST_IN_TABLE: u64 = 4096;
const OF_WINDOWS: [&str; 3] = ["desktop.ini", "thumbs.db", "ehthumbs.db"];

#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Kind {
    Folder,
    File,
    Link,
    Special,
    Hidden,
    Cloud,
}

pub struct Item {
    pub name: OsString,
    pub kind: Kind,
    pub size: u64,
}

pub struct Tree {
    root: File,
    pub unix: bool,
}

fn only_a_name(about: &fs::Metadata) -> bool {
    about.is_file() && about.size() > LARGEST_IN_TABLE && about.blocks() == 0
}

fn in_the_cloud(path: &Path) -> bool {
    let mut flags = [0u8; 4];
    rustix::fs::lgetxattr(path, c"system.ntfs_attrib", &mut flags).is_ok_and(|got| got == 4) && u32::from_le_bytes(flags) & CLOUD != 0
}

impl Tree {
    pub fn new(folder: &Path) -> io::Result<Tree> {
        let root = File::open(folder)?;
        let unix = rustix::fs::fstatfs(&root).is_ok_and(|about| [0xEF53, 0x9123_683E, 0x5846_5342, 0xF2F5_2010, 0x0102_1994].contains(&(about.f_type as i64 & 0xFFFF_FFFF)));
        Ok(Tree { root, unix })
    }

    fn at(&self, path: &Path, flags: OFlags) -> io::Result<File> {
        let path = if path.as_os_str().is_empty() { Path::new(".") } else { path };
        let beneath = ResolveFlags::BENEATH | ResolveFlags::NO_SYMLINKS | ResolveFlags::NO_MAGICLINKS | ResolveFlags::NO_XDEV;
        Ok(openat2(&self.root, path, flags | OFlags::RDONLY | OFlags::CLOEXEC | OFlags::NOFOLLOW, Mode::empty(), beneath)?.into())
    }

    pub fn file(&self, path: &Path) -> io::Result<File> {
        let file = self.at(path, OFlags::NONBLOCK | OFlags::NOCTTY)?;
        if file.metadata()?.is_file() { Ok(file) } else { Err(io::ErrorKind::InvalidInput.into()) }
    }

    pub fn is_folder(&self, path: &Path) -> bool {
        self.at(path, OFlags::DIRECTORY | OFlags::PATH).is_ok()
    }

    pub fn text(&self, path: &Path) -> String {
        use io::Read;
        let mut out = Vec::new();
        let read = self.file(path).and_then(|f| f.take(4 << 20).read_to_end(&mut out));
        if read.is_ok() { String::from_utf8_lossy(&out).into_owned() } else { String::new() }
    }

    pub fn list(&self, path: &Path) -> io::Result<Vec<Item>> {
        let folder = self.at(path, OFlags::DIRECTORY)?;
        let mut out = Vec::new();
        for entry in fs::read_dir(format!("/proc/self/fd/{}", folder.as_raw_fd()))? {
            super::pulse();
            let entry = entry?;
            let name = entry.file_name();
            let Ok(about) = entry.metadata() else { continue };
            let of = about.file_type();
            let kind = if hidden(&name) {
                Kind::Hidden
            } else if of.is_symlink() {
                Kind::Link
            } else if of.is_fifo() || of.is_socket() || of.is_block_device() || of.is_char_device() {
                Kind::Special
            } else if !self.unix && (only_a_name(&about) || in_the_cloud(&entry.path())) {
                Kind::Cloud
            } else if of.is_dir() {
                Kind::Folder
            } else {
                Kind::File
            };
            out.push(Item { name, kind, size: about.size() });
        }
        out.sort_by(|a, b| a.name.cmp(&b.name));
        Ok(out)
    }

    pub fn folders(&self, path: &Path) -> Vec<PathBuf> {
        self.list(path).unwrap_or_default().into_iter().filter(|i| i.kind == Kind::Folder).map(|i| path.join(i.name)).collect()
    }
}

fn hidden(name: &OsStr) -> bool {
    name.as_bytes().first() == Some(&b'.') || OF_WINDOWS.iter().any(|w| name.eq_ignore_ascii_case(w))
}
