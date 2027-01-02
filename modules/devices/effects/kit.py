# SPDX-License-Identifier: GPL-3.0-or-later
"""Small sums that effects share. A colour is (red, green, blue), each 0 to 1, in linear light: mixing is adding."""

import math


def mix(a, b, part):
    part = min(1.0, max(0.0, part))
    return tuple(x + (y - x) * part for x, y in zip(a, b))


def dim(colour, part):
    return tuple(v * max(0.0, part) for v in colour)


def along(colours, part):
    """The colour at `part` (0 to 1) of the way from the first to the last"""
    at = min(1.0, max(0.0, part)) * (len(colours) - 1)
    first = min(int(at), len(colours) - 2)
    return mix(colours[first], colours[first + 1], at - first)


def around(colours, part):
    """The same, but the last leads back to the first"""
    return along([*colours, colours[0]], part % 1.0)


def hue(part):
    """All colours of the rainbow, 0 to 1"""
    return tuple(min(1.0, max(0.0, abs((part * 6 + shift) % 6 - 3) - 1)) for shift in (0, 4, 2))


SWING_LUT = tuple(0.5 - 0.5 * math.cos(i * math.tau / 1024) for i in range(1024))


def swing(part):
    """0 to 1 and back, softly, once for each whole number"""
    return SWING_LUT[int(part * 1024) & 1023]


def bump(distance, width):
    """1 in the middle, softly 0 at `width`"""
    away = min(1.0, abs(distance) / max(width, 1e-6))
    t = 1.0 - away * away
    return t * t


def chance(*numbers):
    """0 to 1, always the same for the same numbers: it looks random and needs no memory"""
    h = 0x811C9DC5
    for n in numbers:
        v = int(n * 65536) & 0xFFFFFFFF
        h = ((h ^ v) * 0x9E3779B1) & 0xFFFFFFFF
    h = ((h ^ (h >> 16)) * 0x85EBCA6B) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 0xC2B2AE35) & 0xFFFFFFFF
    return ((h ^ (h >> 16)) & 0xFFFFFF) / 0x1000000


def drift(value, seed=0.0):
    """Wanders softly between 0 and 1"""
    whole = math.floor(value)
    part = value - whole
    part = part * part * (3 - 2 * part)
    return chance(whole, seed) * (1 - part) + chance(whole + 1, seed) * part


SPEED = {"name": "Speed", "min": 0.2, "max": 3, "value": 1}
DIRECTION = {"name": "Direction", "choices": [["right", "To the right"], ["left", "To the left"]], "value": "right"}


def way(x, settings):
    """x, counted from the side where the movement begins"""
    return 1 - x if settings.get("direction") == "left" else x
