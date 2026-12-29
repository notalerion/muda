#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Draws logos/muda.txt: a black hole with its ring of light, in braille dots. usage: draw-logo.py > logos/muda.txt
The colours $1..$6 are in configs/default.json, from the left of the ring to the right."""
import math

COLS, ROWS = 30, 13
W, H = COLS * 2, ROWS * 4
TILT = math.radians(-14)
BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]
BITS = [[0x01, 0x08], [0x02, 0x10], [0x04, 0x20], [0x40, 0x80]]


def light(px: int, py: int) -> float:
    x, y = px - W / 2 + .5, py - H / 2 + .5
    r = math.hypot(x, y)
    u, v = x * math.cos(TILT) - y * math.sin(TILT), x * math.sin(TILT) + y * math.cos(TILT)
    disc = math.hypot(u, v * 5.2)  # the ring, seen almost from the side
    front = 0.0
    if 15 < disc < 30 and (v > 0 or r > 14.5):
        front = 1.0 - ((disc - 21) / 10) ** 2
    halo = math.exp(-((r - 15.5) / 2.1) ** 2) * (1.0 if v < 0 else .75)  # light bent around the hole
    if r < 13.5 and front <= 0:
        return 0.0
    return max(front, halo)


rows = []
for row in range(ROWS):
    line, last = "", 0
    for col in range(COLS):
        cell = 0
        for dy in range(4):
            for dx in range(2):
                px, py = col * 2 + dx, row * 4 + dy
                if light(px, py) > (BAYER[py % 4][px % 4] + .5) / 16 * .55 + .03:
                    cell |= BITS[dy][dx]
        colour = min(6, 1 + col * 6 // COLS)
        if cell and colour != last:
            line += f"${colour}"
            last = colour
        line += chr(0x2800 + cell) if cell else " "
    rows.append(line.rstrip())
while rows and not rows[0]:
    rows.pop(0)
while rows and not rows[-1]:
    rows.pop()
print("\n".join(rows))
