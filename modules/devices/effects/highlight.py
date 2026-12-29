# SPDX-License-Identifier: GPL-3.0-or-later
"""One soft spot of light wanders over a quiet ground."""
from kit import SPEED, bump, drift, mix

NAME = "Highlight"
COLORS = 2
WIDE = True
SETTINGS = {"speed": SPEED, "width": {"name": "Width", "min": 0.15, "max": 0.8, "value": 0.35}}


def light(x, y, time, settings, colors):
    middle = drift(time * settings["speed"] / 3)
    return mix(colors[1], colors[0], bump(x - middle, settings["width"]))
