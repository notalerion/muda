# SPDX-License-Identifier: GPL-3.0-or-later
"""One icon in the look of a style: `draw(file, recipe)` gives the text of an SVG. The recipes: recipes/STYLE.json

  line       the sign in one ink and one stroke, on a round plate or bare
  dots       the sign as dots on a round plate
  grid       11 x 11 dots on whole pixels, for buttons, tray and menus
  greyscale  the drawing as it is, without colour
"""
from __future__ import annotations

import re
import xml.etree.ElementTree as ET
from pathlib import Path
from typing import Any
from xml.sax.saxutils import quoteattr

from PIL import Image

import shape
import svg

Recipe = dict[str, Any]
Marks = dict[str, list[tuple[int, int]]]

GRID = 11
CROSS = [(5, 5), (4, 5), (6, 5), (5, 4), (5, 6)]
PROBE = 128
NUMBER = r"[-+]?(?:\d+\.?\d*|\.\d+)"


def _sheet(recipe: Recipe, body: str) -> str:
    size = recipe["canvas"]
    plate = ""
    if "plate" in recipe:
        plate = f'<circle cx="{size / 2:.2f}" cy="{size / 2:.2f}" r="{recipe["plate"]:.2f}" fill="{recipe["tile"]}"/>'
    return f'<svg xmlns="{svg.NAMESPACE}" viewBox="0 0 {size} {size}" width="{size}" height="{size}">{plate}{body}</svg>\n'


def _is_dotware(raw: bytes) -> bool:
    return b'viewBox="0 0 22 22"' in raw and b"<circle" in raw


def _has_one_ink(raw: bytes) -> bool:
    """A drawing of lines or one colour, not a sign on a plate"""
    if b"<linearGradient" in raw or b"<radialGradient" in raw:
        return False
    text = raw.decode("utf-8", "ignore")
    body = re.sub(r"<style\b[^>]*>.*?</style>", "", text, flags=re.IGNORECASE | re.DOTALL)
    papirus_shadow = re.search(r"opacity\s*[:=]\s*[\"']?0?\.2\b", body) and 'width="64"' in text
    if papirus_shadow:
        return False
    if "stroke" in text and re.search(r'fill\s*[:=]\s*["\']?none\b', text, re.IGNORECASE):
        fills = re.findall(r'(?<!-)fill\s*[:=]\s*["\']?(#[0-9a-fA-F]{3,6}|rgb\([^)]+\))', body)
        if len({svg.colour_of(fill) for fill in fills} - {None}) <= 1:
            return True
    return len(svg.colours_in(body)) <= 1


def _view(root: ET.Element) -> tuple[float, float, float, float]:
    box = [float(n) for n in re.findall(NUMBER, root.get("viewBox") or root.get("viewbox") or "")]
    if len(box) == 4 and box[2] > 0 and box[3] > 0:
        return tuple(box)
    sides = [re.search(NUMBER, root.get(name) or "") for name in ("width", "height")]
    return 0.0, 0.0, *(float(side[0]) if side else 48.0 for side in sides)


def _seen(root: ET.Element) -> tuple[float, float, float]:
    """Middle and larger side of what is really drawn, strokes and transforms too, in the measure of the drawing"""
    x, y, width, height = _view(root)
    unit = max(width, height) / PROBE
    alpha = svg.render(root, PROBE).getchannel("A").point(lambda v: 255 if v >= 16 else 0)
    x0, y0, x1, y1 = alpha.getbbox() or (0, 0, 0, 0)
    if x1 == x0:
        return x + width / 2, y + height / 2, max(width, height)
    left, top = x - (PROBE * unit - width) / 2, y - (PROBE * unit - height) / 2
    return left + unit * (x0 + x1) / 2, top + unit * (y0 + y1) / 2, unit * max(x1 - x0, y1 - y0)


def _lines(root: ET.Element, recipe: Recipe, urgent: bool) -> str:
    x, y, side = _seen(root)
    goal = recipe["canvas"] * recipe["fraction"]
    scale = goal / side
    text = ET.tostring(root, encoding="unicode")
    width = re.search(r"stroke-width\s*[:=]\s*[\"']?([0-9.]+)", text)
    thicker = recipe["stroke"] / scale - float(width[1]) if width else 0
    if thicker > 0.25:
        scale = goal / (side + thicker)
    stroke = f"{recipe['stroke'] / scale:.2f}"

    def paint(value: str) -> str:
        if value.strip().lower() in ("none", "transparent"):
            return value
        colour = svg.colour_of(value)
        return recipe["urgent"] if urgent and colour and svg.is_red(colour) else recipe["ink"]

    for child in root:
        svg.repaint(child, paint, stroke, faint="0.65")

    middle = f"{recipe['canvas'] / 2:.2f}"
    look = {
        "transform": f"translate({middle} {middle}) scale({scale:.5f}) translate({-x:.2f} {-y:.2f})",
        "fill": "none" if (root.get("fill") or "").strip().lower() == "none" else recipe["ink"],
        "stroke": recipe["ink"] if (root.get("stroke") or "none").strip().lower() != "none" else None,
        "stroke-width": stroke if root.get("stroke-width") else None,
        "stroke-linecap": root.get("stroke-linecap"),
        "stroke-linejoin": root.get("stroke-linejoin"),
    }
    inside = "".join(ET.tostring(child, encoding="unicode").replace(f' xmlns="{svg.NAMESPACE}"', "") for child in root)
    return _sheet(recipe, f"<g {' '.join(f'{key}={quoteattr(value)}' for key, value in look.items() if value)}>{inside}</g>")


def _greyscale(root: ET.Element, lift: float) -> str:
    def paint(value: str) -> str:
        colour = svg.colour_of(value)
        return svg.grey_of(colour, lift) if colour else value

    svg.repaint(root, paint)
    return ET.tostring(root, encoding="unicode") + "\n"


def _dots(mask: Image.Image, recipe: Recipe) -> str:
    grid, lit = shape.dots(mask, recipe["grid"], recipe["least"], middle=True)
    side = recipe["canvas"] * recipe["fraction"]
    pitch, margin = side / grid, (recipe["canvas"] - side) / 2
    circles = (
        f'<circle cx="{margin + (x + 0.5) * pitch:.2f}" cy="{margin + (y + 0.5) * pitch:.2f}" r="{recipe["radius"] * pitch:.2f}"/>'
        for x, y in lit
    )
    return _sheet(recipe, f'<g fill="{recipe["ink"]}">{"".join(circles)}</g>')


def _marks_of_dotware(root: ET.Element, red_as: str) -> Marks:
    marks: Marks = {"ink": [], "muted": [], "urgent": []}

    def place(at: str) -> int:
        return max(0, min(GRID - 1, round((float(at) - 1) / 2)))

    def walk(element: ET.Element, fill: str, opacity: str, kind: str) -> None:
        fill = element.get("fill") or fill
        opacity = element.get("opacity") or element.get("fill-opacity") or opacity
        kind = element.get("class") or kind
        if svg.tag_of(element.tag) == "circle":
            colour = svg.colour_of(fill)
            red = "Highlight" in kind or (colour and svg.is_red(colour))
            name = "muted" if float(opacity) < 0.55 else red_as if red else "ink"
            marks[name].append((place(element.attrib["cx"]), place(element.attrib["cy"])))
        for child in element:
            walk(child, fill, opacity, kind)

    walk(root, "", "1", "")
    return marks


def _marks_of_picture(art: ET.Element | Image.Image, recipe: Recipe, red_as: str) -> Marks:
    image = svg.picture(art, PROBE)
    mask = shape.sign(image, keep_plate=True)
    lit = shape.dots(mask, GRID, recipe["least"])[1]
    if not lit:
        return {"ink": CROSS}
    colours = svg.squared(image.resize(mask.size, Image.LANCZOS), mask.getbbox()).resize((GRID, GRID), Image.BOX)

    marks: Marks = {"ink": [], "urgent": []}
    for place in lit:
        *colour, alpha = colours.getpixel(place)
        marks[red_as if alpha > 80 and svg.is_red(colour) else "ink"].append(place)
    return marks


def _grid(marks: Marks, recipe: Recipe) -> str:
    size = recipe["canvas"]
    pitch = (size - 1) // (GRID - 1)
    margin = (size - pitch * (GRID - 1)) // 2

    def circles(places: list[tuple[int, int]]) -> str:
        return "".join(f'<circle cx="{x * pitch + margin}" cy="{y * pitch + margin}" r="{recipe["radius"]:.2f}"/>' for x, y in places)

    return _sheet(recipe, "".join(f'<g fill="{recipe[name]}">{circles(places)}</g>' for name, places in marks.items() if places))


def draw(source: Path, recipe: Recipe, *, urgent: bool = False) -> str:
    """`urgent`: what is red in the icon may stay red"""
    raw = source.read_bytes()
    art = svg.read(source.name, raw)
    drawing = isinstance(art, ET.Element)
    look, bare = recipe["look"], "plate" not in recipe
    if look == "greyscale" and drawing:
        return _greyscale(art, recipe["lift"])
    if look == "grid":
        red_as = "urgent" if urgent else "ink"
        marks = _marks_of_dotware(art, red_as) if drawing and _is_dotware(raw) else _marks_of_picture(art, recipe, red_as)
        return _grid(marks, recipe)
    if look == "line" and drawing and _has_one_ink(raw) and not (bare and _is_dotware(raw)):
        return _lines(art, recipe, urgent)
    mask = shape.sign(svg.picture(art, shape.WORK), keep_plate=bare)
    if look == "dots":
        return _dots(mask, recipe)
    outline = shape.path(mask, recipe["canvas"], recipe["fraction"], recipe["trace"])
    return _sheet(recipe, f'<path fill="{recipe["ink"]}" fill-rule="evenodd" d="{outline}"/>')


def stand_in(recipe: Recipe) -> str:
    """For an icon that cannot be read"""
    if recipe["look"] == "grid":
        return _grid({"ink": CROSS}, recipe)
    size = recipe["canvas"]
    corner, side = size * 0.28, size * 0.44
    return _sheet(recipe, (
        f'<rect x="{corner:.2f}" y="{corner:.2f}" width="{side:.2f}" height="{side:.2f}" rx="{size / 16:.2f}" '
        f'fill="none" stroke="{recipe["ink"]}" stroke-width="{size / 24:.2f}"/>'
    ))

