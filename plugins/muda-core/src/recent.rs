// SPDX-License-Identifier: GPL-3.0-or-later
//! Files opened last, for the Start menu: reads the desktop's own list, writes nothing.
//!
//!   muda-core recent [COUNT]     prints JSON, newest first: [{"path", "name", "mime", "time", "apps"}] (time: ms;
//!                                apps: names and programs that opened it)
//!
//! Left out: files that are gone, hidden ones, and what lies in /tmp.

use crate::util;
use serde_json::{json, Value};
use std::collections::BTreeSet;
use std::path::Path;
use std::process::ExitCode;

const APP: (&str, &str) = ("http://www.freedesktop.org/standards/desktop-bookmarks", "application");
const MIME: (&str, &str) = ("http://www.freedesktop.org/standards/shared-mime-info", "mime-type");

/// The path of a file:// address
fn path_of(href: &str) -> Option<String> {
    let rest = href.get(..7).filter(|s| s.eq_ignore_ascii_case("file://")).map(|_| &href[7..])?;
    let rest = &rest[rest.find('/')?..]; // a host may stand before it
    let bytes = rest.split(['?', '#']).next()?.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        let code = (bytes[i] == b'%').then(|| bytes.get(i + 1..i + 3)).flatten();
        match code.and_then(|h| u8::from_str_radix(std::str::from_utf8(h).ok()?, 16).ok()) {
            Some(byte) => {
                out.push(byte);
                i += 3;
            }
            None => {
                out.push(bytes[i]);
                i += 1;
            }
        }
    }
    Some(util::text(out))
}

/// 2026-01-31T12:00:00.123456Z, or with +01:00 at the end, in ms
fn when(text: &str) -> Option<i64> {
    let part = |from: usize, to: usize| text.get(from..to)?.parse::<i64>().ok();
    let (y, m, d) = (part(0, 4)?, part(5, 7)?, part(8, 10)?);
    let (hour, minute, second) = (part(11, 13)?, part(14, 16)?, part(17, 19).unwrap_or(0));
    if !(1..=12).contains(&m) || !(1..=31).contains(&d) || hour > 23 || minute > 59 || second > 59 {
        return None;
    }
    let rest = text.get(19..).unwrap_or("");
    let digits = rest.strip_prefix('.').map_or("", |r| &r[..r.find(|c: char| !c.is_ascii_digit()).unwrap_or(r.len())]);
    let ms: i64 = format!("{digits:0<3}")[..3].parse().ok()?;
    let zone = rest.find(['+', '-']).map_or(Some(0), |at| {
        let z = &rest[at..];
        let sum = z.get(1..3)?.parse::<i64>().ok()? * 60 + z.get(z.len().checked_sub(2)?..)?.parse::<i64>().ok()?;
        Some(if z.starts_with('-') { -sum } else { sum })
    })?;
    // Days since 1970 of a date in our calendar (Howard Hinnant)
    let year = if m <= 2 { y - 1 } else { y };
    let era = year.div_euclid(400);
    let of_era = year - era * 400;
    let of_year = (153 * (m + if m > 2 { -3 } else { 9 }) + 2) / 5 + d - 1;
    let days = era * 146_097 + of_era * 365 + of_era / 4 - of_era / 100 + of_year - 719_468;
    Some(((days * 1440 + hour * 60 + minute - zone) * 60 + second) * 1000 + ms)
}

fn recent(count: usize) -> Vec<Value> {
    let text = util::read(util::data_home().join("recently-used.xbel"));
    let Ok(tree) = roxmltree::Document::parse(&text) else { return vec![] };
    let last = |m: &roxmltree::Node| m.attribute("visited").unwrap_or("").max(m.attribute("modified").unwrap_or("")).to_owned();
    // The times are ISO 8601 in UTC, so the text sorts as the time does
    let mut marks: Vec<_> = tree.root_element().children().filter(|n| n.has_tag_name("bookmark")).map(|m| (last(&m), m)).collect();
    marks.sort_by(|a, b| b.0.cmp(&a.0));
    let mut out = vec![];
    for (time, mark) in marks {
        let Some(path) = path_of(mark.attribute("href").unwrap_or("")) else { continue };
        if path.starts_with("/tmp/") || path.contains("/.") || !Path::new(&path).is_file() {
            continue;
        }
        let Some(time) = when(&time) else { continue };
        let mut apps = BTreeSet::new();
        for app in mark.descendants().filter(|n| n.has_tag_name(APP)) {
            let program = app.attribute("exec").unwrap_or("").trim_matches('\'').split(' ').next().unwrap_or("");
            apps.insert(app.attribute("name").unwrap_or("").to_lowercase());
            apps.insert(program.rsplit('/').next().unwrap_or("").to_lowercase());
        }
        apps.remove("");
        let mime = mark.descendants().find(|n| n.has_tag_name(MIME)).and_then(|n| n.attribute("type")).unwrap_or("");
        let name = Path::new(&path).file_stem().unwrap_or_default().to_string_lossy();
        out.push(json!({ "path": path, "name": name, "time": time, "mime": mime, "apps": apps }));
        if out.len() >= count {
            break;
        }
    }
    out
}

pub fn main(args: &[String]) -> ExitCode {
    println!("{}", Value::from(recent(args.first().and_then(|a| a.parse().ok()).unwrap_or(6))));
    ExitCode::SUCCESS
}
