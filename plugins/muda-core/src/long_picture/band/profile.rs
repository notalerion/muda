// SPDX-License-Identifier: MIT
// From: https://github.com/jswysnemc/wayscrollshot, src/stitch/band/profile.rs
use super::pixels::Image;

pub const NO_MATCH: f32 = 1.0e9;

pub const BAND_COUNT: usize = 8;
pub type Signature = Vec<[f32; BAND_COUNT]>;
pub type Weights = [f32; BAND_COUNT];
pub const ALL_BANDS: Weights = [1.0; BAND_COUNT];

fn band_columns(width: i32, band: usize) -> (i32, i32) {
    let span = (0.96_f32 - 0.04_f32) / BAND_COUNT as f32;
    let start = 0.04 + span * band as f32;
    let first = ((width as f32 * start).round() as i32).clamp(0, width - 1);
    let last = (width as f32 * (start + span * 0.95)).round() as i32;
    (first, last.clamp(first, width - 1))
}

pub fn compute(frame: &Image) -> Signature {
    let mut result = vec![[0.0; BAND_COUNT]; frame.height() as usize];
    for band in 0..BAND_COUNT {
        let (start, end) = band_columns(frame.width(), band);
        let count = (end - start + 1).clamp(1, 9);
        let step = (end - start) as f32 / (count - 1).max(1) as f32;
        for (y, row) in result.iter_mut().enumerate() {
            let mut sum = 0.0;
            for i in 0..count {
                let x = ((start as f32 + i as f32 * step).round() as i32).clamp(0, frame.width() - 1);
                let pixel = frame.row(y as i32)[x as usize];
                sum += 0.299 * ((pixel >> 16) & 255) as f32
                    + 0.587 * ((pixel >> 8) & 255) as f32
                    + 0.114 * (pixel & 255) as f32;
            }
            row[band] = sum / count as f32;
        }
    }
    result
}

fn scaled_ignore(height: i32, ratio: f32) -> i32 {
    if height < 80 {
        0
    } else {
        (height / 4).min(16.max((height as f32 * ratio) as i32))
    }
}

pub fn top_ignore(height: i32) -> i32 {
    scaled_ignore(height, 0.10)
}

pub fn bottom_ignore(height: i32) -> i32 {
    scaled_ignore(height, 0.08)
}
