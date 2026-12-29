# SPDX-License-Identifier: GPL-3.0-or-later
"""The rainbow moves across."""
from kit import DIRECTION, SPEED, hue, way

NAME = "Wave"
COLORS = 0
WIDE = True
SETTINGS = {"speed": SPEED, "width": {"name": "Width", "min": 0.3, "max": 3, "value": 1}, "direction": DIRECTION}


def light(x, y, time, settings, colors):
    return hue(way(x, settings) / settings["width"] - time * settings["speed"] / 6)
