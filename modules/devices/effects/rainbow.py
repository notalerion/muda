# SPDX-License-Identifier: GPL-3.0-or-later
"""Every colour, one after the other, all lights the same."""
from kit import SPEED, hue

NAME = "Rainbow"
COLORS = 0
SETTINGS = {"speed": SPEED}


def light(x, y, time, settings, colors):
    return hue(time * settings["speed"] / 12)
