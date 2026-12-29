# SPDX-License-Identifier: GPL-3.0-or-later
"""Two beats and a rest."""
from kit import bump, mix

NAME = "Heartbeat"
COLORS = 2
SETTINGS = {"rate": {"name": "Beats a minute", "min": 40, "max": 140, "value": 65}}
USUAL = ["#ff0030", "#200006"]


def light(x, y, time, settings, colors):
    beat = time * settings["rate"] / 60 % 1
    return mix(colors[1], colors[0], max(bump(beat - 0.12, 0.13), 0.65 * bump(beat - 0.38, 0.17)))
