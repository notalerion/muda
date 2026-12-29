# SPDX-License-Identifier: GPL-3.0-or-later
"""Stands still. More than one colour: from left to right."""
from kit import along

NAME = "One colour"
COLORS = 1
STILL = True


def light(x, y, time, settings, colors):
    return colors[0] if len(colors) < 3 else along(colors, x)
