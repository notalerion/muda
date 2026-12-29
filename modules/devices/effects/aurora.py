# SPDX-License-Identifier: GPL-3.0-or-later
"""Curtains of light flow into each other."""
from kit import SPEED, along, dim, drift

NAME = "Aurora"
COLORS = 2
WIDE = True
SETTINGS = {"speed": SPEED, "strength": {"name": "Contrast", "min": 0, "max": 1, "value": 0.6}}


def light(x, y, time, settings, colors):
    now = time * settings["speed"] / 4
    tint = drift(x * 2.2 + now + y * 0.4, 1)
    veil = drift(x * 3.1 - now * 0.7 + y * 0.8, 5)
    return dim(along(colors, tint), 1 - settings["strength"] * veil)
