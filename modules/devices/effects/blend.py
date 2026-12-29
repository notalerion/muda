# SPDX-License-Identifier: GPL-3.0-or-later
"""From one colour to the other, standing still."""
from kit import along, way

NAME = "Blend"
COLORS = 2
STILL = True
WIDE = True
SETTINGS = {
    "direction": {"name": "Direction", "choices": [["right", "Left to right"], ["left", "Right to left"], ["down", "Top to bottom"]], "value": "right"},
}


def light(x, y, time, settings, colors):
    return along(colors, y if settings["direction"] == "down" else way(x, settings))
