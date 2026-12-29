# SPDX-License-Identifier: GPL-3.0-or-later
"""Quickly up, slowly down."""
from kit import SPEED, dim

NAME = "Pulse"
COLORS = 1
SETTINGS = {"speed": SPEED, "rest": {"name": "Light in between", "min": 0, "max": 0.6, "value": 0.08}}


def light(x, y, time, settings, colors):
    beat = time * settings["speed"] / 2 % 1
    shape = beat / 0.12 if beat < 0.12 else (1 - (beat - 0.12) / 0.88) ** 2
    return dim(colors[0], settings["rest"] + (1 - settings["rest"]) * shape)
