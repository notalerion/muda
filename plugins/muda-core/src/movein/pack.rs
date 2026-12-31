// SPDX-License-Identifier: GPL-3.0-or-later
//! The file that Muda saves for another computer: a tar with muda.json and pictures/N.EXT, all of it encrypted by gpg when Wi-Fi is in it.
//! It is read whole into memory and checked before anything of it is used. Decrypted, it is on no disk.
// From: https://www.gnu.org/software/tar/manual/html_node/Standard.html (the header)
// New: looked at the crate tar (unpacks links, long names and devices, all of which would have to be refused again)

use crate::util;
use serde_json::Value;
use std::collections::BTreeMap;
use std::fs;
use std::io::{Read, Write};
use std::os::unix::fs::{DirBuilderExt, OpenOptionsExt};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};

const BLOCK: usize = 512;
pub const MOST: u64 = 256 << 20;
const MOST_WORDS: usize = 8 << 20;
const WORDS: &str = "muda.json";
const PICTURES: [&str; 11] = ["jpg", "jpeg", "png", "webp", "avif", "jxl", "gif", "mp4", "webm", "mkv", "mov"];
pub const VERSION: u64 = 1;

pub type Refused = &'static str;

pub struct Pack {
    pub words: Value,
    pub pictures: BTreeMap<String, Vec<u8>>,
}

pub fn ending(name: &str) -> Option<&str> {
    name.rsplit_once('.').map(|(_, e)| e).filter(|e| PICTURES.contains(e))
}

fn allowed(name: &str) -> bool {
    let picture = || {
        let (number, _) = name.strip_prefix("pictures/")?.split_once('.')?;
        let digits = (1..=3).contains(&number.len()) && number.bytes().all(|b| b.is_ascii_digit());
        (digits && name.matches('.').count() == 1 && ending(name).is_some()).then_some(())
    };
    name == WORDS || picture().is_some()
}

fn sum(header: &[u8]) -> u64 {
    header.iter().enumerate().map(|(i, b)| if (148..156).contains(&i) { 32 } else { *b as u64 }).sum()
}

fn octal(field: &[u8]) -> Option<u64> {
    let text = std::str::from_utf8(field).ok()?.trim_matches(|c| c == '\0' || c == ' ');
    u64::from_str_radix(text, 8).ok()
}

pub fn unpack(all: &[u8]) -> Result<Pack, Refused> {
    let mut files: BTreeMap<String, Vec<u8>> = BTreeMap::new();
    let mut at = 0;
    loop {
        let header = all.get(at..at + BLOCK).ok_or("damaged")?;
        if header.iter().all(|b| *b == 0) {
            break;
        }
        if &header[257..262] != b"ustar" || octal(&header[148..156]) != Some(sum(header)) {
            return Err("damaged");
        }
        let name = header[..100].split(|b| *b == 0).next().and_then(|n| std::str::from_utf8(n).ok()).ok_or("strange")?;
        if header[156] != b'0' || header[345..500].iter().any(|b| *b != 0) || !allowed(name) || files.contains_key(name) {
            return Err("strange");
        }
        let size = octal(&header[124..136]).filter(|s| *s <= MOST).ok_or("large")? as usize;
        let body = all.get(at + BLOCK..at + BLOCK + size).ok_or("damaged")?;
        files.insert(name.into(), body.into());
        at += BLOCK + size.div_ceil(BLOCK) * BLOCK;
    }
    let words = files.remove(WORDS).filter(|w| w.len() <= MOST_WORDS).ok_or("strange")?;
    let words: Value = serde_json::from_slice(&words).map_err(|_| "damaged")?;
    if words["kind"] != "muda-move" {
        return Err("strange");
    }
    match words["version"].as_u64() {
        Some(VERSION) => Ok(Pack { words, pictures: files }),
        Some(newer) if newer > VERSION => Err("newer"),
        _ => Err("strange"),
    }
}

fn header(name: &str, size: usize) -> [u8; BLOCK] {
    let mut out = [0; BLOCK];
    let mut put = |at: usize, text: &str| out[at..at + text.len()].copy_from_slice(text.as_bytes());
    put(0, name);
    put(100, "0000600\0");
    put(108, "0000000\0");
    put(116, "0000000\0");
    put(124, &format!("{size:011o}\0"));
    put(136, "00000000000\0");
    put(156, "0");
    put(257, "ustar\x0000");
    let check = format!("{:06o}\0 ", sum(&out));
    out[148..156].copy_from_slice(check.as_bytes());
    out
}

pub fn pack(pack: &Pack) -> Vec<u8> {
    let words = serde_json::to_vec(&pack.words).unwrap_or_default();
    let mut out = Vec::new();
    for (name, body) in std::iter::once((WORDS, &words)).chain(pack.pictures.iter().map(|(n, b)| (n.as_str(), b))) {
        out.extend(header(name, body.len()));
        out.extend(body);
        out.resize(out.len().div_ceil(BLOCK) * BLOCK, 0);
    }
    out.resize(out.len() + 2 * BLOCK, 0);
    out
}

struct Keyring(PathBuf);

impl Keyring {
    fn new() -> std::io::Result<Keyring> {
        let runtime = util::var("XDG_RUNTIME_DIR").ok_or(std::io::ErrorKind::NotFound)?;
        let folder = PathBuf::from(runtime).join(format!("muda-move-{}", std::process::id()));
        let _ = fs::remove_dir_all(&folder);
        fs::DirBuilder::new().mode(0o700).create(&folder)?;
        Ok(Keyring(folder))
    }

    fn gpg(&self, args: &[&str], input: impl FnOnce(&mut dyn Write) + Send) -> std::io::Result<(bool, String, Vec<u8>)> {
        let mut child = Command::new("gpg")
            .env("GNUPGHOME", &self.0)
            .env("LC_ALL", "C")
            .args(["--batch", "--quiet", "--no-options", "--no-symkey-cache", "--pinentry-mode", "loopback", "--status-fd", "2", "--passphrase-fd", "0"])
            .args(args)
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::piped())
            .spawn()?;
        let (mut to, mut from, mut errors) = (child.stdin.take().expect("piped"), child.stdout.take().expect("piped"), child.stderr.take().expect("piped"));
        std::thread::scope(|scope| {
            scope.spawn(move || input(&mut to));
            let said = scope.spawn(move || {
                let mut out = Vec::new();
                let _ = errors.read_to_end(&mut out);
                util::text(out)
            });
            let mut out = Vec::new();
            let read = (&mut from).take(MOST + 1).read_to_end(&mut out);
            if read.is_err() || out.len() as u64 > MOST {
                let _ = child.kill();
            }
            drop(from);
            let ok = child.wait()?.success();
            Ok((ok, said.join().unwrap_or_default(), out))
        })
    }
}

impl Drop for Keyring {
    fn drop(&mut self) {
        let _ = Command::new("gpgconf").arg("--homedir").arg(&self.0).args(["--kill", "all"]).stdout(Stdio::null()).stderr(Stdio::null()).status();
        let _ = fs::remove_dir_all(&self.0);
    }
}

pub fn encrypted(all: &[u8]) -> bool {
    all.get(257..262) != Some(b"ustar")
}

pub fn open(file: &Path, password: &str) -> Result<Pack, Refused> {
    let mut all = Vec::new();
    let opened = fs::File::open(file).and_then(|f| f.take(MOST + 1).read_to_end(&mut all));
    if opened.is_err() {
        return Err("unreadable");
    }
    if all.len() as u64 > MOST {
        return Err("large");
    }
    if !encrypted(&all) {
        return unpack(&all);
    }
    if !matches!(all.first(), Some(0x8c | 0xc3)) {
        return Err("strange");
    }
    if password.is_empty() {
        return Err("locked");
    }
    let keyring = Keyring::new().map_err(|_| "gpg")?;
    let (ok, said, plain) = keyring
        .gpg(&["--decrypt"], |to| {
            let _ = to.write_all(password.as_bytes()).and_then(|_| to.write_all(b"\n")).and_then(|_| to.write_all(&all));
        })
        .map_err(|_| "gpg")?;
    if plain.len() as u64 > MOST {
        return Err("large");
    }
    if !ok || !said.contains("DECRYPTION_OKAY") || !said.contains("GOODMDC") {
        return Err(if said.contains("BAD_PASSPHRASE") || said.contains("Bad session key") { "wrong" } else { "damaged" });
    }
    unpack(&plain)
}

fn beside(stem: &Path, ending: &str) -> PathBuf {
    let mut name = stem.as_os_str().to_os_string();
    name.push(ending);
    name.into()
}

pub fn save(pack_: &Pack, password: &str, to: &Path) -> Result<PathBuf, Refused> {
    let plain = pack(pack_);
    if plain.len() as u64 > MOST {
        return Err("large");
    }
    let all = if password.is_empty() {
        plain
    } else {
        let keyring = Keyring::new().map_err(|_| "gpg")?;
        let args = ["--symmetric", "--cipher-algo", "AES256", "--s2k-mode", "3", "--s2k-digest-algo", "SHA512", "--s2k-count", "65011712", "--compress-algo", "none"];
        let (ok, _, all) = keyring
            .gpg(&args, |to| {
                let _ = to.write_all(password.as_bytes()).and_then(|_| to.write_all(b"\n")).and_then(|_| to.write_all(&plain));
            })
            .map_err(|_| "gpg")?;
        if !ok || all.is_empty() {
            return Err("gpg");
        }
        all
    };
    let stem = if to.extension().is_some_and(|e| e == "muda") { to.with_extension("") } else { to.into() };
    for n in 1..1000 {
        let file = if n == 1 { beside(&stem, ".muda") } else { beside(&stem, &format!(" ({n}).muda")) };
        match fs::OpenOptions::new().write(true).create_new(true).mode(0o600).open(&file) {
            Ok(mut out) => {
                return match out.write_all(&all).and_then(|_| out.sync_all()) {
                    Ok(()) => Ok(file),
                    Err(e) => {
                        let _ = fs::remove_file(&file);
                        Err(if e.kind() == std::io::ErrorKind::StorageFull { "full" } else { "write" })
                    }
                };
            }
            Err(e) if e.kind() == std::io::ErrorKind::AlreadyExists => {}
            Err(_) => return Err("write"),
        }
    }
    Err("write")
}
