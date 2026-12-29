# SPDX-License-Identifier: GPL-3.0-or-later
"""Water rises and falls back, with a bright edge."""
from kit import DIRECTION, SPEED, bump, mix, swing, way

NAME = "Tide"
COLORS = 2
WIDE = True
SETTINGS = {"speed": SPEED, "height": {"name": "How far", "min": 0.3, "max": 1, "value": 0.85}, "direction": DIRECTION}
USUAL = ["#00a0ff", "#001030"]


def light(x, y, time, settings, colors):
    now = time * settings["speed"]
    edge = settings["height"] * swing(now / 9) + 0.04 * swing(now / 2.3)
    depth = way(x, settings) - edge
    water = mix(colors[1], colors[0], 0.5 - depth / 0.16)
    return mix(water, (1, 1, 1), 0.08 * bump(depth, 0.12))
