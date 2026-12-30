#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# From: upstream/glyph-rice/config/quickshell/glyph/{home/Back.qml,components/Orb.qml,components/shaders/dots.frag}
"""Draws the wallpapers of the nothing style as glyph-rice draws its own: a quiet grid of dots, a sphere of dots low on the right.

Usage: generate.py [FOLDER]   (needs python-pillow; default: this folder)
File names are what the shell looks for: STYLE-MODE-ORIENTATION.webp
"""
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw

DRAWN_LONG, DRAWN_SHORT = 1920, 1080
PIXELS = 2
SMOOTH = 2  # drawn larger, then reduced
GRID, GRID_DOT = 32, 1.5
SPHERE, SPHERE_PITCH, SPHERE_DOT = 1100, 14, 4.2
CORNER_FROM_RIGHT, CORNER_FROM_BELOW = 720, 580
LIGHT, LIGHT_REACH = (352, 330), 730
OPACITY = 0.18

MODES = {
    "dark": (0x00, 0x1A, 0xF2),
    "light": (0xE9, 0xF1, 0x0B),
}


def draw(width: int, height: int, back: int, quiet: int, strong: int) -> Image.Image:
    scale = PIXELS * SMOOTH
    image = Image.new("L", (width * scale, height * scale), back)
    pen = ImageDraw.Draw(image)

    def dot(x: float, y: float, radius: float, grey: int) -> None:
        pen.ellipse([(x - radius) * scale, (y - radius) * scale, (x + radius) * scale, (y + radius) * scale], fill=grey)

    for row in range(height // GRID + 1):
        for col in range(width // GRID + 1):
            dot((col + 0.5) * GRID, (row + 0.5) * GRID, GRID_DOT, quiet)
    left, top = width - CORNER_FROM_RIGHT, height - CORNER_FROM_BELOW
    for row in range(SPHERE // SPHERE_PITCH + 1):
        for col in range(SPHERE // SPHERE_PITCH + 1):
            x, y = (col + 0.5) * SPHERE_PITCH, (row + 0.5) * SPHERE_PITCH
            if math.hypot(x - SPHERE / 2, y - SPHERE / 2) > SPHERE / 2:
                continue
            level = OPACITY * max(0.0, 1 - math.hypot(x - LIGHT[0], y - LIGHT[1]) / LIGHT_REACH)
            dot(left + x, top + y, SPHERE_DOT, round(back + (strong - back) * level))
    return image.resize((width * PIXELS, height * PIXELS), Image.Resampling.LANCZOS)


def main() -> None:
    folder = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parent
    for mode, greys in MODES.items():
        for name, size in {"landscape": (DRAWN_LONG, DRAWN_SHORT), "portrait": (DRAWN_SHORT, DRAWN_LONG)}.items():
            draw(*size, *greys).convert("RGB").save(folder / f"nothing-{mode}-{name}.webp", lossless=True, method=6)


if __name__ == "__main__":
    main()
