// SPDX-License-Identifier: MIT
// From: https://github.com/jswysnemc/wayscrollshot, src/stitch/band/session.rs, algorithm.rs and types.rs
use super::compare::{overlap_diff, Window};
use super::fixed::FixedRegions;
use super::long_image::LongImage;
use super::motion::MotionMask;
use super::pixels::{Image, TooLarge};
use super::profile::{compute, Signature};

pub const MIN_OVERLAP: i32 = 100;
pub const ACCEPT_DIFF: f32 = 9.0;
pub const APPROX_DIFF: f32 = 1.0;
pub const RIVAL_DIFF: f32 = 2.0;
const MIN_APPEND: i32 = 15;

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum Edge {
    Start,
    End,
}

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum Status {
    Appended,
    NoProgress,
    NoMatch,
}

pub struct Stitcher {
    pub long: LongImage,
    last_frame: Image,
    pub(crate) last_cols: Signature,
    pub(crate) fixed: FixedRegions,
    pub(crate) motion: MotionMask,
    pub(crate) last_offset: i32,
    pub(crate) anchor: i32,
    pending_edge: Option<Edge>,
    growth_edge: Option<Edge>,
    pub unsure: bool,
}

pub(crate) fn overhang(position: i32, frame_height: i32, full_height: i32) -> (i32, Edge) {
    let top = (-position).max(0);
    let bottom = (position + frame_height - full_height).max(0);
    (top.max(bottom), if bottom >= top { Edge::End } else { Edge::Start })
}

impl Stitcher {
    pub fn new(frame: Image) -> Self {
        let cols = compute(&frame);
        Self {
            long: LongImage::of(&frame, cols.clone()),
            last_frame: frame,
            last_cols: cols,
            fixed: FixedRegions::default(),
            motion: MotionMask::default(),
            last_offset: 0,
            anchor: 0,
            pending_edge: None,
            growth_edge: None,
            unsure: false,
        }
    }

    pub(crate) fn window(&self) -> Window {
        Window { minimum: MIN_OVERLAP, top: self.fixed.top(), bottom: self.fixed.bottom() }
    }

    pub(crate) fn known_diff(&self, cols: &Signature, pos: i32, excluded: (i32, i32)) -> (f32, i32) {
        overlap_diff(&self.long.cols, cols, pos, self.window(), excluded, &self.motion.weights)
    }

    pub(crate) fn reachable(&self, pos: i32, height: i32) -> bool {
        (pos - self.anchor).abs() <= height - MIN_OVERLAP
    }

    fn remember(&mut self, frame: Image, cols: Signature, position: i32) {
        self.last_offset = position - self.anchor;
        self.unsure = self.unsure || self.has_rival(&cols);
        self.anchor = position;
        self.pending_edge = None;
        self.last_frame = frame;
        self.last_cols = cols;
    }

    fn adopt(&mut self, frame: Image, cols: Signature, position: i32) -> Result<Status, TooLarge> {
        self.remember(frame, cols, position);
        Ok(Status::NoProgress)
    }

    pub fn push(&mut self, frame: Image) -> Result<Status, TooLarge> {
        if frame.width() != self.long.width() {
            return Ok(Status::NoMatch);
        }
        let cols = compute(&frame);
        let (height, full) = (frame.height(), self.long.height());
        if cols == self.last_cols {
            self.pending_edge = None;
            return Ok(Status::NoProgress);
        }
        self.motion.observe(&self.last_cols, &cols);
        let (offset, confidence) = self.find_offset(&cols);
        let predicted = self.anchor + offset;
        let at_start = self.anchor <= MIN_APPEND;
        let at_end = self.anchor + height >= full - MIN_APPEND;
        let doubtful = confidence > ACCEPT_DIFF || overhang(predicted, height, full).0 == 0 && self.known_diff(&cols, predicted, (0, 0)).0 > ACCEPT_DIFF;
        let mut position = predicted;
        if doubtful {
            let near = if at_start || at_end { self.find_edge(&cols, predicted) } else { None };
            if near.is_none() {
                if let Some(known) = self.find_known(&cols, predicted) {
                    self.fixed.observe(&self.last_frame, &frame, known - self.anchor);
                    return self.adopt(frame, cols, known);
                }
            }
            let Some(found) = near.or_else(|| self.find_edge(&cols, predicted)) else {
                return Ok(Status::NoMatch);
            };
            position = found;
        }
        let offset = position - self.anchor;
        let (header, footer) = self.fixed.observe(&self.last_frame, &frame, offset).unwrap_or((self.fixed.top(), self.fixed.bottom()));
        let (beyond, edge) = overhang(position, height, full);
        if beyond == 0 {
            return self.adopt(frame, cols, position);
        }
        let (trim, excluded) = if edge == Edge::End {
            let trim = footer.min(height / 3).min(full / 3).min(full - position).max(0);
            (trim, (0, trim))
        } else {
            let trim = header.min(height - beyond).max(0);
            (trim, (trim, 0))
        };
        let (diff, overlap) = self.known_diff(&cols, position, excluded);
        let valid = diff <= ACCEPT_DIFF && overlap >= MIN_OVERLAP;
        let turned = self.growth_edge.is_some_and(|grown| grown != edge)
            && (if edge == Edge::Start { at_start } else { at_end })
            && offset.abs() >= MIN_APPEND
            && overlap >= MIN_OVERLAP;
        if !valid && !turned {
            if let Some(known) = self.find_known(&cols, predicted) {
                return self.adopt(frame, cols, known);
            }
        }
        if beyond < MIN_APPEND {
            self.pending_edge = Some(edge);
            return Ok(Status::NoProgress);
        }
        if self.pending_edge.take().is_some_and(|pending| pending != edge) || !valid && !turned {
            return Ok(Status::NoMatch);
        }
        if edge == Edge::End {
            self.long.append(&frame, &cols, beyond + trim, trim)?;
        } else {
            self.long.prepend(&frame, &cols, beyond + trim, trim)?;
        }
        self.growth_edge = Some(edge);
        self.remember(frame, cols, position);
        self.anchor = position.max(0);
        Ok(Status::Appended)
    }
}
