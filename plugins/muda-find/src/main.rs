// SPDX-License-Identifier: GPL-3.0-or-later
//! Finds files by name and by what is written in them.
//!
//!   muda-find serve [FOLDER]           answers questions on stdin until it closes, one JSON per line:
//!       {"id":1,"q":"words","kind":"","since":0,"inside":false,"limit":60}
//!       -> {"id":1,"hits":[{"path","name","folder","kind","dir","size","time","line"}],"done":true}
//!       With "inside" several lines come, each with the new hits only; the last one says done.
//!   muda-find grep [--null] WORDS FOLDER   paths of the files with all WORDS in them (Dolphin asks this way)
//!
//! kind: folder document picture film sound archive code. since: days, 0 is any time. time: ms.
//! Nothing is written anywhere. The names live in memory as long as the program runs.

mod inside;
mod names;

use serde::{Deserialize, Serialize};
use std::io::{BufRead, Write};
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{SystemTime, UNIX_EPOCH};

#[derive(Deserialize, Clone, Default)]
#[serde(default)]
pub struct Question {
    pub id: u64,
    pub q: String,
    pub kind: String,
    pub since: u64,
    pub inside: bool,
    pub limit: usize,
}

#[derive(Serialize)]
pub struct Hit {
    pub path: String,
    pub name: String,
    pub folder: String,
    pub kind: &'static str,
    pub dir: bool,
    pub size: u64,
    pub time: u64,
    pub line: String,
}

impl Hit {
    /// None when it is gone or too old
    pub fn of(path: &str, since: u64, line: String) -> Option<Hit> {
        let meta = std::fs::symlink_metadata(path).ok()?;
        let time = meta.modified().ok().and_then(|t| t.duration_since(UNIX_EPOCH).ok()).map_or(0, |d| d.as_millis() as u64);
        if since > 0 && time + since * 86_400_000 < now() {
            return None;
        }
        let (folder, name) = path.rsplit_once('/').unwrap_or(("", path));
        Some(Hit {
            path: path.into(),
            name: name.into(),
            folder: if folder.is_empty() { "/".into() } else { folder.into() },
            kind: if meta.is_dir() { "folder" } else { names::kind(name) },
            dir: meta.is_dir(),
            size: meta.len(),
            time,
            line,
        })
    }
}

pub fn now() -> u64 {
    SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_millis() as u64)
}

/// Threads for our own work; the rest of the machine stays free
pub fn hands(most: usize) -> usize {
    std::thread::available_parallelism().map_or(2, |n| n.get()).div_ceil(2).clamp(1, most)
}

fn say(id: u64, hits: &[Hit], done: bool) {
    #[derive(Serialize)]
    struct Answer<'a> {
        id: u64,
        hits: &'a [Hit],
        done: bool,
    }
    if let Ok(text) = serde_json::to_string(&Answer { id, hits, done }) {
        let mut out = std::io::stdout().lock();
        if writeln!(out, "{text}").and_then(|_| out.flush()).is_err() {
            std::process::exit(0); // nobody listens any more
        }
    }
}

fn serve(root: String) {
    let newest = Arc::new(AtomicU64::new(0));
    let texts = Arc::new(inside::Texts::default());
    let list = Arc::new(names::List::read(&root));
    let turn = Arc::new(Mutex::new(())); // one search in files at a time
    for line in std::io::stdin().lock().lines() {
        let Ok(line) = line else { break };
        let Ok(mut ask) = serde_json::from_str::<Question>(&line) else { continue };
        newest.store(ask.id, Ordering::SeqCst);
        ask.limit = ask.limit.clamp(1, 200);
        if ask.q.trim().is_empty() {
            say(ask.id, &[], true);
        } else if !ask.inside {
            say(ask.id, &list.find(&ask), true);
        } else {
            let (newest, texts, list, turn) = (newest.clone(), texts.clone(), list.clone(), turn.clone());
            std::thread::spawn(move || {
                let _turn = turn.lock().unwrap_or_else(|e| e.into_inner());
                let current = || newest.load(Ordering::SeqCst) == ask.id;
                let files = list.files(&ask.kind);
                inside::search(&files, &ask, &texts, &current, &mut |hits| say(ask.id, &hits, false));
                if current() {
                    say(ask.id, &[], true);
                }
            });
        }
    }
}

fn grep(null: bool, words: String, root: &str) {
    let files = names::plain_files(root);
    let files: Vec<&str> = files.iter().map(String::as_str).collect();
    let ask = Question { q: words, limit: usize::MAX, ..Default::default() };
    inside::search(&files, &ask, &inside::Texts::default(), &|| true, &mut |hits| {
        let mut out = std::io::stdout().lock();
        for hit in hits {
            let _ = write!(out, "{}{}", hit.path, if null { '\0' } else { '\n' });
        }
        if out.flush().is_err() {
            std::process::exit(0);
        }
    });
}

fn main() {
    // Whatever a broken file does to us, the desktop keeps its memory
    let most = libc::rlimit { rlim_cur: 2 << 30, rlim_max: 2 << 30 };
    unsafe {
        libc::setrlimit(libc::RLIMIT_AS, &most);
        libc::setpriority(libc::PRIO_PROCESS, 0, 5);
    }
    let mut args: Vec<String> = std::env::args().skip(1).collect();
    let null = args.iter().position(|a| a == "--null").map(|i| args.remove(i)).is_some();
    let args: Vec<&str> = args.iter().map(String::as_str).collect();
    match args[..] {
        ["serve"] => serve(std::env::var("HOME").unwrap_or_else(|_| "/".into())),
        ["serve", root] => serve(root.into()),
        ["grep", words, root] => grep(null, words.into(), root),
        _ => {
            eprintln!("usage: muda-find serve [FOLDER] | grep [--null] WORDS FOLDER");
            std::process::exit(2);
        }
    }
}
