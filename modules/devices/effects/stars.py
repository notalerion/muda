# SPDX-License-Identifier: GPL-3.0-or-later
"""Single lights come and go."""
from kit import SPEED, chance, mix, swing

NAME = "Stars"
COLORS = 2
WIDE = True
SETTINGS = {"speed": SPEED, "amount": {"name": "How many", "min": 0.1, "max": 0.9, "value": 0.4}}


def light(x, y, time, settings, colors):
    own = time * settings["speed"] / 3 + chance(x, y) * 7
    lit = chance(x, y, int(own)) < settings["amount"]
    return mix(colors[1], colors[0], swing(own) if lit else 0)
