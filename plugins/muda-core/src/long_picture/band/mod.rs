// SPDX-License-Identifier: MIT
// From: https://github.com/jswysnemc/wayscrollshot, src/stitch/band (MIT, docs/licences/wayscrollshot.txt), after https://github.com/jswysnemc/mark-shot (Apache-2.0)
//! Finds where a new picture of a part that scrolls lies in the long one, and adds what is new. Bars that stand still are taken once.

mod adjacent;
mod compare;
mod fixed;
mod long_image;
mod matching;
mod motion;
pub mod pixels;
mod profile;
pub mod stitcher;
