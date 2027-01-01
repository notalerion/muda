// SPDX-License-Identifier: GPL-3.0-or-later
//! How long the processor held back because it was hot. Asks without root, and only while somebody looks.
//! New: looked at s-tui and thermald, which count the events; a short peak counts as one too, so here only the time is taken.
//!
//! Intel: *_throttle_total_time_ms grows when a hot spell ends, not for limits of power and not for short peaks:
//! https://github.com/torvalds/linux/blob/master/drivers/thermal/intel/therm_throt.c
//! Others: the kernel slows a "Processor" down when a zone is over its limit: Documentation/ABI/testing/sysfs-class-thermal

use super::machine::{number, numbered};
use crate::util::read;
use serde::Serialize;
use std::collections::VecDeque;
use std::path::PathBuf;
use std::time::Instant;

const WINDOW: f64 = 300.0;
const NOBODY_LOOKED: f64 = 30.0;
const TOO_SOON: f64 = 0.4;
const MUCH_OF_THE_TIME: f64 = 0.1;

#[derive(Serialize)]
pub struct Held {
    seconds: f64,
    over: f64,
    much: bool,
    since_start: Option<f64>,
}

struct Look {
    passed: f64,
    held: f64,
}

pub struct Heat {
    counters: Vec<PathBuf>,
    coolers: Vec<PathBuf>,
    counted: Vec<Option<i64>>,
    at: Option<Instant>,
    looks: VecDeque<Look>,
}

fn grown(now: &[Option<i64>], before: &[Option<i64>]) -> f64 {
    let most = now.iter().zip(before).filter_map(|(n, b)| Some((*n)? - (*b)?)).max();
    most.unwrap_or(0).max(0) as f64 / 1000.0
}

impl Heat {
    pub fn new() -> Heat {
        let kinds = ["core", "package"].map(|k| format!("thermal_throttle/{k}_throttle_total_time_ms"));
        let mut counters: Vec<PathBuf> = numbered("/sys/devices/system/cpu", "cpu").iter().flat_map(|c| kinds.iter().map(|k| c.join(k))).collect();
        counters.retain(|f| f.exists());
        let mut coolers = numbered("/sys/class/thermal", "cooling_device");
        coolers.retain(|c| read(c.join("type")).trim() == "Processor");
        Heat { counters, coolers: coolers.iter().map(|c| c.join("cur_state")).collect(), counted: vec![], at: None, looks: VecDeque::new() }
    }

    fn sums(&self) -> (f64, f64) {
        self.looks.iter().fold((0.0, 0.0), |(held, over), l| (held + l.held, over + l.passed))
    }

    pub fn look(&mut self) {
        let passed = self.at.map(|at| at.elapsed().as_secs_f64());
        if passed.is_some_and(|p| p < TOO_SOON) {
            return;
        }
        self.at = Some(Instant::now());
        let now: Vec<Option<i64>> = self.counters.iter().map(|f| read(f).trim().parse().ok()).collect();
        let before = std::mem::replace(&mut self.counted, now);
        let Some(passed) = passed else { return };
        if passed > NOBODY_LOOKED {
            self.looks.clear();
            return;
        }
        let cooled = self.coolers.iter().any(|c| number(c) > 0);
        let (held, over) = self.sums();
        let held = if cooled { passed } else { grown(&self.counted, &before).min(over + passed - held) };
        self.looks.push_back(Look { passed, held });
        while self.sums().1 > WINDOW {
            self.looks.pop_front();
        }
    }

    /// None: this computer does not tell, or nobody has looked twice yet
    pub fn held(&self) -> Option<Held> {
        let (seconds, over) = self.sums();
        if over == 0.0 || (self.counters.is_empty() && self.coolers.is_empty()) {
            return None;
        }
        let since_start = self.counted.iter().flatten().max().map(|ms| *ms as f64 / 1000.0);
        Some(Held { seconds: seconds.min(over), over, much: seconds >= MUCH_OF_THE_TIME * over, since_start })
    }
}
