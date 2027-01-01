// SPDX-License-Identifier: MIT
// From: https://github.com/jswysnemc/wayscrollshot, src/stitch/band/fixed.rs
use super::pixels::Image;

const ROW_MAX_DIFF: f32 = 2.0;

#[derive(Default)]
struct Band {
    committed: i32,
    pending: Option<i32>,
    sampled: bool,
}

impl Band {
    fn update(&mut self, candidate: i32) {
        if !self.sampled || candidate <= self.committed {
            self.committed = candidate;
            self.sampled = true;
            self.pending = None;
        } else if let Some(pending) = self.pending {
            self.committed = pending.min(candidate);
            self.pending = None;
        } else {
            self.pending = Some(candidate);
        }
    }
}

#[derive(Default)]
pub struct FixedRegions {
    header: Band,
    footer: Band,
}

impl FixedRegions {
    pub fn top(&self) -> i32 {
        self.header.committed
    }

    pub fn bottom(&self) -> i32 {
        self.footer.committed
    }

    pub fn observe(&mut self, previous: &Image, current: &Image, offset: i32) -> Option<(i32, i32)> {
        if offset.abs() < 12 || previous.height() != current.height() {
            return None;
        }
        let (header, footer) = (scan(previous, current, false), scan(previous, current, true));
        self.header.update(header);
        self.footer.update(footer);
        Some((header, footer))
    }
}

fn scan(previous: &Image, current: &Image, bottom: bool) -> i32 {
    let side = side_ignore(current.width());
    let width = current.width() - side * 2;
    let mut count = 0;
    while count < current.height() / 3 {
        let y = if bottom {
            current.height() - 1 - count
        } else {
            count
        };
        if row_diff(previous.row(y), current.row(y), side, width) > ROW_MAX_DIFF {
            break;
        }
        count += 1;
    }
    count
}

fn side_ignore(width: i32) -> i32 {
    50.max(width / 20).min(width / 3).min((width - 1) / 2)
}

fn row_diff(a: &[u32], b: &[u32], start: i32, width: i32) -> f32 {
    let mut sum = 0.0;
    let mut count = 0;
    for x in (start as usize..(start + width) as usize).step_by((width / 256).max(1) as usize) {
        for shift in [16, 8, 0] {
            sum += (((a[x] >> shift) & 255) as i32 - ((b[x] >> shift) & 255) as i32).abs() as f32;
            count += 1;
        }
    }
    sum / count as f32
}
