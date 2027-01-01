// SPDX-License-Identifier: MIT
// From: https://github.com/jswysnemc/wayscrollshot, src/stitch/band/motion.rs
use super::profile::{bottom_ignore, top_ignore, Signature, Weights, ALL_BANDS, BAND_COUNT};

pub(crate) struct MotionMask {
    motion: Weights,
    sampled: bool,
    pub weights: Weights,
}

impl Default for MotionMask {
    fn default() -> Self {
        Self {
            motion: [0.0; BAND_COUNT],
            sampled: false,
            weights: ALL_BANDS,
        }
    }
}

impl MotionMask {
    pub fn observe(&mut self, previous: &Signature, current: &Signature) {
        let height = current.len() as i32;
        if previous.len() != current.len() {
            return;
        }
        let start = top_ignore(height);
        let end = height - bottom_ignore(height);
        let mut motion = [0.0_f32; BAND_COUNT];
        for y in start as usize..end as usize {
            for (g, value) in motion.iter_mut().enumerate() {
                *value += (previous[y][g] - current[y][g]).abs();
            }
        }
        for value in &mut motion {
            *value /= (end - start) as f32;
        }
        let strongest = motion.iter().copied().fold(0.0_f32, f32::max);
        if strongest < 1.0 {
            return;
        }
        for (g, &value) in motion.iter().enumerate() {
            let relative = if value < 1.0 { 0.0 } else { value / strongest };
            self.motion[g] = if self.sampled {
                self.motion[g] * 0.5 + relative * 0.5
            } else {
                relative
            };
        }
        self.sampled = true;
        let weights = self
            .motion
            .map(|value| if value >= 0.10 { 1.0 } else { 0.0 });
        let moving = weights.iter().filter(|&&w| w > 0.0).count();
        self.weights = if (3..BAND_COUNT).contains(&moving) { weights } else { ALL_BANDS };
    }
}
