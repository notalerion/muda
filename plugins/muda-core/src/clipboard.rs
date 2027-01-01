// SPDX-License-Identifier: GPL-3.0-or-later
//! Clipboard history for the panel (Super+V). cliphist (GPL-3.0) keeps the copies.
//!
//!   muda-core clipboard list             JSON: { ok, items: [{ key, kind, text, picture, size, bytes, format, pinned }] }, newest first
//!   muda-core clipboard copy KEY         put it in the clipboard
//!   muda-core clipboard paste KEY        the same, then press Ctrl+V in the active window
//!   muda-core clipboard words [KEY]    paste only the words, of the newest copy without KEY; then the copy is what it was
//!   muda-core clipboard pin|unpin|delete KEY
//!   muda-core clipboard clear            all but the pinned ones
//!
//! The history is in the runtime folder, gone after logout. What is pinned is in the state folder,
//! readable only by the user. KEY is "history id:pin id:what it is"; one of the first two may be empty.

use crate::selection::{passing_words, Clipboard};
use crate::util;
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use sha2::{Digest, Sha256};
use std::error::Error;
use std::fs;
use std::io::Write;
use std::os::unix::fs::DirBuilderExt;
use std::path::{Path, PathBuf};
use std::process::{Command, ExitCode, Stdio};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

type Answer<T> = Result<T, Box<dyn Error + Send + Sync>>;

// These take Ctrl+V as a control character
const TERMINALS: [&str; 12] =
    ["kitty", "foot", "alacritty", "konsole", "xterm", "wezterm", "ghostty", "terminal", "terminator", "tilix", "ptyxis", ".console"];

#[derive(Serialize, Deserialize, Clone)]
struct About {
    sha: String,
    mime: String,
    text: String,
    #[serde(default)]
    size: String,
    #[serde(default)]
    bytes: usize,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    time: Option<f64>,
}

struct Places {
    runtime: PathBuf,
    cache: PathBuf,
    pins: PathBuf,
}

fn picture_type(data: &[u8]) -> &'static str {
    match data {
        _ if data.starts_with(b"\x89PNG") => "image/png",
        _ if data.starts_with(b"\xff\xd8\xff") => "image/jpeg",
        _ if data.starts_with(b"GIF8") => "image/gif",
        _ if data.starts_with(b"BM") && data[..data.len().min(32)].contains(&0) => "image/bmp",
        _ if data.starts_with(b"RIFF") && data.get(8..12) == Some(b"WEBP") => "image/webp",
        _ => "",
    }
}

/// "1920×1080" of a PNG, which is what nearly every program copies
fn size(data: &[u8]) -> String {
    let side = |at: usize| Some(u32::from_be_bytes(data.get(at..at + 4)?.try_into().ok()?));
    match (picture_type(data), side(16), side(20)) {
        ("image/png", Some(wide), Some(high)) => format!("{wide}×{high}"),
        _ => String::new(),
    }
}

fn describe(data: &[u8]) -> About {
    let mime = picture_type(data);
    let text = if mime.is_empty() {
        let start = String::from_utf8_lossy(&data[..data.len().min(4000)]);
        start.trim_matches(|c: char| c.is_whitespace() || ('\x1c'..='\x1f').contains(&c)).chars().take(600).collect()
    } else {
        String::new()
    };
    let sha = Sha256::digest(data).iter().take(16).map(|b| format!("{b:02x}")).collect();
    About { sha, mime: mime.into(), text, size: size(data), bytes: data.len(), time: None }
}

fn write(path: &Path, data: &[u8]) -> std::io::Result<()> {
    util::replace(path, data, 0o600)
}

fn folder(path: &Path) -> std::io::Result<()> {
    fs::DirBuilder::new().recursive(true).mode(0o700).create(path)
}

impl Places {
    fn cliphist(&self, args: &[&str], input: Option<&[u8]>) -> Answer<Vec<u8>> {
        let mut command = Command::new("cliphist");
        command.arg("-db-path").arg(self.runtime.join("history.db")).args(["-max-items", "50"]).args(args);
        let done = util::run(&mut command, input, Duration::from_secs(10))?;
        if !done.status.success() {
            let said = String::from_utf8_lossy(&done.stderr).trim().to_owned();
            return Err(if said.is_empty() { "cliphist failed".into() } else { said.into() });
        }
        Ok(done.stdout)
    }

    fn picture(&self, number: &str) -> PathBuf {
        self.cache.join(format!("{number}.picture"))
    }

    fn bring_pictures(&self, history: &[(String, About)]) -> Answer<()> {
        let missing: Vec<&str> =
            history.iter().filter(|(number, about)| !about.mime.is_empty() && !self.picture(number).exists()).map(|(number, _)| number.as_str()).collect();
        for some in missing.chunks(8) {
            std::thread::scope(|scope| {
                let asked: Vec<_> = some
                    .iter()
                    .map(|number| {
                        scope.spawn(move || match self.cliphist(&["decode", number], None) {
                            Ok(data) => write(&self.picture(number), &data),
                            Err(_dropped_since_the_list) => Ok(()),
                        })
                    })
                    .collect();
                asked.into_iter().try_for_each(|a| a.join().unwrap_or_else(|_| Err(std::io::Error::other("a picture could not be read"))))
            })?;
        }
        Ok(())
    }

    fn let_pictures_go(&self) -> std::io::Result<()> {
        if !self.cache.exists() {
            return Ok(());
        }
        for file in fs::read_dir(&self.cache)?.flatten() {
            if file.path().extension().is_some_and(|end| end == "picture") {
                fs::remove_file(file.path())?;
            }
        }
        Ok(())
    }

    /// One entry; it is read once and remembered in the cache
    fn look(&self, number: &str) -> Answer<About> {
        let note = self.cache.join(format!("{number}.json"));
        if let Some(about) = fs::read(&note).ok().and_then(|b| serde_json::from_slice(&b).ok()) {
            return Ok(about);
        }
        let data = self.cliphist(&["decode", number], None)?;
        let about = describe(&data);
        if !about.mime.is_empty() {
            write(&self.picture(number), &data)?;
        }
        write(&note, &serde_json::to_vec(&about)?)?;
        Ok(about)
    }

    /// [(id, what it is)], newest first
    fn history(&self) -> Answer<Vec<(String, About)>> {
        if !self.runtime.join("history.db").exists() {
            return Ok(vec![]);
        }
        let ids: Vec<String> = self
            .cliphist(&["list"], None)?
            .split(|&b| b == b'\n')
            .filter_map(|line| line.iter().position(|&b| b == b'\t').map(|at| &line[..at]))
            .filter(|id| !id.is_empty() && id.iter().all(u8::is_ascii_digit))
            .map(|id| String::from_utf8_lossy(id).into_owned())
            .collect();
        fs::create_dir_all(&self.cache)?;
        for old in fs::read_dir(&self.cache)?.flatten() {
            if !ids.iter().any(|id| old.file_name().to_string_lossy().split('.').next() == Some(id)) {
                let _ = fs::remove_file(old.path());
            }
        }
        let mut out = Vec::with_capacity(ids.len());
        for some in ids.chunks(8) {
            let known = std::thread::scope(|scope| {
                let asked: Vec<_> = some.iter().map(|id| scope.spawn(move || self.look(id))).collect();
                asked.into_iter().map(|a| a.join().unwrap_or_else(|_| Err("cliphist failed".into()))).collect::<Answer<Vec<_>>>()
            })?;
            out.extend(some.iter().cloned().zip(known));
        }
        Ok(out)
    }

    fn delete_file_and_cache(&self) -> std::io::Result<()> {
        let gone = |done: std::io::Result<()>| done.or_else(|e| if e.kind() == std::io::ErrorKind::NotFound { Ok(()) } else { Err(e) });
        gone(fs::remove_file(self.runtime.join("history.db")))?;
        gone(fs::remove_dir_all(&self.cache))
    }

    fn pin_file(&self, pin: &str, end: &str) -> PathBuf {
        self.pins.join(format!("{pin}.{end}"))
    }

    fn pinned(&self) -> Vec<About> {
        let mut found: Vec<About> = util::sorted(&self.pins)
            .into_iter()
            .filter(|p| p.extension().is_some_and(|e| e == "json"))
            .filter_map(|p| {
                let about: About = serde_json::from_slice(&fs::read(&p).ok()?).ok()?;
                (p.file_stem()?.to_str()? == about.sha && self.pin_file(&about.sha, "data").exists()).then_some(about)
            })
            .collect();
        found.sort_by(|a, b| b.time.unwrap_or(0.0).total_cmp(&a.time.unwrap_or(0.0)));
        found
    }

    fn items(&self) -> Answer<Value> {
        let mut kept = self.pinned();
        let item = |number: &str, pin: &str, about: &About, picture: PathBuf| {
            json!({
                "key": format!("{number}:{pin}:{}", about.sha),
                "kind": if about.mime.is_empty() { "text" } else { "image" },
                "text": about.text,
                "picture": if about.mime.is_empty() { String::new() } else { picture.to_string_lossy().into_owned() },
                "size": about.size,
                "bytes": about.bytes,
                "format": about.mime.trim_start_matches("image/"),
                "pinned": !pin.is_empty(),
            })
        };
        let mut out = vec![];
        let history = self.history()?;
        self.bring_pictures(&history)?;
        for (number, about) in history.into_iter().filter(|(number, about)| about.mime.is_empty() || self.picture(number).exists()) {
            let pin = kept.iter().position(|k| k.sha == about.sha).map(|at| kept.remove(at).sha).unwrap_or_default();
            out.push(item(&number, &pin, &about, self.picture(&number)));
        }
        out.extend(kept.iter().map(|about| item("", &about.sha, about, self.pin_file(&about.sha, "data"))));
        Ok(json!({ "ok": true, "items": out }))
    }

    fn content(&self, number: &str, pin: &str) -> Answer<Vec<u8>> {
        if pin.is_empty() {
            self.cliphist(&["decode", number], None)
        } else {
            Ok(fs::read(self.pin_file(pin, "data"))?)
        }
    }

    fn unpin(&self, pin: &str) {
        for end in ["json", "data"] {
            let _ = fs::remove_file(self.pin_file(pin, end));
        }
    }
}

fn copy(data: &[u8]) -> Answer<()> {
    let kind = picture_type(data);
    // Its copy for later pastes stays behind and must not hold our output open
    let mut child = Command::new("wl-copy")
        .args(["--type", if kind.is_empty() { "text/plain;charset=utf-8" } else { kind }])
        .stdin(Stdio::piped())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()?;
    child.stdin.take().expect("piped").write_all(data)?;
    if child.wait()?.success() {
        Ok(())
    } else {
        Err("wl-copy failed".into())
    }
}

const PANEL_GIVES_KEYBOARD_BACK: Duration = Duration::from_millis(150);

fn press_paste() -> Answer<()> {
    let limit = Duration::from_secs(5);
    let window = util::run(Command::new("hyprctl").args(["-j", "activewindow"]), None, limit)?.stdout;
    let window: Value = if window.is_empty() { json!({}) } else { serde_json::from_slice(&window)? };
    if window["address"].as_str().unwrap_or("").is_empty() {
        return Ok(());
    }
    let class = window["class"].as_str().unwrap_or("").to_lowercase();
    let mods = if TERMINALS.iter().any(|t| class.contains(t)) { "CTRL SHIFT" } else { "CTRL" };
    let press = format!("hl.dsp.send_shortcut({{ mods = \"{mods}\", key = \"V\", window = \"activewindow\" }})");
    util::run(Command::new("hyprctl").args(["dispatch", &press]), None, limit)?;
    Ok(())
}

fn is_in_the_clipboard(data: &[u8]) -> bool {
    Clipboard::open().and_then(|now| now.words()).is_ok_and(|words| words.as_deref() == Some(data))
}

fn one_after_the_other(runtime: &Path) -> std::io::Result<fs::File> {
    let turn = fs::File::create(runtime.join("words.lock"))?;
    rustix::fs::flock(&turn, rustix::fs::FlockOperation::LockExclusive)?;
    Ok(turn)
}

fn paste_words(runtime: &Path, chosen: Option<Vec<u8>>) -> Answer<()> {
    let turn = one_after_the_other(runtime)?;
    let mut clipboard = Clipboard::open()?;
    let newest = chosen.is_none();
    let Some(words) = chosen.map_or_else(|| clipboard.words(), |words| Ok(Some(words)))? else { return Ok(()) };
    if newest && clipboard.holds_only_words() {
        return press_paste();
    }
    let Some(before) = clipboard.everything() else {
        copy(&words)?;
        std::thread::sleep(PANEL_GIVES_KEYBOARD_BACK);
        return press_paste();
    };
    clipboard.offer(passing_words(&words))?;
    clipboard.serve_for(PANEL_GIVES_KEYBOARD_BACK)?;
    let pressed = Instant::now();
    let done = press_paste().and_then(|()| clipboard.serve_until_read(pressed));
    if clipboard.is_ours() {
        clipboard.offer(before)?;
    }
    drop(turn);
    clipboard.serve()?;
    done
}

fn act(action: &str, key: &str) -> Answer<Value> {
    let parts: Vec<&str> = key.split(':').collect();
    let hash = |s: &str| s.is_empty() || s.len() == 32 && s.bytes().all(|b| matches!(b, b'0'..=b'9' | b'a'..=b'f'));
    let [number, pin, sha] = parts[..] else { return Err("bad key".into()) };
    if !number.bytes().all(|b| b.is_ascii_digit()) || !hash(pin) || !hash(sha) {
        return Err("bad key".into());
    }
    let runtime = PathBuf::from(util::var("XDG_RUNTIME_DIR").ok_or("XDG_RUNTIME_DIR is not set")?).join("muda-clipboard");
    let at = Places { cache: runtime.join("cache"), runtime, pins: util::state_home().join("muda/clipboard") };
    folder(&at.runtime)?;
    match action {
        "list" => return at.items(),
        "rest" => {
            at.let_pictures_go()?;
            return Ok(json!({ "ok": true }));
        }
        "clear" => {
            at.delete_file_and_cache()?;
            return at.items();
        }
        "words" if number.is_empty() && pin.is_empty() => {
            paste_words(&at.runtime, None)?;
            return Ok(json!({ "ok": true }));
        }
        _ if number.is_empty() && pin.is_empty() => return Err("bad key".into()),
        _ => {}
    }
    let mut number = number.to_owned();
    if !number.is_empty() {
        // Copied again since the list was made, it has a new number
        number = at.history()?.into_iter().find(|(_, about)| about.sha == sha).map(|(n, _)| n).unwrap_or_default();
        if number.is_empty() && pin.is_empty() {
            return Err("no longer in the history".into());
        }
    }
    match action {
        "copy" | "paste" => {
            let data = at.content(&number, pin)?;
            if action == "copy" || !is_in_the_clipboard(&data) {
                copy(&data)?;
            }
            if action == "paste" {
                std::thread::sleep(PANEL_GIVES_KEYBOARD_BACK);
                press_paste()?;
            }
            return Ok(json!({ "ok": true }));
        }
        "words" => {
            let data = at.content(&number, pin)?;
            if !picture_type(&data).is_empty() {
                return Err("a picture has no words".into());
            }
            paste_words(&at.runtime, Some(data))?;
            return Ok(json!({ "ok": true }));
        }
        "pin" if pin.is_empty() => {
            let data = at.content(&number, pin)?;
            let mut about = describe(&data);
            about.time = Some(SystemTime::now().duration_since(UNIX_EPOCH)?.as_secs_f64());
            folder(&at.pins)?;
            write(&at.pin_file(&about.sha, "data"), &data)?;
            write(&at.pin_file(&about.sha, "json"), &serde_json::to_vec(&about)?)?;
        }
        "unpin" if !pin.is_empty() => {
            if number.is_empty() {
                at.cliphist(&["store"], Some(&at.content(&number, pin)?))?; // stays until logout, like any other
            }
            at.unpin(pin);
        }
        "delete" => {
            if !number.is_empty() {
                at.cliphist(&["delete"], Some(format!("{number}\t\n").as_bytes()))?;
            }
            if !pin.is_empty() {
                at.unpin(pin);
            }
        }
        _ => {}
    }
    at.items()
}

pub fn main(args: &[String]) -> ExitCode {
    unsafe { libc::umask(0o077) };
    util::answer(act(args.first().map_or("", String::as_str), args.get(1).map_or("::", String::as_str)))
}
