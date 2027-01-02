// SPDX-License-Identifier: MIT
// From: https://github.com/jswysnemc/wayscrollshot, src/stitch/band/compare.rs
use super::profile::{bottom_ignore, top_ignore, Signature, Weights, BAND_COUNT, NO_MATCH};

#[derive(Clone, Copy)]
pub(crate) struct Window {
    pub minimum: i32,
    pub top: i32,
    pub bottom: i32,
}

impl Window {
    fn crop(self, length: i32, height: i32) -> bool {
        length >= self.minimum + top_ignore(height) + bottom_ignore(height)
    }

    fn bounds(self, height: i32, crop: bool) -> (i32, i32) {
        let lo = if crop { self.top.max(top_ignore(height)) } else { self.top };
        let hi = if crop {
            (height - self.bottom).min(height - bottom_ignore(height))
        } else {
            height - self.bottom
        };
        (lo, hi)
    }
}

fn textured(cols: &Signature, y: usize, weights: &Weights) -> bool {
    y > 0
        && weights
            .iter()
            .enumerate()
            .any(|(g, &weight)| weight > 0.0 && (cols[y][g] - cols[y - 1][g]).abs() > 1.0)
}

fn trimmed_mean(sums: &[f32; BAND_COUNT], rows: i32, weights: &Weights) -> f32 {
    let (mut sum, mut total, mut worst, mut worst_weight, mut active) = (0.0, 0.0, 0.0, 0.0, 0);
    for g in 0..BAND_COUNT {
        if weights[g] <= 0.0 {
            continue;
        }
        let value = weights[g] * sums[g];
        sum += value;
        total += weights[g];
        active += 1;
        if value > worst {
            worst = value;
            worst_weight = weights[g];
        }
    }
    if active >= 4 {
        sum -= worst;
        total -= worst_weight;
    }
    if rows <= 0 || total <= 0.0 {
        NO_MATCH
    } else {
        sum / (rows as f32 * total)
    }
}

struct Span {
    first: i32,
    second: i32,
    length: i32,
}

fn span_diff(first: &Signature, second: &Signature, span: Span, window: Window, moves: bool, weights: &Weights) -> f32 {
    let (h1, h2) = (first.len() as i32, second.len() as i32);
    if span.length < window.minimum {
        return NO_MATCH;
    }
    let crop = window.crop(span.length, h2);
    let minimum = if crop { 24.max(window.minimum / 2) } else { window.minimum };
    let (lo2, hi2) = window.bounds(h2, crop);
    let mut i_lo = (lo2 - span.second).max(0);
    let mut i_hi = (hi2 - span.second).min(span.length);
    if moves {
        let (lo1, hi1) = window.bounds(h1, crop);
        i_lo = i_lo.max(lo1 - span.first);
        i_hi = i_hi.min(hi1 - span.first);
    }
    let rows = i_hi - i_lo;
    if rows < minimum {
        return NO_MATCH;
    }
    let mut textured_rows = 0;
    let mut sums = [0.0; BAND_COUNT];
    let base1 = (span.first + i_lo) as usize;
    let base2 = (span.second + i_lo) as usize;
    let count = rows as usize;
    for k in 0..count {
        let r1 = &first[base1 + k];
        let r2 = &second[base2 + k];
        for g in 0..BAND_COUNT {
            sums[g] += (r1[g] - r2[g]).abs();
        }
        if textured_rows < 8 && textured(second, base2 + k, weights) {
            textured_rows += 1;
        }
    }
    if textured_rows < 8 { NO_MATCH } else { trimmed_mean(&sums, rows, weights) }
}

pub(crate) fn frame_diff(first: &Signature, second: &Signature, offset: i32, window: Window, weights: &Weights) -> f32 {
    let length = first.len().min(second.len()) as i32 - offset.abs();
    span_diff(first, second, Span { first: offset.max(0), second: (-offset).max(0), length }, window, true, weights)
}

pub(crate) fn overlap_diff(full: &Signature, frame: &Signature, position: i32, window: Window, excluded: (i32, i32), weights: &Weights) -> (f32, i32) {
    let full_h = full.len() as i32;
    let start = excluded.0.max(position);
    let end = (full_h - excluded.1).min(position + frame.len() as i32);
    let length = (end - start).max(0);
    (span_diff(full, frame, Span { first: start, second: start - position, length }, window, false, weights), length)
}
