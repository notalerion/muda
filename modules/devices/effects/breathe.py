# SPDX-License-Identifier: GPL-3.0-or-later
"""Slowly on and off; the second colour is what it goes down to."""
from kit import SPEED, mix, swing

NAME = "Breathing"
COLORS = 2
SETTINGS = {"speed": SPEED}


def light(x, y, time, settings, colors):
    return mix(colors[1], colors[0], swing(time * settings["speed"] / 5))
