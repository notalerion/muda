// SPDX-License-Identifier: GPL-3.0-or-later
//! One picture of something longer than the screen: the person scrolls, this looks at the part and joins what is new.
//!
//!   muda-core long-picture "X,Y WxH" FILE
//!
//! Says { rows, state, unsure } when one of them changes; state: "still", "growing", "lost" (no place found for what is seen),
//! "full" (the limit of band/pixels.rs, it ends by itself). The line "done" ends it: the picture is in FILE, a PPM, and
//! { saved: true } is said. unsure: another place would have fitted as well, or it ended lost, so a part may be missing. When who asked is gone, nothing is left behind.
// From: https://github.com/jswysnemc/wayscrollshot, src/session.rs and src/capture.rs (MIT, docs/licences/wayscrollshot.txt)

mod band;

use crate::util::text;
use band::pixels::{Image, TooLarge};
use band::stitcher::{Status, Stitcher};
use serde_json::json;
use std::fs::OpenOptions;
use std::io::{self, BufRead, BufWriter, Write};
use std::os::unix::fs::OpenOptionsExt;
use std::path::Path;
use std::process::{Command, ExitCode, Stdio};
use std::sync::mpsc::{self, Receiver, RecvTimeoutError};
use std::time::{Duration, Instant};

const BETWEEN_LOOKS: Duration = Duration::from_millis(45);
const MISSES_UNTIL_LOST: u32 = 4;
const DONE: &str = "done";

fn orders() -> Receiver<String> {
    let (tell, heard) = mpsc::channel();
    std::thread::spawn(move || {
        for line in io::stdin().lock().lines().map_while(Result::ok) {
            if tell.send(line).is_err() {
                return;
            }
        }
    });
    heard
}

fn look(area: &str) -> io::Result<Vec<u8>> {
    let run = Command::new("grim").args(["-t", "ppm", "-g", area, "-"]).stderr(Stdio::piped()).output()?;
    if run.status.success() { Ok(run.stdout) } else { Err(io::Error::other(text(run.stderr))) }
}

fn from_ppm(data: &[u8]) -> Option<Image> {
    let mut parts = data.splitn(4, |byte| byte.is_ascii_whitespace());
    let (kind, width, height, rest) = (parts.next()?, number(parts.next()?)?, number(parts.next()?)?, parts.next()?);
    let pixels = rest.strip_prefix(b"255\n").filter(|_| kind == b"P6")?;
    let packed = pixels.chunks_exact(3).map(|p| u32::from_be_bytes([0, p[0], p[1], p[2]])).collect();
    Image::from_pixels(width, height, packed)
}

fn number(digits: &[u8]) -> Option<i32> {
    std::str::from_utf8(digits).ok()?.parse().ok()
}

fn write_ppm(picture: &Stitcher, file: &Path) -> io::Result<()> {
    let _ = std::fs::remove_file(file);
    let mut out = BufWriter::new(OpenOptions::new().write(true).create_new(true).mode(0o600).open(file)?);
    write!(out, "P6\n{} {}\n255\n", picture.long.width(), picture.long.height())?;
    for y in 0..picture.long.height() {
        for pixel in picture.long.row(y) {
            out.write_all(&pixel.to_be_bytes()[1..])?;
        }
    }
    out.flush()
}

struct Progress {
    misses: u32,
    told: (i32, &'static str, bool),
}

impl Progress {
    fn tell(&mut self, picture: &Stitcher, state: &'static str) {
        let now = (picture.long.height(), state, picture.unsure || state == "lost");
        if self.told != now {
            self.told = now;
            println!("{}", json!({ "rows": now.0, "state": state, "unsure": now.2 }));
        }
    }

    fn state_after(&mut self, status: Status) -> &'static str {
        self.misses = if status == Status::NoMatch { self.misses + 1 } else { 0 };
        match status {
            Status::NoProgress => "still",
            Status::Appended => "growing",
            Status::NoMatch if self.misses >= MISSES_UNTIL_LOST => "lost",
            Status::NoMatch => self.told.1,
        }
    }
}

fn follow(area: &str) -> Result<Option<Stitcher>, String> {
    let orders = orders();
    let mut picture = Stitcher::new(from_ppm(&look(area).map_err(|e| e.to_string())?).ok_or("grim gave no picture")?);
    let mut progress = Progress { misses: 0, told: (0, "still", false) };
    progress.tell(&picture, "still");
    let mut last = Vec::new();
    loop {
        let began = Instant::now();
        let seen = look(area).map_err(|e| e.to_string())?;
        if seen != last {
            let frame = from_ppm(&seen).ok_or("grim gave no picture")?;
            let state = match picture.push(frame) {
                Ok(status) => progress.state_after(status),
                Err(TooLarge) => "full",
            };
            progress.tell(&picture, state);
            if state == "full" {
                return Ok(Some(picture));
            }
            if state == "lost" || progress.misses == 0 {
                last = seen;
            }
        } else if progress.told.1 == "growing" {
            progress.tell(&picture, "still");
        }
        match orders.recv_timeout(BETWEEN_LOOKS.saturating_sub(began.elapsed())) {
            Ok(order) if order == DONE => {
                if progress.misses > 0 {
                    progress.tell(&picture, "lost");
                }
                return Ok(Some(picture));
            }
            Ok(_) | Err(RecvTimeoutError::Timeout) => {}
            Err(RecvTimeoutError::Disconnected) => return Ok(None),
        }
    }
}

pub fn main(args: &[String]) -> ExitCode {
    let [area, file] = args else {
        eprintln!("usage: muda-core long-picture \"X,Y WxH\" FILE");
        return ExitCode::from(2);
    };
    let saved = follow(area).and_then(|picture| {
        let Some(picture) = picture else { return Ok(false) };
        write_ppm(&picture, Path::new(file)).map(|()| true).map_err(|e| {
            let _ = std::fs::remove_file(file);
            e.to_string()
        })
    });
    match saved {
        Ok(saved) => {
            println!("{}", json!({ "saved": saved }));
            ExitCode::SUCCESS
        }
        Err(error) => {
            eprintln!("{error}");
            ExitCode::FAILURE
        }
    }
}
