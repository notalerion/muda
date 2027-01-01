// SPDX-License-Identifier: GPL-3.0-or-later
//! Searching in what files say. Text through ripgrep's own search, Office and EPUB read here,
//! PDF by pdftotext in a cage. Every reader has a limit: a file from outside may be a trap.

use crate::{hands, names, Hit, Question};
use grep_matcher::Matcher;
use grep_regex::{RegexMatcher, RegexMatcherBuilder};
use grep_searcher::{sinks::UTF8, BinaryDetection, Searcher, SearcherBuilder};
use std::collections::HashMap;
use std::fs::File;
use std::io::Read;
use std::os::unix::fs::OpenOptionsExt;
use std::os::unix::process::CommandExt;
use std::process::{Command, Stdio};
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::{mpsc, Arc, Mutex};
use std::time::{Duration, Instant};

const TEXT_FILE: u64 = 20 << 20;
const DOCUMENT_FILE: u64 = 50 << 20;
const DOCUMENT_TEXT: u64 = 16 << 20;
const PDF_MEMORY: u64 = 256 << 20;
const PDF_SECONDS: u64 = 10;
/// It sees the programs of the system and the one file it gets as its input: no folder of the user, no network
const PDF_CAGE: &[&str] = &[
    "--unshare-user", "--unshare-all", "--disable-userns", "--die-with-parent", "--new-session", "--clearenv",
    "--ro-bind", "/usr", "/usr", "--symlink", "usr/lib", "/lib", "--symlink", "usr/lib", "/lib64",
    "--proc", "/proc", "--dev", "/dev", "--",
];
const READERS: usize = 3;
const KEPT: usize = 64 << 20;

/// Text of documents that were read already, so the next key does not read them again
#[derive(Default)]
pub struct Texts(Mutex<(usize, HashMap<String, Arc<str>>)>);

impl Texts {
    fn get(&self, path: &str, read: impl FnOnce() -> Option<String>) -> Option<Arc<str>> {
        if let Some(text) = self.0.lock().ok()?.1.get(path) {
            return Some(text.clone());
        }
        let text: Arc<str> = read().unwrap_or_default().into();
        let mut kept = self.0.lock().ok()?;
        if kept.0 + text.len() <= KEPT {
            kept.0 += text.len();
            kept.1.insert(path.into(), text.clone());
        }
        Some(text)
    }
}

fn ending(path: &str) -> String {
    path.rsplit('/').next().and_then(|n| n.rsplit_once('.')).map_or(String::new(), |(_, e)| e.to_ascii_lowercase())
}

fn is_document(path: &str) -> bool {
    matches!(ending(path).as_str(), "pdf" | "docx" | "xlsx" | "pptx" | "odt" | "ods" | "odp" | "epub")
}

/// The words of an XML text; the end of a paragraph becomes the end of a line
fn plain(xml: &str, out: &mut String) {
    let mut rest = xml;
    while let Some(at) = rest.find('<') {
        words(&rest[..at], out);
        let Some(end) = rest[at..].find('>') else { return };
        let tag = rest[at + 1..at + end].trim_end_matches('/');
        let tag = tag.split_whitespace().next().unwrap_or("");
        match tag {
            "/w:p" | "/a:p" | "/text:p" | "/text:h" | "/p" | "/si" | "/div" | "/li" | "/h1" | "/h2" | "/h3" | "br" | "w:br" => out.push('\n'),
            "w:tab" | "text:tab" | "text:s" | "/td" | "/table:table-cell" => out.push(' '),
            _ => {}
        }
        rest = &rest[at + end + 1..];
    }
    words(rest, out);
}

fn words(text: &str, out: &mut String) {
    if !text.contains('&') {
        out.push_str(text);
        return;
    }
    let text = text.replace("&lt;", "<").replace("&gt;", ">").replace("&quot;", "\"").replace("&apos;", "'").replace("&#160;", " ").replace("&nbsp;", " ");
    out.push_str(&text.replace("&amp;", "&"));
}

fn office(path: &str) -> Option<String> {
    let mut zip = zip::ZipArchive::new(File::open(path).ok()?).ok()?;
    let mut parts: Vec<String> = zip.file_names().filter(|n| {
        matches!(*n, "word/document.xml" | "word/footnotes.xml" | "word/comments.xml" | "xl/sharedStrings.xml" | "content.xml")
            || n.starts_with("ppt/slides/slide") && n.ends_with(".xml")
            || n.starts_with("word/header") && n.ends_with(".xml")
            || path.ends_with(".epub") && (n.ends_with("html") || n.ends_with(".htm"))
    }).map(String::from).collect();
    parts.sort_unstable();
    let mut out = String::new();
    let mut left = DOCUMENT_TEXT;
    for part in parts {
        let Ok(file) = zip.by_name(&part) else { continue };
        let mut xml = Vec::new();
        // take: what a file says about its own size is not believed
        let read = file.take(left).read_to_end(&mut xml);
        left -= (xml.len() as u64).min(left);
        plain(&String::from_utf8_lossy(&xml), &mut out);
        out.push('\n');
        if read.is_err() || left == 0 {
            break;
        }
    }
    Some(out)
}

fn pdf(path: &str) -> Option<String> {
    let file = File::options().read(true).custom_flags(libc::O_NONBLOCK).open(path).ok().filter(|f| f.metadata().is_ok_and(|m| m.is_file()))?;
    let mut command = Command::new("bwrap");
    command.args(PDF_CAGE).args(["/usr/bin/pdftotext", "-q", "-enc", "UTF-8", "-l", "600", "-", "-"]);
    command.stdin(file).stdout(Stdio::piped()).stderr(Stdio::null());
    unsafe {
        command.pre_exec(|| {
            for (what, most) in [(libc::RLIMIT_AS, PDF_MEMORY), (libc::RLIMIT_CPU, PDF_SECONDS), (libc::RLIMIT_CORE, 0)] {
                libc::setrlimit(what, &libc::rlimit { rlim_cur: most, rlim_max: most });
            }
            libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGKILL);
            Ok(())
        });
    }
    let mut child = command.spawn().ok()?;
    let mut text = Vec::new();
    let _ = child.stdout.take()?.take(DOCUMENT_TEXT).read_to_end(&mut text);
    let _ = child.kill();
    let _ = child.wait();
    Some(String::from_utf8_lossy(&text).into_owned())
}

/// All words asked for; each one may stand anywhere in the file
struct Wanted {
    any: RegexMatcher,
    each: Vec<RegexMatcher>,
}

impl Wanted {
    fn new(q: &str) -> Option<Wanted> {
        let words: Vec<String> = q.split_whitespace().filter(|w| w.chars().any(char::is_alphanumeric)).take(8).map(escape).collect();
        if words.is_empty() {
            return None;
        }
        let build = |p: &str| RegexMatcherBuilder::new().case_insensitive(true).line_terminator(Some(b'\n')).build(p).ok();
        Some(Wanted { any: build(&words.join("|"))?, each: words.iter().map(|w| build(w)).collect::<Option<_>>()? })
    }

    /// The line of the first hit, when every word is there
    fn line(&self, searcher: &mut Searcher, from: From) -> Option<String> {
        let mut missing: Vec<&RegexMatcher> = self.each.iter().collect();
        let mut first = None;
        let sink = UTF8(|_, line| {
            missing.retain(|w| !w.is_match(line.as_bytes()).unwrap_or(false));
            first.get_or_insert_with(|| self.short(line));
            Ok(!missing.is_empty())
        });
        match from {
            From::Path(path) => searcher.search_path(&self.any, path, sink).ok()?,
            From::Text(text) => searcher.search_slice(&self.any, text.as_bytes(), sink).ok()?,
        }
        if missing.is_empty() { first } else { None }
    }

    /// A line can be a whole file: some words around the hit are enough
    fn short(&self, line: &str) -> String {
        let at = self.any.find(line.as_bytes()).ok().flatten().map_or(0, |m| m.start());
        let mut from = at.saturating_sub(40);
        while !line.is_char_boundary(from) {
            from += 1;
        }
        let text: String = line[from..].chars().take(160).map(|c| if c.is_control() { ' ' } else { c }).collect();
        format!("{}{}", if from > 0 { "…" } else { "" }, text.trim())
    }
}

enum From<'a> {
    Path(&'a str),
    Text(&'a str),
}

fn escape(word: &str) -> String {
    word.chars().flat_map(|c| (!c.is_alphanumeric() && c.is_ascii()).then_some('\\').into_iter().chain([c])).collect()
}

pub fn search(files: &[&str], ask: &Question, texts: &Texts, current: &(dyn Fn() -> bool + Sync), tell: &mut dyn FnMut(Vec<Hit>)) {
    let Some(wanted) = Wanted::new(&ask.q) else { return };
    let (documents, plain): (Vec<&str>, Vec<&str>) = files.iter().filter(|p| !matches!(names::kind(p), "picture" | "film" | "sound" | "archive")).partition(|p| is_document(p));
    let (next_document, next_plain, count) = (AtomicUsize::new(0), AtomicUsize::new(0), AtomicUsize::new(0));
    let (send, receive) = mpsc::channel::<Hit>();
    std::thread::scope(|s| {
        for n in 0..READERS + hands(8) {
            let (send, wanted, documents, plain) = (send.clone(), &wanted, &documents, &plain);
            let (next_document, next_plain, count) = (&next_document, &next_plain, &count);
            s.spawn(move || {
                let reads = n < READERS;
                let (list, next) = if reads { (documents, next_document) } else { (plain, next_plain) };
                let mut searcher = SearcherBuilder::new().binary_detection(BinaryDetection::quit(0)).line_number(true).build();
                while let Some(path) = list.get(next.fetch_add(1, Ordering::Relaxed)) {
                    if !current() || count.load(Ordering::Relaxed) >= ask.limit {
                        return;
                    }
                    // The date first: it is cheaper than reading
                    let Some(mut hit) = Hit::of(path, ask.since, String::new()) else { continue };
                    if hit.size == 0 || hit.size > if reads { DOCUMENT_FILE } else { TEXT_FILE } {
                        continue;
                    }
                    let line = if reads {
                        let text = texts.get(path, || if ending(path) == "pdf" { pdf(path) } else { office(path) });
                        text.and_then(|t| wanted.line(&mut searcher, From::Text(&t)))
                    } else {
                        wanted.line(&mut searcher, From::Path(path))
                    };
                    if let Some(line) = line {
                        hit.line = line;
                        count.fetch_add(1, Ordering::Relaxed);
                        let _ = send.send(hit);
                    }
                }
            });
        }
        drop(send);
        // A few at a time, so the list on the screen does not flicker
        let (mut ready, mut last, mut left) = (Vec::new(), Instant::now(), ask.limit);
        loop {
            let got = receive.recv_timeout(Duration::from_millis(100));
            let ended = matches!(got, Err(mpsc::RecvTimeoutError::Disconnected));
            if let Ok(hit) = got {
                if left > 0 {
                    left -= 1;
                    ready.push(hit);
                }
            }
            if !ready.is_empty() && (ended || last.elapsed() > Duration::from_millis(100)) && current() {
                tell(std::mem::take(&mut ready));
                last = Instant::now();
            }
            if ended {
                return;
            }
        }
    });
}
