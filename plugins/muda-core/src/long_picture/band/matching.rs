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
        let mut best_coarse = (inside, f32::INFINITY);
        let mut accepted: Option<(i32, i32, f32)> = None;
        let mut consider = |pos: i32| {
            let d = diff(pos);
            if d.total_cmp(&best_coarse.1).is_lt() {
                best_coarse = (pos, d);
            }
            if d <= ACCEPT_DIFF {
                let dist = (pos - inside).abs();
                let replace = match accepted {
                    None => true,
                    Some((_, best_dist, best_d)) => dist < best_dist || (dist == best_dist && d.total_cmp(&best_d).is_lt()),
                };
                if replace {
                    accepted = Some((pos, dist, d));
                }
            }
        };
        consider(self.anchor.clamp(0, maximum));
        consider(maximum);
        let mut pos = 0;
        while pos <= maximum {
            consider(pos);
            pos += 8;
        }
        let best = best_coarse.0;
        for fine in (best - 8).max(0)..=(best + 8).min(maximum) {
            let d = diff(fine);
            if d <= ACCEPT_DIFF {
                let dist = (fine - inside).abs();
                let replace = match accepted {
                    None => true,
                    Some((_, best_dist, best_d)) => dist < best_dist || (dist == best_dist && d.total_cmp(&best_d).is_lt()),
                };
                if replace {
                    accepted = Some((fine, dist, d));
                }
            }
        }
        accepted.map(|(p, _, _)| p)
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
