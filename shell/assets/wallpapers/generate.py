#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Draws the wallpapers of the nothing style: a lit sphere as a halftone of dots.

Usage: generate.py [FOLDER]   (needs python-pillow; default: this folder)
File names are what the shell looks for: STYLE-MODE-ORIENTATION.webp
"""
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw

LONG, SHORT = 3840, 2160
PITCH = 24  # 12 px on a 1080p screen
SMOOTH = 4  # drawn larger, then reduced
LIGHT_FROM = (-0.62, -0.62, 0.48)

# background, quiet dot, brightest dot of the sphere
MODES = {
    "dark": (0x00, 0x1E, 0x9C),
    "light": (0xE9, 0xD6, 0x5A),
}


def draw(width: int, height: int, back: int, quiet: int, strong: int) -> Image.Image:
    image = Image.new("L", (width * SMOOTH // 2, height * SMOOTH // 2), back)
    pen = ImageDraw.Draw(image)
    scale = SMOOTH / 2
    # The sphere hangs low on the right, cut by the edge, so windows and text stay readable
    radius = 0.40 * LONG / 2 * 1.18
    cx, cy = (width * 0.74, height * 0.66) if width > height else (width * 0.62, height * 0.70)
    for row in range(height // PITCH):
        for col in range(width // PITCH):
            x, y = (col + 0.5) * PITCH, (row + 0.5) * PITCH
            u, v = (x - cx) / radius, (y - cy) / radius
            inside = 1 - u * u - v * v
            level = 0.0
            if inside > 0:
                level = max(0.0, u * LIGHT_FROM[0] + v * LIGHT_FROM[1] + math.sqrt(inside) * LIGHT_FROM[2])
            size = 2.0 + 7.0 * level
            grey = round(quiet + (strong - quiet) * level)
            box = [(x - size) * scale, (y - size) * scale, (x + size) * scale, (y + size) * scale]
            pen.ellipse(box, fill=grey)
    return image.resize((width, height), Image.Resampling.LANCZOS)


def main() -> None:
    folder = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parent
    for mode, greys in MODES.items():
        for name, size in {"landscape": (LONG, SHORT), "portrait": (SHORT, LONG)}.items():
            draw(*size, *greys).convert("RGB").save(folder / f"nothing-{mode}-{name}.webp", lossless=True, method=6)


if __name__ == "__main__":
    main()
