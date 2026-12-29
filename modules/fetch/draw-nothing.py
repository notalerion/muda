#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Draws logos/nothing.txt: the ball of dots of the nothing wallpaper, lit from the left, one dot in red.
usage: draw-nothing.py > logos/nothing.txt   Colours $1 white, $2 red, $3 and $4 greys: configs/nothing.json"""
import math

N = 11
RED = (8, 2)
for row in range(N):
    line, last = "", ""
    for col in range(N):
        x, y = (col - N // 2) / 5.3, (row - N // 2) / 5.3
        depth = 1 - x * x - y * y
        glow = -.62 * x - .55 * y + .56 * math.sqrt(depth) if depth > 0 else -1
        if (col, row) == RED:
            colour, dot = "$2", "●"
        elif depth <= 0:
            colour, dot = "", " "
        elif glow > .62:
            colour, dot = "$1", "●"
        elif glow > .3:
            colour, dot = "$3", "●"
        elif glow > 0:
            colour, dot = "$3", "•"
        else:
            colour, dot = "$4", "·"
        if colour and colour != last:
            line += colour
            last = colour
        line += dot + " "
    print(line.rstrip())
