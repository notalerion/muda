# SPDX-License-Identifier: GPL-3.0-or-later
# From: modules/icons/filter.py, which held cleaning, tracing and drawing in one
"""Pictures of programs come from outside: cleaned first, then drawn by rsvg-convert within limits. And their colours."""
from __future__ import annotations

import base64
import functools
import io
import re
import subprocess
import tempfile
import xml.etree.ElementTree as ET
from collections.abc import Callable
from pathlib import Path

from PIL import Image, ImageColor

RGB = tuple[int, int, int]

NAMESPACE = "http://www.w3.org/2000/svg"
ET.register_namespace("", NAMESPACE)
ET.register_namespace("xlink", "http://www.w3.org/1999/xlink")

MOST_BYTES = 2 * 1024 * 1024
MOST_ELEMENTS = 15000
MOST_DEPTH = 64
SECONDS = 3
LIMITS = ["prlimit", f"--as={512 << 20}", f"--cpu={SECONDS}", f"--fsize={16 << 20}"]
ONE_THREAD_TO_FIT_THE_LIMITS = {"RAYON_NUM_THREADS": "1"}
Image.MAX_IMAGE_PIXELS = 4096 * 4096

FORBIDDEN = {
    "script", "foreignobject", "image", "iframe", "object", "embed", "audio", "video",
    "animate", "set", "animatetransform", "animatemotion", "handler",
}
DECLARES = re.compile(r"<!\s*(?:DOCTYPE|ENTITY)\b", re.IGNORECASE)
IMPORTS = re.compile(r"@import\b[^;]*;?", re.IGNORECASE)
REFERENCE = re.compile(r"url\(\s*(['\"]?)([^)'\"]+)\1\s*\)", re.IGNORECASE)
HEX = re.compile(r"#(?:[0-9a-f]{8}|[0-9a-f]{6}|[0-9a-f]{3})\b", re.IGNORECASE)
RGB_CALL = re.compile(r"rgba?\(\s*(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})(?:\s*,\s*[0-9.]+)?\s*\)", re.IGNORECASE)
PNG_INSIDE = re.compile(rb'href="data:image/png;base64,([A-Za-z0-9+/=\s]+)"')
SHAPE = re.compile(rb"<(?:\w+:)?(?:path|rect|circle|ellipse|polygon|polyline|line|text)[\s>]")
PAINTED = ("fill", "stroke", "stop-color", "color")


class UnsafeSvgError(ValueError):
    pass


def tag_of(name: str) -> str:
    return name.rpartition("}")[2].lower()


def _only_inside(css: str) -> str:
    return REFERENCE.sub(lambda m: m[0] if m[2].strip().startswith("#") else "none", IMPORTS.sub("", css))


def clean(raw: bytes) -> ET.Element:
    """The drawing without scripts, pictures and anything that leads out of the file"""
    if len(raw) > MOST_BYTES:
        raise UnsafeSvgError(f"SVG exceeds size limit ({len(raw)} > {MOST_BYTES} bytes)")
    try:
        text = raw.decode("utf-8").removeprefix("\ufeff")
    except UnicodeDecodeError as error:
        raise UnsafeSvgError(f"SVG is not valid UTF-8: {error}") from error
    if "\0" in text or DECLARES.search(text):
        raise UnsafeSvgError("SVG contains NUL or a forbidden DOCTYPE/ENTITY declaration")
    try:
        root = ET.fromstring(text)
    except ET.ParseError as error:
        raise UnsafeSvgError(f"Malformed SVG XML: {error}") from error
    if tag_of(root.tag) != "svg":
        raise UnsafeSvgError(f"Root element is not <svg>: {root.tag!r}")

    count = 0
    waiting = [(root, 1)]
    while waiting:
        element, depth = waiting.pop()
        count += 1
        if depth > MOST_DEPTH:
            raise UnsafeSvgError(f"SVG exceeds max nesting depth ({MOST_DEPTH})")
        if count > MOST_ELEMENTS:
            raise UnsafeSvgError(f"SVG exceeds max element count ({MOST_ELEMENTS})")
        for key, value in list(element.attrib.items()):
            name = tag_of(key)
            if name.startswith("on") or (name == "href" and not value.strip().startswith("#")):
                del element.attrib[key]
            elif name == "style" or "url(" in value.lower():
                element.attrib[key] = _only_inside(value)
        if tag_of(element.tag) == "style" and element.text:
            element.text = _only_inside(element.text)
        for child in list(element):
            if tag_of(child.tag) in FORBIDDEN:
                element.remove(child)
            else:
                waiting.append((child, depth + 1))
    return root


@functools.cache
def empty_folder() -> tempfile.TemporaryDirectory[str]:
    """Where rsvg-convert stands. Asked for before the workers are made, so that there is one and it goes at the end"""
    return tempfile.TemporaryDirectory(prefix="muda-svg-jail-")


def _in_square(picture: Image.Image, side: int) -> Image.Image:
    square = Image.new(picture.mode, (side, side))
    square.paste(picture, ((side - picture.width) // 2, (side - picture.height) // 2))
    return square


def squared(picture: Image.Image, box: tuple[int, int, int, int]) -> Image.Image:
    cut = picture.crop(box)
    return _in_square(cut, max(cut.size))


def render(drawing: ET.Element | bytes, size: int) -> Image.Image:
    data = drawing if isinstance(drawing, bytes) else ET.tostring(drawing, encoding="utf-8", xml_declaration=False)
    try:
        done = subprocess.run(
            [*LIMITS, "rsvg-convert", "-w", str(size), "-h", str(size), "--keep-aspect-ratio"],
            input=data, capture_output=True, timeout=SECONDS, cwd=empty_folder().name,
            env={"LC_ALL": "C.UTF-8", "PATH": "/usr/bin:/bin", **ONE_THREAD_TO_FIT_THE_LIMITS},
        )
    except subprocess.TimeoutExpired as error:
        raise UnsafeSvgError(f"SVG render timed out after {SECONDS}s") from error
    if done.returncode or not done.stdout:
        raise UnsafeSvgError(f"rsvg-convert failed ({done.returncode}): {done.stderr.decode('utf-8', 'replace').strip()[:200]}")
    return _in_square(Image.open(io.BytesIO(done.stdout), formats=["PNG"]).convert("RGBA"), size)


def read(name: str, raw: bytes) -> ET.Element | Image.Image:
    """A drawing, or the pixels of a PNG; some programs ship a PNG wrapped in an SVG"""
    if name.lower().endswith(".svg"):
        wrapped = PNG_INSIDE.findall(raw) if len(raw) <= MOST_BYTES else []
        if len(wrapped) != 1 or SHAPE.search(raw):
            return clean(raw)
        raw = base64.b64decode(wrapped[0])
    try:
        return Image.open(io.BytesIO(raw), formats=["PNG"]).convert("RGBA")
    except Exception as error:
        raise UnsafeSvgError(f"Unsupported or invalid PNG icon {name}: {error}") from error


def picture(art: ET.Element | Image.Image, size: int) -> Image.Image:
    if not isinstance(art, Image.Image):
        return render(art, size)
    scale = size / max(art.size)
    return _in_square(art.resize([max(1, round(side * scale)) for side in art.size], Image.LANCZOS), size)


def colour_of(text: str) -> RGB | None:
    text = text.strip().lower()
    call = RGB_CALL.fullmatch(text)
    if call:
        return tuple(min(255, int(part)) for part in call.groups())
    text = ImageColor.colormap.get(text, text)
    if not HEX.fullmatch(text):
        return None
    digits = text[1:] if len(text) > 4 else "".join(2 * digit for digit in text[1:])
    return tuple(int(digits[at : at + 2], 16) for at in (0, 2, 4))


def colours_in(text: str) -> set[RGB]:
    return {colour_of(found[0]) for pattern in (HEX, RGB_CALL) for found in pattern.finditer(text)}


def is_red(colour: RGB) -> bool:
    r, g, b = colour
    return r >= 170 and r - max(g, b) >= 65 and b < 110


def grey_of(colour: RGB, lift: float) -> str:
    r, g, b = colour
    light = round(0.2126 * r + 0.7152 * g + 0.0722 * b)
    return "#" + 3 * f"{round(light + (255 - light) * lift):02x}"


def repaint(element: ET.Element, paint: Callable[[str], str], stroke: str | None = None, *, faint: str | None = None) -> None:
    """Every colour through `paint`; one width for all strokes; `faint` for what is less than half there"""

    def declaration(text: str) -> str | None:
        key, colon, value = (part.strip() for part in text.partition(":"))
        name = key.lower()
        if not colon:
            return None
        if name in PAINTED:
            value = paint(value)
        elif name == "stroke-width" and stroke:
            value = stroke
        elif name == "opacity" and faint and re.fullmatch(r"\d*\.?\d+", value) and float(value) < 0.55:
            value = faint
        return f"{key}:{value}"

    def declarations(text: str) -> str:
        return ";".join(filter(None, map(declaration, text.split(";"))))

    for each in element.iter():
        if tag_of(each.tag) == "style" and each.text:
            each.text = re.sub(r"\{([^{}]*)\}", lambda m: "{" + declarations(m[1]) + "}", each.text)
        for name in PAINTED:
            if name in each.attrib:
                each.attrib[name] = paint(each.attrib[name])
        if stroke and "stroke-width" in each.attrib:
            each.attrib["stroke-width"] = stroke
        if "style" in each.attrib:
            each.attrib["style"] = declarations(each.attrib["style"])
