// SPDX-License-Identifier: MIT
// From: https://github.com/jswysnemc/wayscrollshot, src/stitch/band/pixels.rs
pub const MAX_PIXELS: usize = 40 * 1024 * 1024;
pub const MAX_ROWS: usize = 32_000;

#[derive(Debug)]
pub struct TooLarge;

pub struct Image {
    width: i32,
    height: i32,
    pub pixels: Vec<u32>,
}

impl Image {
    pub fn from_pixels(width: i32, height: i32, pixels: Vec<u32>) -> Option<Self> {
        let fits = width > 0 && height > 0 && pixels.len() == width as usize * height as usize && pixels.len() <= MAX_PIXELS;
        fits.then_some(Self { width, height, pixels })
    }

    pub fn width(&self) -> i32 {
        self.width
    }

    pub fn height(&self) -> i32 {
        self.height
    }

    pub fn row(&self, y: i32) -> &[u32] {
        assert!(y >= 0 && y < self.height);
        let start = y as usize * self.width as usize;
        &self.pixels[start..start + self.width as usize]
    }
}

pub fn allocate(len: usize) -> Result<Vec<u32>, TooLarge> {
    let mut pixels = Vec::new();
    pixels.try_reserve_exact(len).map_err(|_| TooLarge)?;
    pixels.resize(len, 0);
    Ok(pixels)
}
