# SPDX-License-Identifier: GPL-3.0-or-later
"""Glowing coal: every place flickers on its own."""
from kit import SPEED, chance, dim, drift, mix

NAME = "Ember"
COLORS = 2
SETTINGS = {"speed": SPEED, "strength": {"name": "Flicker", "min": 0.1, "max": 1, "value": 0.6}}
USUAL = ["#ff5a00", "#a00000"]


def light(x, y, time, settings, colors):
    now, own = time * settings["speed"], chance(x, y) * 100
    glow = 0.7 * drift(now * 0.8, own) + 0.3 * drift(now * 3, own + 9)
    return dim(mix(colors[1], colors[0], glow), 1 - settings["strength"] * (1 - glow))
