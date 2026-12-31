# SPDX-License-Identifier: GPL-3.0-or-later
# From: https://github.com/TheKimi7/monotile (monotile/poster.py, GPL-3.0-or-later): the sign apart from its plate
"""Pixels in, shape out: the sign of a coloured icon as a mask, a mask as a path or as dots."""
from __future__ import annotations

import math

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageStat

from svg import RGB, squared

WORK = 256
SMALL = 96
COLOURS = 10
RING = round(WORK * 0.024)
GAP = round(WORK * 0.009)
LOPSIDED = 0.055

Point = tuple[float, float]


def _binary(mask: Image.Image, least: int = 128) -> Image.Image:
    return mask.point(lambda v: 255 if v >= least else 0)


def _thinner(mask: Image.Image, pixels: int) -> Image.Image:
    for _ in range(pixels):
        mask = mask.filter(ImageFilter.MinFilter(3))
    return mask


def _area(mask: Image.Image) -> int:
    return mask.histogram()[255]


def _apart(a: RGB, b: RGB) -> int:
    return max(abs(x - y) for x, y in zip(a, b))


def _small(mask: Image.Image) -> Image.Image:
    return _binary(mask.resize((SMALL, SMALL), Image.BILINEAR))


def _large(mask: Image.Image) -> Image.Image:
    return _binary(mask.resize((WORK, WORK), Image.BILINEAR))


def _outline(mask: Image.Image) -> Image.Image:
    return ImageChops.subtract(mask, _thinner(mask, RING))


def _holes(small: Image.Image) -> Image.Image:
    w, h = small.size
    padded = Image.new("L", (w + 2, h + 2), 0)
    padded.paste(small, (1, 1))
    ImageDraw.floodfill(padded, (0, 0), 128)
    return padded.crop((1, 1, w + 1, h + 1)).point(lambda v: 255 if v == 0 else 0)


def _like_a_plate(small: Image.Image) -> bool:
    x0, y0, x1, y1 = small.getbbox()
    box = (x0, y0, x1 - 1, y1 - 1)
    corner = round(min(box[2] - x0, box[3] - y0) * 0.22)
    for shape, more in (("ellipse", {}), ("rounded_rectangle", {"radius": corner}), ("rectangle", {})):
        plate = Image.new("L", small.size, 0)
        getattr(ImageDraw.Draw(plate), shape)(box, fill=255, **more)
        if _area(ImageChops.multiply(plate, small)) >= 0.92 * _area(ImageChops.lighter(plate, small)):
            return True
    return False


def _plate(icon: Image.Image, alpha: Image.Image) -> RGB | None:
    """The colour of the plate the sign lies on, if there is one"""
    x0, y0, x1, y1 = alpha.getbbox()
    small = _small(alpha)
    if (x1 - x0) * (y1 - y0) < 0.25 * WORK * WORK or not small.getbbox() or not _like_a_plate(small):
        return None
    edge = ImageChops.subtract(small, _thinner(small, 3))
    if not _area(edge):
        return None
    seen = ImageStat.Stat(icon.convert("RGB").resize((SMALL, SMALL), Image.BILINEAR), edge)
    return None if sum(seen.stddev) / 3 > 40 else tuple(int(v) for v in seen.median)


def _one_ink(icon: Image.Image) -> bool:
    pixels = np.asarray(icon, dtype=np.uint8)
    colours = pixels[:, :, :3][pixels[:, :, 3] >= 64]
    if not len(colours):
        return False
    spread = colours.max(axis=1).astype(np.int16) - colours.min(axis=1).astype(np.int16)
    light = 0.2126 * colours[:, 0] + 0.7152 * colours[:, 1] + 0.0722 * colours[:, 2]
    return float(np.mean(spread)) < 12 and float(np.std(light)) < 18


def _families(colours: dict[int, RGB], counts: dict[int, int], total: int) -> dict[int, int]:
    """Colour -> the one it goes with: large ones that are near each other, and each small one with its nearest large one"""
    large = [i for i in colours if counts[i] >= 0.03 * total] or list(colours)
    parent = {i: i for i in colours}

    def top(i: int) -> int:
        while parent[i] != i:
            i = parent[i]
        return i

    for a in large:
        for b in large:
            if a < b and _apart(colours[a], colours[b]) < 36:
                parent[top(a)] = top(b)
    for i in colours:
        if i not in large:
            parent[i] = top(min(large, key=lambda each: _apart(colours[each], colours[i])))
    return {i: top(i) for i in colours}


def sign(icon: Image.Image, *, keep_plate: bool) -> Image.Image:
    """The sign alone, cut where its colours meet. `keep_plate`: a ring stays where the plate was"""
    if icon.size != (WORK, WORK):
        icon = icon.resize((WORK, WORK), Image.LANCZOS)
    there = icon.getchannel("A")
    most = there.getextrema()[1]
    if 0 < most < 200:
        there = there.point(lambda v: min(255, round(v * (255 / most))))
    alpha = _binary(there, 64)
    if not alpha.getbbox():
        return alpha
    plate = _plate(icon, alpha)
    if plate is None and _one_ink(icon):
        return alpha

    flat = Image.new("RGB", icon.size, plate or (0, 0, 0))
    flat.paste(icon.convert("RGB"), (0, 0), alpha)
    few = flat.quantize(colors=COLOURS, method=Image.Quantize.MEDIANCUT)
    indexes, palette = few.tobytes(), few.getpalette()
    counts = {index: count for count, index in few.getcolors()}
    colours = {i: tuple(palette[3 * i : 3 * i + 3]) for i in counts}
    signs = {i: colour for i, colour in colours.items() if not plate or _apart(colour, plate) >= 48}

    def where(value) -> Image.Image:
        return Image.frombytes("L", few.size, indexes.translate(bytes(value(i) for i in range(256))))

    mask = alpha
    if len(signs) < len(colours):
        mask = ImageChops.multiply(alpha, where(lambda i: 255 if i in signs or i not in colours else 0))
    if plate:
        mask = ImageChops.lighter(mask, _large(_holes(_small(alpha))))

    total = _area(alpha)
    family = _families(signs, counts, total)
    label = {**{i: i for i in colours}, **family}
    regions = where(lambda i: (label[i] * 23 + 7) % 256 if i in label else 0)
    borders = regions.filter(ImageFilter.FIND_EDGES).point(lambda v: 255 if v else 0).filter(ImageFilter.MaxFilter(GAP * 2 + 1))
    mask = ImageChops.subtract(mask, ImageChops.multiply(borders, _thinner(mask, GAP + 2)))

    drawn = sum(counts[i] for i in signs)
    for head in dict.fromkeys(family.values()):
        members = [i for i in signs if family[i] == head]
        area = sum(counts[i] for i in members)
        mean = [sum(signs[i][k] * counts[i] for i in members) / area for k in range(3)]
        if max(mean) - min(mean) < 40 and area > 0.40 * total and drawn - area > 0.03 * total:
            body = where(lambda i: 255 if i in members else 0)
            small = _small(body)
            filled = _large(ImageChops.lighter(small, _holes(small)))
            mask = ImageChops.lighter(ImageChops.subtract(mask, body), _outline(filled))

    if keep_plate and plate:
        mask = ImageChops.lighter(mask, _outline(alpha))
    return alpha if _area(mask) < 0.015 * total else mask


SIDE_FROM_CORNER_TO_CORNER = (
    ((-1, 0), (0, 0), (1, 0)),
    ((1, 0), (1, 1), (0, 1)),
    ((0, -1), (0, 1), (0, 0)),
    ((0, 1), (1, 0), (1, 1)),
)


def _loops(pixels: np.ndarray) -> list[list[Point]]:
    """The edges of all pixels with nothing beside them at (dy, dx), each from corner (x, y) to corner, joined to rings"""
    ahead: dict[tuple[int, int], list[tuple[int, int]]] = {}
    for (dy, dx), (ax, ay), (bx, by) in SIDE_FROM_CORNER_TO_CORNER:
        beside = np.roll(pixels, (-dy, -dx), axis=(0, 1))
        for y, x in np.argwhere(pixels & ~beside).tolist():
            ahead.setdefault((x + ax, y + ay), []).append((x + bx, y + by))
    loops = []
    while ahead:
        start = at = next(iter(ahead))
        loop = []
        while at in ahead:
            loop.append(at)
            onward = ahead[at].pop()
            if not ahead[at]:
                del ahead[at]
            at = onward
            if at == start:
                break
        loops.append(loop)
    return loops


def _corners(loop: list[Point]) -> list[Point]:
    around = zip(loop[-1:] + loop[:-1], loop, loop[1:] + loop[:1])
    return [(b[0] - 1.0, b[1] - 1.0) for a, b, c in around if (b[0] - a[0]) * (c[1] - b[1]) != (b[1] - a[1]) * (c[0] - b[0])]


def _rounded(loop: list[Point]) -> list[Point]:
    """Chaikin: each corner cut at a quarter of its sides"""
    return [
        (near * ax + (1 - near) * bx, near * ay + (1 - near) * by)
        for (ax, ay), (bx, by) in zip(loop, loop[1:] + loop[:1])
        for near in (0.75, 0.25)
    ]


def _fewer(points: list[Point], most: float) -> list[Point]:
    """Ramer-Douglas-Peucker: without the points that lie on the way"""
    if len(points) <= 3:
        return points
    (x0, y0), (x1, y1) = points[0], points[-1]
    dx, dy = x1 - x0, y1 - y0
    length = math.hypot(dx, dy)

    def off(i: int) -> float:
        x, y = points[i]
        return abs(dy * x - dx * y + x1 * y0 - y1 * x0) / length if length else math.hypot(x - x0, y - y0)

    far = max(range(1, len(points) - 1), key=off)
    if off(far) <= most:
        return [points[0], points[-1]]
    return _fewer(points[: far + 1], most)[:-1] + _fewer(points[far:], most)


def path(mask: Image.Image, canvas: float, fraction: float, grid: int) -> str:
    """The mask as `d` of a path, in the middle of the canvas and `fraction` of it large"""
    box = mask.getbbox()
    if not box:
        return ""
    small = np.asarray(squared(mask, box).resize((grid, grid), Image.BILINEAR), dtype=np.uint8) >= 120
    side = canvas * fraction
    margin, scale = (canvas - side) / 2, side / grid
    out = []
    for loop in _loops(np.pad(small, 1)):
        corners = _rounded(_corners(loop))
        line = _fewer(corners + corners[:1], 0.55)[:-1]
        if len(line) >= 3:
            out.append("M" + "L".join(f"{margin + x * scale:.2f},{margin + y * scale:.2f}" for x, y in line) + "Z")
    return "".join(out)


def _is_even(pixels: np.ndarray, axis: int, mean: float) -> bool:
    return float(np.mean(np.abs(pixels - np.flip(pixels, axis)))) / mean < LOPSIDED


def dots(mask: Image.Image, grid: int, least: int, *, middle: bool = False) -> tuple[int, list[tuple[int, int]]]:
    """Which places of the grid are lit. `middle`: a sign that is the same left and right gets an odd grid, for one dot in the middle"""
    box = mask.getbbox()
    if not box:
        return grid, []
    square = squared(mask, box)
    whole = np.asarray(square, dtype=np.float32)
    if _is_even(whole, 1, float(whole.mean()) or 1.0):
        least = max(least, 76)
        grid -= middle and grid % 2 == 0
    cover = np.asarray(square.resize((grid, grid), Image.BOX), dtype=np.float32)
    mean = float(cover.mean())
    for axis in (1, 0):
        if mean >= 1e-3 and _is_even(cover, axis, mean):
            cover = 0.5 * (cover + np.flip(cover, axis))
    return grid, [(x, y) for y, x in np.argwhere(cover >= least).tolist()]
