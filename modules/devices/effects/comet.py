# SPDX-License-Identifier: GPL-3.0-or-later
"""A bright head with a tail crosses the keyboard."""
from kit import DIRECTION, SPEED, mix, way

NAME = "Comet"
COLORS = 2
WIDE = True
SETTINGS = {"speed": SPEED, "tail": {"name": "Tail", "min": 0.1, "max": 1.2, "value": 0.6}, "direction": DIRECTION}


def light(x, y, time, settings, colors):
    tail = settings["tail"]
    head = time * settings["speed"] / 2.5 % 1 * (1.2 + tail) - 0.1
    behind = head - way(x, settings)
    if behind < 0:
        part = max(0.0, 1 + behind / 0.1)
    else:
        part = max(0.0, 1 - behind / tail) ** 2
    return mix(colors[1], colors[0], part)
