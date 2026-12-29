# SPDX-License-Identifier: GPL-3.0-or-later
"""A bar of light goes from side to side."""
from kit import SPEED, bump, mix, swing

NAME = "Scanner"
COLORS = 2
WIDE = True
SETTINGS = {"speed": SPEED, "width": {"name": "Width", "min": 0.1, "max": 0.7, "value": 0.3}}


def light(x, y, time, settings, colors):
    return mix(colors[1], colors[0], bump(x - swing(time * settings["speed"] / 4), settings["width"]))
