// SPDX-License-Identifier: MIT
// From: https://github.com/jswysnemc/wayscrollshot, src/stitch/band/matching.rs
use super::profile::{Signature, NO_MATCH};
use super::stitcher::{overhang, Edge, Stitcher, ACCEPT_DIFF, MIN_OVERLAP};

impl Stitcher {
    pub(crate) fn find_known(&self, cols: &Signature, prediction: i32) -> Option<i32> {
        let maximum = self.long.height() - cols.len() as i32;
        let inside = prediction.clamp(0, maximum);
        let diff = |pos: i32| self.known_diff(cols, pos, (0, 0)).0;
        if diff(inside) <= ACCEPT_DIFF {
            return Some(inside);
        }
        let mut seen: Vec<(i32, f32)> = [self.anchor.clamp(0, maximum), maximum].into_iter().chain((0..=maximum).step_by(8)).map(|pos| (pos, diff(pos))).collect();
        let best = seen.iter().copied().min_by(|a, b| a.1.total_cmp(&b.1)).map_or(inside, |b| b.0);
        seen.extend(((best - 8).max(0)..=(best + 8).min(maximum)).map(|pos| (pos, diff(pos))));
        seen.retain(|s| s.1 <= ACCEPT_DIFF);
        seen.into_iter().min_by(|a, b| (a.0 - inside).abs().cmp(&(b.0 - inside).abs()).then(a.1.total_cmp(&b.1))).map(|s| s.0)
    }

    fn visit_edge(&self, cols: &Signature, pos: i32, best: &mut (i32, f32)) {
        let height = cols.len() as i32;
        let (amount, edge) = overhang(pos, height, self.long.height());
        if amount <= 0 || !self.reachable(pos, height) {
            return;
        }
        let excluded = if edge == Edge::Start {
            (self.fixed.top(), 0)
        } else {
            (0, self.fixed.bottom())
        };
        let (diff, length) = self.known_diff(cols, pos, excluded);
        if length >= MIN_OVERLAP && diff < best.1 {
            *best = (pos, diff);
        }
    }

    pub(crate) fn find_edge(&self, cols: &Signature, prediction: i32) -> Option<i32> {
        let (full, height) = (self.long.height(), cols.len() as i32);
        let (minimum, maximum) = (MIN_OVERLAP - height, full - MIN_OVERLAP);
        if minimum > maximum {
            return None;
        }
        let mut best = (prediction.clamp(minimum, maximum), NO_MATCH);
        for pos in [prediction, self.anchor, self.anchor + self.last_offset] {
            self.visit_edge(cols, pos.clamp(minimum, maximum), &mut best);
        }
        let ranges = [
            (minimum.max(full - height + 1), maximum),
            (minimum, maximum.min(-1)),
            (
                (prediction - 160).clamp(minimum, maximum),
                (prediction + 160).clamp(minimum, maximum),
            ),
        ];
        for (start, end) in ranges {
            if start > end {
                continue;
            }
            for pos in (start..=end).step_by(8).chain(std::iter::once(end)) {
                self.visit_edge(cols, pos, &mut best);
            }
        }
        if best.1 < NO_MATCH {
            for pos in minimum.max(best.0 - 8)..=maximum.min(best.0 + 8) {
                self.visit_edge(cols, pos, &mut best);
            }
        }
        (best.1 <= ACCEPT_DIFF).then_some(best.0)
    }
}
