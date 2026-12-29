# SPDX-License-Identifier: GPL-3.0-or-later
"""Between two colours, at most twice a second: faster flashing can harm people."""
from kit import mix

NAME = "Flash"
COLORS = 2
SETTINGS = {"speed": {"name": "Speed", "min": 0.3, "max": 2, "value": 1}, "soft": {"name": "Softness", "min": 0.05, "max": 0.5, "value": 0.15}}


def light(x, y, time, settings, colors):
    beat = time * min(2, settings["speed"]) % 1
    edge = min(beat, abs(beat - 0.5), 1 - beat) / settings["soft"]
    part = 0.5 + 0.5 * min(1, edge) * (1 if beat < 0.5 else -1)
    return mix(colors[1], colors[0], part)
