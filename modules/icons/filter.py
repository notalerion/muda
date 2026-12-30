#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Data-driven SVG icon filter engine for muda (Nothing style and extensible recipes).

Turns any SVG or PNG icon into a style-compliant, content-addressed SVG:
  - `line`: normalized monochrome symbol on the circle tile (exact optical size,
    uniform stroke weight, brand-preserving).
  - `dots`: dot-matrix SVG on a whole-pixel grid (24+ px; falls back to `line`
    below 24 px), preserving bilateral symmetry and odd single-dot strokes.
  - `system-dots` / `system-line`: bare whole-pixel system icons (11x11 at 24/32 px,
    crisp line at 16 px) with `#d71921` permitted only for live/urgent marks.
  - `greyscale`: pure vector perceptual greyscale for folders and mimetypes.

Plate-separation and stencil extraction for coloured icons is adapted from
monotile (https://github.com/TheKimi7/monotile, GPL-3.0-or-later).
Untrusted SVGs are sanitized statically and rendered inside bounded resource limits.
"""

from __future__ import annotations

import atexit
import base64
import hashlib
import io
import json
import math
import os
import re
import resource
import shutil
import subprocess
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageStat

from algo import ALGO_VERSION  # noqa: E402

MAX_SVG_BYTES = 2 * 1024 * 1024  # 2 MiB
MAX_XML_ELEMENTS = 15000
MAX_XML_DEPTH = 64
RENDER_TIMEOUT_S = 3.0
RENDER_MEM_BYTES = 512 * 1024 * 1024
RENDER_CPU_S = 3
RENDER_FSIZE_BYTES = 16 * 1024 * 1024

Image.MAX_IMAGE_PIXELS = 4096 * 4096

RECIPES_DIR = Path(__file__).resolve().parent / "recipes"
SVG_NS = "http://www.w3.org/2000/svg"
XLINK_NS = "http://www.w3.org/1999/xlink"

FORBIDDEN_TAGS = {
    "script", "foreignobject", "image", "iframe", "object", "embed",
    "audio", "video", "animate", "set", "animatetransform", "animatemotion",
    "handler",
}

# Standard CSS/SVG named colours used in icon packs
NAMED_COLORS: dict[str, tuple[int, int, int]] = {
    "black": (0, 0, 0),
    "white": (255, 255, 255),
    "red": (255, 0, 0),
    "lime": (0, 255, 0),
    "blue": (0, 0, 255),
    "yellow": (255, 255, 0),
    "cyan": (0, 255, 255),
    "aqua": (0, 255, 255),
    "magenta": (255, 0, 255),
    "fuchsia": (255, 0, 255),
    "silver": (192, 192, 192),
    "gray": (128, 128, 128),
    "grey": (128, 128, 128),
    "maroon": (128, 0, 0),
    "olive": (128, 128, 0),
    "green": (0, 128, 0),
    "purple": (128, 0, 128),
    "teal": (0, 128, 128),
    "navy": (0, 0, 128),
    "orange": (255, 165, 0),
    "darkgray": (169, 169, 169),
    "darkgrey": (169, 169, 169),
    "lightgray": (211, 211, 211),
    "lightgrey": (211, 211, 211),
    "dimgray": (105, 105, 105),
    "dimgrey": (105, 105, 105),
    "whitesmoke": (245, 245, 245),
    "gainsboro": (220, 220, 220),
    "snow": (255, 250, 250),
    "crimson": (220, 20, 60),
    "tomato": (255, 99, 71),
    "coral": (255, 127, 80),
    "orangered": (255, 69, 0),
    "gold": (255, 215, 0),
    "skyblue": (135, 206, 235),
    "steelblue": (70, 130, 180),
    "royalblue": (65, 105, 225),
    "dodgerblue": (30, 144, 255),
    "slategray": (112, 128, 144),
    "slategrey": (112, 128, 144),
    "brown": (165, 42, 42),
    "pink": (255, 192, 203),
    "violet": (238, 130, 238),
    "indigo": (75, 0, 130),
}

# Icon names where Nothing red #d71921 is permitted for one live/urgent mark
URGENT_NAME_RE = re.compile(
    r"(?:"
    r"muted|mute|silent|disabled|offline|disconnected|unavailable|missing|"
    r"error|danger|warning|critical|alert|caution|urgent|important|"
    r"battery-(?:000|010|020|empty|caution|low)|"
    r"battery-.*charging|"
    r"notification-active|notifications-new|mail-unread|mail-mark-important|"
    r"media-record|record|call-stop|process-stop|security-low|software-update-urgent|"
    r"network-.*limited|dialog-error|dialog-warning|dialog-cancel|"
    r"appointment-missed|task-due|task-past-due|user-busy|changes-prevent|"
    r"window-close|application-exit|system-shutdown"
    r")",
    re.IGNORECASE,
)

HEX_COLOR_RE = re.compile(r"#([0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})\b")
RGB_COLOR_RE = re.compile(
    r"rgba?\(\s*(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})(?:\s*,\s*([0-9.]+))?\s*\)",
    re.IGNORECASE,
)
URL_REF_RE = re.compile(r"url\(\s*(['\"]?)([^)'\"]+)\1\s*\)", re.IGNORECASE)
DOCTYPE_ENTITY_RE = re.compile(r"<!\s*(?:DOCTYPE|ENTITY)\b", re.IGNORECASE)

_EMPTY_CWD: str | None = None


class UnsafeSvgError(ValueError):
    """Raised when an untrusted SVG violates size, XML, or safety limits."""


def _cleanup_empty_cwd() -> None:
    global _EMPTY_CWD
    if _EMPTY_CWD and os.path.isdir(_EMPTY_CWD):
        shutil.rmtree(_EMPTY_CWD, ignore_errors=True)
    _EMPTY_CWD = None


atexit.register(_cleanup_empty_cwd)


def _empty_cwd() -> str:
    global _EMPTY_CWD
    if _EMPTY_CWD is None or not os.path.isdir(_EMPTY_CWD):
        _EMPTY_CWD = tempfile.mkdtemp(prefix="muda-svg-jail-")
    return _EMPTY_CWD


def is_urgent_icon_name(name: str) -> bool:
    return bool(URGENT_NAME_RE.search(name or ""))


def load_recipe(name_or_path: str | Path, recipes_dir: Path = RECIPES_DIR) -> dict[str, Any]:
    p = Path(name_or_path)
    if p.suffix == ".json" and p.is_file():
        return json.loads(p.read_text(encoding="utf-8"))
    cand = recipes_dir / f"{name_or_path}.json"
    if not cand.is_file():
        raise FileNotFoundError(f"Unknown icon recipe: {name_or_path!r} ({cand})")
    return json.loads(cand.read_text(encoding="utf-8"))


# ------------------------------------------------------------------ colour helpers

def parse_color(val: str) -> tuple[int, int, int] | None:
    s = (val or "").strip().lower()
    if not s or s in ("none", "transparent", "currentcolor", "inherit", "initial"):
        return None
    if s.startswith("url("):
        return None
    if s.startswith("#"):
        h = s[1:]
        if len(h) == 3 and all(c in "0123456789abcdef" for c in h):
            return (int(h[0] * 2, 16), int(h[1] * 2, 16), int(h[2] * 2, 16))
        if len(h) in (6, 8) and all(c in "0123456789abcdef" for c in h):
            return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16))
        return None
    m = RGB_COLOR_RE.fullmatch(s)
    if m:
        return (
            min(255, int(m.group(1))),
            min(255, int(m.group(2))),
            min(255, int(m.group(3))),
        )
    return NAMED_COLORS.get(s)


def rgb_to_hex(r: int, g: int, b: int) -> str:
    return f"#{r:02x}{g:02x}{b:02x}"


def to_greyscale_hex(r: int, g: int, b: int, *, light_lift: float = 0.0) -> str:
    y = int(round(0.2126 * r + 0.7152 * g + 0.0722 * b))
    if light_lift:
        y = int(round(y + (255 - y) * light_lift)) if light_lift > 0 else int(round(y * (1.0 + light_lift)))
    y = max(0, min(255, y))
    return rgb_to_hex(y, y, y)


def is_urgent_rgb(r: int, g: int, b: int) -> bool:
    """Detect red/orange urgent marks in upstream icons (e.g. dotware #e0232e, #f3531a)."""
    return r >= 170 and (r - max(g, b)) >= 65 and b < 110


def validate_svg_palette(svg_text: str, *, allow_urgent: bool = False) -> list[str]:
    """Return any colours in svg_text that violate docs/ICONS.md palette rules."""
    bad: list[str] = []
    allowed_red = (0xD7, 0x19, 0x21)

    def check(raw: str, rgb: tuple[int, int, int]) -> None:
        r, g, b = rgb
        if r == g == b:
            return
        if allow_urgent and (r, g, b) == allowed_red:
            return
        bad.append(raw)

    for m in HEX_COLOR_RE.finditer(svg_text):
        raw = m.group(0)
        rgb = parse_color(raw)
        if rgb is not None:
            check(raw, rgb)
    for m in RGB_COLOR_RE.finditer(svg_text):
        raw = m.group(0)
        rgb = parse_color(raw)
        if rgb is not None:
            check(raw, rgb)
    # Also check named colours inside fill=, stroke=, stop-color=, color:
    for m in re.finditer(r'(?:fill|stroke|stop-color|color)\s*[:=]\s*["\']?([a-zA-Z]+)', svg_text):
        word = m.group(1).lower()
        if word in NAMED_COLORS:
            check(word, NAMED_COLORS[word])
    return bad


# ------------------------------------------------------------------ untrusted SVG sanitizer & renderer

def _local_tag(tag: str) -> str:
    if "}" in tag:
        return tag.rsplit("}", 1)[1].lower()
    return tag.lower()


def _sanitize_css(css: str) -> str:
    # Remove @import rules and any external url(...)
    css = re.sub(r"@import\b[^;]*;?", "", css, flags=re.IGNORECASE)

    def _clean_url(m: re.Match[str]) -> str:
        target = m.group(2).strip()
        return m.group(0) if target.startswith("#") else "none"

    return URL_REF_RE.sub(_clean_url, css)


def sanitize_svg_bytes(raw: bytes, *, max_bytes: int = MAX_SVG_BYTES) -> bytes:
    """Validate and sanitize untrusted SVG bytes before rendering or embedding.

    Strict UTF-8 only (blocks UTF-16/UTF-32 DOCTYPE smuggling), iterative traversal
    with explicit depth limit (blocks deep-nesting RecursionError), and strips
    scripts, raster images, event handlers, and external references.
    """
    if len(raw) > max_bytes:
        raise UnsafeSvgError(f"SVG exceeds size limit ({len(raw)} > {max_bytes} bytes)")
    # Reject UTF-16/UTF-32 BOMs and embedded NUL bytes before decoding
    if raw.startswith((b"\xff\xfe", b"\xfe\xff", b"\x00\x00\xfe\xff", b"\xff\xfe\x00\x00")) or b"\x00" in raw:
        raise UnsafeSvgError("SVG must be UTF-8 encoded (non-UTF-8/UTF-16 rejected)")
    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError as exc:
        raise UnsafeSvgError(f"SVG is not valid UTF-8: {exc}") from exc
    if text.startswith("\ufeff"):
        text = text[1:]
    if DOCTYPE_ENTITY_RE.search(text):
        raise UnsafeSvgError("SVG contains forbidden DOCTYPE/ENTITY declaration")
    try:
        root = ET.fromstring(text.encode("utf-8"))
    except ET.ParseError as exc:
        raise UnsafeSvgError(f"Malformed SVG XML: {exc}") from exc

    if _local_tag(root.tag) != "svg":
        raise UnsafeSvgError(f"Root element is not <svg>: {root.tag!r}")

    count = 0
    stack: list[tuple[ET.Element, int]] = [(root, 1)]
    while stack:
        elem, depth = stack.pop()
        if depth > MAX_XML_DEPTH:
            raise UnsafeSvgError(f"SVG exceeds max nesting depth ({MAX_XML_DEPTH})")
        count += 1
        if count > MAX_XML_ELEMENTS:
            raise UnsafeSvgError(f"SVG exceeds max element count ({MAX_XML_ELEMENTS})")

        # Clean attributes
        for attr in list(elem.attrib):
            lname = _local_tag(attr)
            val = elem.attrib[attr]
            if lname.startswith("on"):
                del elem.attrib[attr]
                continue
            if lname == "href":
                if not val.strip().startswith("#"):
                    del elem.attrib[attr]
                    continue
            if lname == "style":
                elem.attrib[attr] = _sanitize_css(val)
            elif "url(" in val.lower():
                elem.attrib[attr] = _sanitize_css(val)

        if _local_tag(elem.tag) == "style" and elem.text:
            elem.text = _sanitize_css(elem.text)

        # Remove forbidden children and push remaining onto stack
        for child in list(elem):
            if _local_tag(child.tag) in FORBIDDEN_TAGS:
                elem.remove(child)
            else:
                stack.append((child, depth + 1))

    ET.register_namespace("", SVG_NS)
    ET.register_namespace("xlink", XLINK_NS)
    return ET.tostring(root, encoding="utf-8", xml_declaration=False)


def _apply_rlimits() -> None:
    try:
        resource.setrlimit(resource.RLIMIT_AS, (RENDER_MEM_BYTES, RENDER_MEM_BYTES))
    except (OSError, ValueError):
        pass
    try:
        resource.setrlimit(resource.RLIMIT_CPU, (RENDER_CPU_S, RENDER_CPU_S))
    except (OSError, ValueError):
        pass
    try:
        resource.setrlimit(resource.RLIMIT_FSIZE, (RENDER_FSIZE_BYTES, RENDER_FSIZE_BYTES))
    except (OSError, ValueError):
        pass


def safe_render_svg_bytes(svg_bytes: bytes, size: int, *, sanitize: bool = True) -> Image.Image:
    """Render SVG bytes to a size x size RGBA Pillow image in a bounded subprocess."""
    clean = sanitize_svg_bytes(svg_bytes) if sanitize else svg_bytes
    cmd = ["rsvg-convert", "-w", str(size), "-h", str(size), "--keep-aspect-ratio"]
    env = {"LC_ALL": "C.UTF-8", "LANG": "C.UTF-8", "PATH": "/usr/bin:/bin"}
    try:
        proc = subprocess.run(
            cmd,
            input=clean,
            capture_output=True,
            timeout=RENDER_TIMEOUT_S,
            cwd=_empty_cwd(),
            env={**env, "RAYON_NUM_THREADS": "1"},  # one thread per core does not fit in the limits
            preexec_fn=_apply_rlimits,
            check=False,
        )
    except subprocess.TimeoutExpired as exc:
        raise UnsafeSvgError(f"SVG render timed out after {RENDER_TIMEOUT_S}s") from exc
    if proc.returncode != 0 or not proc.stdout:
        err = (proc.stderr or b"").decode("utf-8", "replace").strip()[:200]
        raise UnsafeSvgError(f"rsvg-convert failed (rc={proc.returncode}): {err}")
    im = Image.open(io.BytesIO(proc.stdout), formats=["PNG"]).convert("RGBA")
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    canvas.paste(im, ((size - im.width) // 2, (size - im.height) // 2))
    return canvas


PNG_IN_SVG_RE = re.compile(rb'href="data:image/png;base64,([A-Za-z0-9+/=\s]+)"')
VECTOR_SHAPE_RE = re.compile(rb"<(?:\w+:)?(?:path|rect|circle|ellipse|polygon|polyline|line|text)[\s>]")


def wrapped_png(raw: bytes) -> bytes | None:
    """Some programs ship a PNG wrapped in an SVG. Sanitizing would take it out and leave nothing."""
    found = PNG_IN_SVG_RE.findall(raw) if len(raw) <= MAX_SVG_BYTES else []
    return base64.b64decode(found[0]) if len(found) == 1 and not VECTOR_SHAPE_RE.search(raw) else None


def safe_render_icon(path: Path, size: int, *, sanitize: bool = True) -> Image.Image:
    """Render any icon file (SVG or PNG only) safely into a square RGBA image."""
    suffix = path.suffix.lower()
    source: Path | io.BytesIO = path
    if suffix == ".svg":
        raw = path.read_bytes()
        wrapped = wrapped_png(raw) if sanitize else None
        if wrapped is None:
            return safe_render_svg_bytes(raw, size, sanitize=sanitize)
        source = io.BytesIO(wrapped)
    try:
        im = Image.open(source, formats=["PNG"]).convert("RGBA")
    except Exception as exc:
        raise UnsafeSvgError(f"Unsupported or invalid PNG icon {path.name}: {exc}") from exc
    scale = size / float(max(im.size) or 1)
    nw = max(1, round(im.width * scale))
    nh = max(1, round(im.height * scale))
    im = im.resize((nw, nh), Image.LANCZOS)
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    canvas.paste(im, ((size - im.width) // 2, (size - im.height) // 2))
    return canvas


# ------------------------------------------------------------------ monotile plate/stencil extraction
# Adapted from upstream/pieces/monotile/monotile/poster.py (GPL-3.0-or-later)

WORK = 256
STAT = 96


def _bin(mask: Image.Image, t: int = 128) -> Image.Image:
    return mask.point(lambda v: 255 if v >= t else 0)


def _erode(mask: Image.Image, px: int) -> Image.Image:
    for _ in range(px):
        mask = mask.filter(ImageFilter.MinFilter(3))
    return mask


def _area(mask: Image.Image) -> int:
    return mask.histogram()[255]


def _lum(c: tuple[int, int, int]) -> float:
    return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]


def _dist(a: tuple[int, int, int], b: tuple[int, int, int]) -> int:
    return max(abs(a[0] - b[0]), abs(a[1] - b[1]), abs(a[2] - b[2]))


def _shape_fit(small_a: Image.Image) -> float:
    box = small_a.getbbox()
    if not box:
        return 0.0
    best = 0.0
    x0, y0, x1, y1 = box[0], box[1], box[2] - 1, box[3] - 1
    for kind in ("ellipse", "round", "rect"):
        ref = Image.new("L", small_a.size, 0)
        d = ImageDraw.Draw(ref)
        if kind == "ellipse":
            d.ellipse((x0, y0, x1, y1), fill=255)
        elif kind == "round":
            d.rounded_rectangle((x0, y0, x1, y1), radius=round(min(x1 - x0, y1 - y0) * 0.22), fill=255)
        else:
            d.rectangle((x0, y0, x1, y1), fill=255)
        inter = _area(ImageChops.multiply(ref, small_a))
        union = _area(ImageChops.lighter(ref, small_a))
        best = max(best, inter / float(union or 1))
    return best


def _holes(alpha_small: Image.Image) -> Image.Image:
    w, h = alpha_small.size
    pad = Image.new("L", (w + 2, h + 2), 0)
    pad.paste(alpha_small, (1, 1))
    ImageDraw.floodfill(pad, (0, 0), 128)
    return pad.crop((1, 1, w + 1, h + 1)).point(lambda v: 255 if v == 0 else 0)


def _detect_plate(icon: Image.Image, alpha: Image.Image) -> tuple[int, int, int] | None:
    box = alpha.getbbox()
    if not box:
        return None
    w, h = icon.size
    small_a = _bin(alpha.resize((STAT, STAT), Image.BILINEAR))
    if (box[2] - box[0]) * (box[3] - box[1]) < 0.25 * w * h or _shape_fit(small_a) < 0.92:
        return None
    band = ImageChops.subtract(small_a, _erode(small_a, 3))
    if not _area(band):
        return None
    st = ImageStat.Stat(icon.convert("RGB").resize((STAT, STAT), Image.BILINEAR), band)
    if sum(st.stddev) / 3.0 > 40:
        return None
    return tuple(int(v) for v in st.median)


def extract_stencil_mask(icon: Image.Image, *, native: bool = False) -> Image.Image:
    """Separate symbol from a coloured background plate and return a crisp binary L mask."""
    if icon.size != (WORK, WORK):
        icon = icon.resize((WORK, WORK), Image.LANCZOS)
    raw_a = icon.getchannel("A")
    _, max_a = raw_a.getextrema()
    if max_a == 0:
        return Image.new("L", (WORK, WORK), 0)
    if max_a < 200:
        scale_a = 255.0 / float(max_a)
        raw_a = raw_a.point(lambda v: min(255, int(round(v * scale_a))))
    alpha = _bin(raw_a, 64)
    if not alpha.getbbox():
        return Image.new("L", (WORK, WORK), 0)

    # Fast check: if icon is already effectively monochrome AND has no solid background plate
    arr = np.asarray(icon, dtype=np.uint8)
    opaque = arr[:, :, 3] >= 64
    if opaque.any():
        rgb = arr[:, :, :3][opaque]
        chroma = rgb.max(axis=1).astype(np.int16) - rgb.min(axis=1).astype(np.int16)
        lum = 0.2126 * rgb[:, 0] + 0.7152 * rgb[:, 1] + 0.0722 * rgb[:, 2]
        if float(np.mean(chroma)) < 12.0 and float(np.std(lum)) < 18.0 and _detect_plate(icon, alpha) is None:
            return alpha

    plate = _detect_plate(icon, alpha)
    base = Image.new("RGB", icon.size, plate or (0, 0, 0))
    base.paste(icon.convert("RGB"), (0, 0), alpha)
    colours = 10
    q = base.quantize(colors=colours, method=Image.Quantize.MEDIANCUT)
    pal = q.getpalette()[: colours * 3]
    counts = dict((idx, n) for n, idx in (q.getcolors(colours * 4) or []))
    entries = [(i, tuple(pal[i * 3 : i * 3 + 3])) for i in counts]

    total = _area(alpha)
    holes = None
    if plate:
        background = [i for i, c in entries if _dist(c, plate) < 48]
        hs = _holes(_bin(alpha.resize((STAT, STAT), Image.BILINEAR)))
        holes = _bin(hs.resize(alpha.size, Image.BILINEAR))
    else:
        background = []

    mask = alpha
    if background:
        keep = bytes(0 if i in background else 255 for i in range(256))
        idx = Image.frombytes("L", q.size, q.tobytes().translate(keep))
        mask = ImageChops.multiply(alpha, idx)
    if holes is not None:
        mask = ImageChops.lighter(mask, holes)

    # Stencil separation cuts between distinct major colour regions
    fg = [(i, c) for i, c in entries if i not in background]
    majors = [(i, c) for i, c in fg if counts.get(i, 0) >= 0.03 * total] or fg
    parent = {i: i for i, _ in entries}

    def find(i: int) -> int:
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    for a_i, a_c in majors:
        for b_i, b_c in majors:
            if a_i < b_i and _dist(a_c, b_c) < 36:
                parent[find(a_i)] = find(b_i)
    major_ids = {i for i, _ in majors}
    for i, c in fg:
        if i not in major_ids and majors:
            parent[i] = find(min(majors, key=lambda m: _dist(m[1], c))[0])

    colour = dict(entries)
    groups: dict[int, list[int]] = {}
    for i, _ in entries:
        if i not in background:
            groups.setdefault(find(i), []).append(i)
    fg_area = sum(counts.get(i, 0) for m in groups.values() for i in m)
    bodies = []
    for root_id, members in groups.items():
        area = sum(counts.get(i, 0) for i in members)
        avg = [sum(colour[i][k] * counts.get(i, 0) for i in members) / float(area or 1) for k in range(3)]
        neutral = max(avg) - min(avg) < 40
        if neutral and area > 0.40 * total and fg_area - area > 0.03 * total:
            bodies.append(root_id)

    group_lut = bytes((find(i) * 23 + 7) % 256 if i in parent else 0 for i in range(256))
    regions = Image.frombytes("L", q.size, q.tobytes().translate(group_lut))
    edges = regions.filter(ImageFilter.FIND_EDGES).point(lambda v: 255 if v else 0)
    gap = max(1, round(WORK * 0.009))
    edges = edges.filter(ImageFilter.MaxFilter(gap * 2 + 1))
    inside = _erode(mask, gap + 2)
    mask = ImageChops.subtract(mask, ImageChops.multiply(edges, inside))

    for root_id in bodies:
        sel = bytes(255 if (i in parent and find(i) == root_id) else 0 for i in range(256))
        body = Image.frombytes("L", q.size, q.tobytes().translate(sel))
        small = _bin(body.resize((STAT, STAT), Image.BILINEAR))
        filled = _bin(ImageChops.lighter(small, _holes(small)).resize(q.size, Image.BILINEAR))
        ring = ImageChops.subtract(filled, _erode(filled, max(2, round(WORK * 0.024))))
        mask = ImageChops.lighter(ImageChops.subtract(mask, body), ring)

    if native and plate:
        ring = ImageChops.subtract(alpha, _erode(alpha, max(2, round(WORK * 0.024))))
        mask = ImageChops.lighter(mask, ring)

    # Guard: if plate removal stripped almost everything, fall back to full alpha silhouette
    if _area(mask) < 0.015 * total:
        mask = alpha
    return mask


# ------------------------------------------------------------------ marching-squares vector tracer

def _rdp(pts: list[tuple[float, float]], eps: float) -> list[tuple[float, float]]:
    if len(pts) <= 3:
        return pts
    # Closed loop simplification
    x0, y0 = pts[0]
    x1, y1 = pts[-1]
    dx, dy = x1 - x0, y1 - y0
    denom = math.hypot(dx, dy)
    best_i = 0
    best_d = -1.0
    for i in range(1, len(pts) - 1):
        px, py = pts[i]
        d = math.hypot(px - x0, py - y0) if denom == 0 else abs(dy * px - dx * py + x1 * y0 - y1 * x0) / denom
        if d > best_d:
            best_d = d
            best_i = i
    if best_d > eps:
        left = _rdp(pts[: best_i + 1], eps)
        right = _rdp(pts[best_i:], eps)
        return left[:-1] + right
    return [pts[0], pts[-1]]


def _chaikin_closed(pts: list[tuple[float, float]]) -> list[tuple[float, float]]:
    n = len(pts)
    if n < 3:
        return pts
    out: list[tuple[float, float]] = []
    for i in range(n):
        x0, y0 = pts[i]
        x1, y1 = pts[(i + 1) % n]
        out.append((0.75 * x0 + 0.25 * x1, 0.75 * y0 + 0.25 * y1))
        out.append((0.25 * x0 + 0.75 * x1, 0.25 * y0 + 0.75 * y1))
    return out


def mask_to_svg_paths(
    mask: Image.Image,
    canvas: float,
    optical_fraction: float,
    *,
    grid_res: int = 96,
) -> str:
    """Vectorize a binary L mask into a centered, optically sized SVG path d-string."""
    bb = mask.getbbox()
    if not bb:
        return ""
    cropped = mask.crop(bb)
    s = max(cropped.size)
    sq = Image.new("L", (s, s), 0)
    sq.paste(cropped, ((s - cropped.width) // 2, (s - cropped.height) // 2))
    small = sq.resize((grid_res, grid_res), Image.BILINEAR)
    arr = (np.asarray(small, dtype=np.uint8) >= 120).astype(np.uint8)
    # Pad by 1 pixel of 0 so all contours are closed
    pad = np.pad(arr, 1, mode="constant", constant_values=0)

    # Collect directed boundary edges around foreground pixels (pixel (y, x) occupies [x, x+1] x [y, y+1])
    # Using vectorized numpy edge detection for speed
    h, w = pad.shape
    edges: dict[tuple[int, int], list[tuple[int, int]]] = {}

    def add_edge(a: tuple[int, int], b: tuple[int, int]) -> None:
        edges.setdefault(a, []).append(b)

    # Top edges: fg at (y, x) and bg at (y-1, x) -> (x, y) -> (x+1, y)
    ys, xs = np.where((pad[1:, :] == 1) & (pad[:-1, :] == 0))
    for y, x in zip(ys + 1, xs):
        add_edge((int(x), int(y)), (int(x + 1), int(y)))
    # Bottom edges: fg at (y, x) and bg at (y+1, x) -> (x+1, y+1) -> (x, y+1)
    ys, xs = np.where((pad[:-1, :] == 1) & (pad[1:, :] == 0))
    for y, x in zip(ys, xs):
        add_edge((int(x + 1), int(y + 1)), (int(x), int(y + 1)))
    # Left edges: fg at (y, x) and bg at (y, x-1) -> (x, y+1) -> (x, y)
    ys, xs = np.where((pad[:, 1:] == 1) & (pad[:, :-1] == 0))
    for y, x in zip(ys, xs + 1):
        add_edge((int(x), int(y + 1)), (int(x), int(y)))
    # Right edges: fg at (y, x) and bg at (y, x+1) -> (x+1, y) -> (x+1, y+1)
    ys, xs = np.where((pad[:, :-1] == 1) & (pad[:, 1:] == 0))
    for y, x in zip(ys, xs):
        add_edge((int(x + 1), int(y)), (int(x + 1), int(y + 1)))

    # Trace closed loops
    loops: list[list[tuple[float, float]]] = []
    while edges:
        start = next(iter(edges))
        loop: list[tuple[int, int]] = [start]
        cur = start
        while True:
            nxts = edges.get(cur)
            if not nxts:
                break
            nxt = nxts.pop()
            if not nxts:
                del edges[cur]
            if nxt == start:
                break
            loop.append(nxt)
            cur = nxt
        if len(loop) >= 4:
            # Remove collinear consecutive vertices first
            slim: list[tuple[float, float]] = []
            n = len(loop)
            for i in range(n):
                p0 = loop[(i - 1) % n]
                p1 = loop[i]
                p2 = loop[(i + 1) % n]
                if (p1[0] - p0[0]) * (p2[1] - p1[1]) != (p1[1] - p0[1]) * (p2[0] - p1[0]):
                    slim.append((float(p1[0] - 1), float(p1[1] - 1)))
            if len(slim) >= 3:
                smooth = _chaikin_closed(slim)
                simp = _rdp(smooth + [smooth[0]], 0.55)[:-1]
                if len(simp) >= 3:
                    loops.append(simp)

    if not loops:
        return ""

    target = canvas * optical_fraction
    offset = (canvas - target) / 2.0
    scale = target / float(grid_res)

    parts: list[str] = []
    for loop in loops:
        cmds = [f"M{offset + loop[0][0] * scale:.2f},{offset + loop[0][1] * scale:.2f}"]
        for x, y in loop[1:]:
            cmds.append(f"L{offset + x * scale:.2f},{offset + y * scale:.2f}")
        cmds.append("Z")
        parts.append("".join(cmds))
    return "".join(parts)


# ------------------------------------------------------------------ dot-matrix SVG filter

def _symmetrize_grid(grid: np.ndarray, *, preserve_symmetry: bool) -> np.ndarray:
    if not preserve_symmetry:
        return grid
    mean_v = float(grid.mean())
    if mean_v < 1e-3:
        return grid
    lr = grid[:, ::-1]
    if float(np.mean(np.abs(grid - lr))) / mean_v < 0.055:
        grid = 0.5 * (grid + lr)
    ud = grid[::-1, :]
    if float(np.mean(np.abs(grid - ud))) / mean_v < 0.055:
        grid = 0.5 * (grid + ud)
    return grid


def alpha_to_dots_cells(
    alpha: Image.Image,
    n: int,
    *,
    threshold: int = 70,
    preserve_symmetry: bool = True,
    odd_stroke: bool = True,
    coverage_sizing: bool = False,
) -> list[tuple[int, int, float]]:
    """Sample alpha mask onto an n x n grid and return lit (x, y, radius_norm) dots."""
    bb = alpha.getbbox()
    if not bb:
        return []
    cropped = alpha.crop(bb)
    s = max(cropped.size)
    sq = Image.new("L", (s, s), 0)
    sq.paste(cropped, ((s - cropped.width) // 2, (s - cropped.height) // 2))

    # Choose odd grid if requested and n is even and icon is symmetric
    arr_sq = np.asarray(sq, dtype=np.float32)
    mean_sq = float(arr_sq.mean()) or 1.0
    is_sym = float(np.mean(np.abs(arr_sq - arr_sq[:, ::-1]))) / mean_sq < 0.055

    small = sq.resize((n, n), Image.BOX)
    cov = np.asarray(small, dtype=np.float32)
    cov = _symmetrize_grid(cov, preserve_symmetry=preserve_symmetry)

    # Gentle odd-stroke ridge boost: if a thin stroke straddles two adjacent cells
    # with weak coverage on one side, raise threshold slightly on the weaker shoulder
    eff_t = float(threshold)
    if odd_stroke and is_sym and not coverage_sizing:
        eff_t = max(eff_t, 76.0)

    out: list[tuple[int, int, float]] = []
    min_t = 25.0 if coverage_sizing else eff_t
    for y in range(n):
        for x in range(n):
            v = float(cov[y, x])
            if v < min_t:
                continue
            r = (0.14 + 0.32 * (v / 255.0) ** 0.7) if coverage_sizing else 0.40
            out.append((x, y, r))
    return out


def render_tile_dots_svg(
    mask: Image.Image,
    recipe: dict[str, Any],
    *,
    grid_override: int | None = None,
) -> str:
    """Emit a pure SVG with dot-matrix symbol centered on the recipe's tile."""
    canvas = float(recipe.get("canvas", 48))
    tile = recipe.get("tile")
    sym = recipe.get("symbol", {})
    dots_cfg = recipe.get("dots", {})

    n = int(grid_override or dots_cfg.get("grid", 24))
    odd_stroke = bool(dots_cfg.get("oddStroke", True))
    preserve_sym = bool(dots_cfg.get("preserveSymmetry", True))
    coverage_sizing = bool(dots_cfg.get("coverageSizing", False))
    threshold = int(dots_cfg.get("threshold", 70))
    dot_r_base = float(dots_cfg.get("radius", 0.40))

    # For odd-stroke symmetry on symmetric icons, use odd grid (e.g. 23 for 24, 31 for 32)
    bb = mask.getbbox()
    if odd_stroke and n % 2 == 0 and bb:
        cropped = mask.crop(bb)
        s = max(cropped.size)
        sq = Image.new("L", (s, s), 0)
        sq.paste(cropped, ((s - cropped.width) // 2, (s - cropped.height) // 2))
        arr = np.asarray(sq, dtype=np.float32)
        if float(np.mean(np.abs(arr - arr[:, ::-1]))) / (float(arr.mean()) or 1.0) < 0.055:
            n = n - 1

    cells = alpha_to_dots_cells(
        mask,
        n,
        threshold=threshold,
        preserve_symmetry=preserve_sym,
        odd_stroke=odd_stroke,
        coverage_sizing=coverage_sizing,
    )

    opt = float(sym.get("opticalFraction", 0.56))
    ink = sym.get("ink", "#f2f2f2")
    target = canvas * opt
    cell_pitch = target / float(n)
    origin = (canvas - target) / 2.0

    circles = []
    for x, y, rn in cells:
        cx = origin + (x + 0.5) * cell_pitch
        cy = origin + (y + 0.5) * cell_pitch
        r = (rn if coverage_sizing else dot_r_base) * cell_pitch
        circles.append(f'<circle cx="{cx:.2f}" cy="{cy:.2f}" r="{r:.2f}"/>')

    tile_svg = _tile_svg(tile, canvas)
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {int(canvas)} {int(canvas)}" '
        f'width="{int(canvas)}" height="{int(canvas)}">'
        f"{tile_svg}"
        f'<g fill="{ink}">{"".join(circles)}</g>'
        f"</svg>\n"
    )


def _tile_svg(tile: dict[str, Any] | None, canvas: float) -> str:
    if not tile:
        return ""
    shape = tile.get("shape", "circle")
    fill = tile.get("fill", "#1e1e1e")
    c = canvas / 2.0
    r = float(tile.get("radius", canvas * 0.4583))
    if shape == "squircle":
        pad = c - r
        sz = r * 2.0
        rx = sz * 0.27
        return f'<rect x="{pad:.2f}" y="{pad:.2f}" width="{sz:.2f}" height="{sz:.2f}" rx="{rx:.2f}" fill="{fill}"/>'
    return f'<circle cx="{c:.2f}" cy="{c:.2f}" r="{r:.2f}" fill="{fill}"/>'


# ------------------------------------------------------------------ whole-pixel system dot-matrix

def _is_dotware_11x11(svg_bytes: bytes) -> bool:
    return b'viewBox="0 0 22 22"' in svg_bytes and b"<circle" in svg_bytes


def transform_dotware_svg(
    svg_bytes: bytes,
    target_size: int,
    recipe: dict[str, Any],
    *,
    urgent: bool = False,
) -> str:
    """Re-grid a dotware 11x11 dot SVG onto an exact whole-pixel 24x24 or 32x32 grid
    and enforce strict docs/ICONS.md palette rules."""
    clean = sanitize_svg_bytes(svg_bytes)
    root = ET.fromstring(clean)
    sym = recipe.get("symbol", {})
    ink = sym.get("ink", "#f2f2f2")
    muted = sym.get("muted", "#8c8c8c")
    red = sym.get("urgent", "#d71921")
    allow_red = bool(sym.get("allowUrgent", True)) and urgent

    # Map dotware 22x22 cell coordinate (1,3,5,...,21 -> idx 0..10) to whole-pixel grid:
    #   24x24: cx = 2*idx + 2 (2,4,...,22), r = 0.85, center = 12
    #   32x32: cx = 3*idx + 1 (1,4,...,31), r = 1.15, center = 16
    #   22x22: cx = 2*idx + 1 (1,3,...,21), r = 0.85, center = 11
    if target_size >= 32:
        vb = 32
        pitch, offset, rad = 3.0, 1.0, 1.00
    elif target_size >= 24:
        vb = 24
        pitch, offset, rad = 2.0, 2.0, 0.85
    else:
        vb = 22
        pitch, offset, rad = 2.0, 1.0, 0.85

    buckets: dict[str, list[str]] = {ink: [], muted: [], red: []}

    def classify_color(col: str | None, opacity: str | None, cls: str | None) -> str:
        op = float(opacity) if opacity and re.fullmatch(r"[0-9.]+", opacity.strip()) else 1.0
        if op < 0.55:
            return muted
        if col:
            rgb = parse_color(col)
            if rgb is not None and is_urgent_rgb(*rgb):
                return red if allow_red else ink
        if cls and "Highlight" in cls:
            return red if allow_red else ink
        return ink

    stack: list[tuple[ET.Element, str | None, str | None, str | None]] = [(root, None, None, None)]
    while stack:
        elem, parent_col, parent_op, parent_cls = stack.pop()
        tag = _local_tag(elem.tag)
        col = elem.attrib.get("fill") or parent_col
        op = elem.attrib.get("opacity") or elem.attrib.get("fill-opacity") or parent_op
        cls = elem.attrib.get("class") or parent_cls
        if tag == "circle":
            try:
                cx_raw = float(elem.attrib["cx"])
                cy_raw = float(elem.attrib["cy"])
            except (KeyError, ValueError):
                continue
            ix = max(0, min(10, round((cx_raw - 1.0) / 2.0)))
            iy = max(0, min(10, round((cy_raw - 1.0) / 2.0)))
            nx = int(round(ix * pitch + offset))
            ny = int(round(iy * pitch + offset))
            bucket = classify_color(col, op, cls)
            buckets[bucket].append(f'<circle cx="{nx}" cy="{ny}" r="{rad:.2f}"/>')
            continue
        for child in reversed(list(elem)):
            stack.append((child, col, op, cls))

    groups = []
    for color_hex in (ink, muted, red):
        if buckets[color_hex]:
            groups.append(f'<g fill="{color_hex}">{"".join(buckets[color_hex])}</g>')
    if not groups:
        # Fallback if dotware SVG wasn't pure circles
        return render_system_dots_from_image(
            safe_render_svg_bytes(clean, 128, sanitize=False), target_size, recipe
        )
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {vb} {vb}" width="{vb}" height="{vb}">'
        f'{"".join(groups)}</svg>\n'
    )


def render_system_dots_from_image(
    im: Image.Image,
    target_size: int,
    recipe: dict[str, Any],
    *,
    urgent: bool = False,
) -> str:
    """Convert any icon image into a whole-pixel 11x11 dot-matrix system icon (24 or 32 px)."""
    sym = recipe.get("symbol", {})
    ink = sym.get("ink", "#f2f2f2")
    red = sym.get("urgent", "#d71921")
    allow_red = bool(sym.get("allowUrgent", True)) and urgent
    dots_cfg = recipe.get("dots", {})

    mask = extract_stencil_mask(im, native=True)
    n = 11
    if target_size >= 32:
        vb, pitch, offset, rad = 32, 3, 1, 1.00
    elif target_size >= 24:
        vb, pitch, offset, rad = 24, 2, 2, 0.85
    else:
        vb, pitch, offset, rad = 22, 2, 1, 0.85

    cells = alpha_to_dots_cells(
        mask,
        n,
        threshold=int(dots_cfg.get("threshold", 72)),
        preserve_symmetry=bool(dots_cfg.get("preserveSymmetry", True)),
        odd_stroke=bool(dots_cfg.get("oddStroke", True)),
        coverage_sizing=False,
    )
    if not cells:
        # Never produce an empty system icon: small centered 3x3 cross
        cells = [(5, 5, 0.4), (4, 5, 0.4), (6, 5, 0.4), (5, 4, 0.4), (5, 6, 0.4)]

    # Check if original had red urgent pixels in the sampled cell positions
    im_sq = None
    if allow_red:
        bb = mask.getbbox()
        if bb:
            crop_rgba = im.resize(mask.size, Image.LANCZOS).crop(bb)
            s = max(crop_rgba.size)
            sq_rgba = Image.new("RGBA", (s, s), (0, 0, 0, 0))
            sq_rgba.paste(crop_rgba, ((s - crop_rgba.width) // 2, (s - crop_rgba.height) // 2))
            im_sq = sq_rgba.resize((n, n), Image.BOX)

    ink_circles: list[str] = []
    red_circles: list[str] = []
    for x, y, _ in cells:
        cx = x * pitch + offset
        cy = y * pitch + offset
        tag = f'<circle cx="{cx}" cy="{cy}" r="{rad:.2f}"/>'
        if im_sq is not None:
            r, g, b, a = im_sq.getpixel((x, y))
            if a > 80 and is_urgent_rgb(r, g, b):
                red_circles.append(tag)
                continue
        ink_circles.append(tag)

    parts = []
    if ink_circles:
        parts.append(f'<g fill="{ink}">{"".join(ink_circles)}</g>')
    if red_circles:
        parts.append(f'<g fill="{red}">{"".join(red_circles)}</g>')
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {vb} {vb}" width="{vb}" height="{vb}">{"".join(parts)}</svg>\n'


# ------------------------------------------------------------------ monochrome vector normalizer (line mode)

def _parse_viewbox(root: ET.Element) -> tuple[float, float, float, float]:
    vb = root.attrib.get("viewBox") or root.attrib.get("viewbox")
    if vb:
        nums = [float(x) for x in re.findall(r"[-+]?(?:\d+\.?\d*|\.\d+)", vb)]
        if len(nums) == 4 and nums[2] > 0 and nums[3] > 0:
            return nums[0], nums[1], nums[2], nums[3]

    def _num(val: str | None, default: float) -> float:
        if not val:
            return default
        m = re.search(r"[-+]?(?:\d+\.?\d*|\.\d+)", val)
        return float(m.group(0)) if m else default

    return 0.0, 0.0, _num(root.attrib.get("width"), 48.0), _num(root.attrib.get("height"), 48.0)


def _is_monochrome_vector_svg(svg_bytes: bytes) -> bool:
    """True ONLY for single-ink outlined/stencil vector glyphs (lawnicons, Arcticons, symbolic).

    Multi-colour or plated icons (e.g. Papirus 64x64 apps with a dark/coloured background
    plate + white symbol) MUST return False so they go through extract_stencil_mask().
    """
    if b"<linearGradient" in svg_bytes or b"<radialGradient" in svg_bytes:
        return False
    text = svg_bytes.decode("utf-8", "ignore")
    # Ignore KDE/GTK stylesheet definitions when counting artwork colours
    body = re.sub(r"<style\b[^>]*>.*?</style>", "", text, flags=re.IGNORECASE | re.DOTALL)
    # Papirus plated apps carry drop-shadow layers with opacity:0.2 on a 64x64 canvas
    if re.search(r"opacity\s*[:=]\s*[\"']?0?\.2\b", body) and re.search(r'width="64"', text):
        return False
    # Outlined packs (lawnicons, Arcticons) use stroke with fill="none"
    if re.search(r'fill\s*[:=]\s*["\']?none\b', text, re.IGNORECASE) and b"stroke" in svg_bytes:
        # Still reject if multiple distinct opaque fills exist (coloured plates with outlines)
        fill_cols = set()
        for m in re.finditer(r'(?<!-)fill\s*[:=]\s*["\']?(#[0-9a-fA-F]{3,6}|rgb\([^)]+\))', body):
            rgb = parse_color(m.group(1))
            if rgb is not None:
                fill_cols.add(rgb)
        if len(fill_cols) <= 1:
            return True
    # Single-ink filled stencil / symbolic SVG (e.g. 16x16 symbolic with currentColor or 1 colour)
    colors: set[tuple[int, int, int]] = set()
    for m in HEX_COLOR_RE.finditer(body):
        rgb = parse_color(m.group(0))
        if rgb is not None:
            colors.add(rgb)
    for m in RGB_COLOR_RE.finditer(body):
        rgb = parse_color(m.group(0))
        if rgb is not None:
            colors.add(rgb)
    # Exactly 0 (currentColor only) or 1 single colour across the entire artwork
    return len(colors) <= 1


def _recolor_style_decl(
    style_text: str,
    ink: str,
    *,
    stroke_override: float | None = None,
    greyscale: bool = False,
    light_lift: float = 0.0,
    allow_urgent: bool = False,
    urgent_hex: str = "#d71921",
) -> str:
    decls = [d.strip() for d in style_text.split(";") if d.strip()]
    out = []
    for d in decls:
        if ":" not in d:
            continue
        k, v = d.split(":", 1)
        kl = k.strip().lower()
        vs = v.strip()
        if kl in ("fill", "stroke", "stop-color", "color"):
            if vs.lower() not in ("none", "transparent"):
                rgb = parse_color(vs)
                if greyscale:
                    if rgb is not None:
                        vs = to_greyscale_hex(*rgb, light_lift=light_lift)
                else:
                    if rgb is not None and allow_urgent and is_urgent_rgb(*rgb):
                        vs = urgent_hex
                    elif vs.lower() != "currentcolor" or not greyscale:
                        vs = ink
        elif kl == "stroke-width" and stroke_override is not None:
            vs = f"{stroke_override:.2f}"
        elif kl == "opacity" and not greyscale:
            try:
                if float(vs) < 0.55:
                    vs = "0.65"
            except ValueError:
                pass
        out.append(f"{k.strip()}:{vs}")
    return ";".join(out)


def _recolor_css_block(
    css: str,
    ink: str,
    *,
    stroke_override: float | None = None,
    greyscale: bool = False,
    light_lift: float = 0.0,
    allow_urgent: bool = False,
    urgent_hex: str = "#d71921",
) -> str:
    def repl_body(m: re.Match[str]) -> str:
        inner = _recolor_style_decl(
            m.group(1),
            ink,
            stroke_override=stroke_override,
            greyscale=greyscale,
            light_lift=light_lift,
            allow_urgent=allow_urgent,
            urgent_hex=urgent_hex,
        )
        return "{" + inner + "}"

    return re.sub(r"\{([^{}]*)\}", repl_body, css)


def normalize_monochrome_svg(
    svg_bytes: bytes,
    recipe: dict[str, Any],
    *,
    urgent: bool = False,
) -> str:
    """Normalize a clean monochrome SVG onto exact optical size, stroke weight, and optional tile."""
    clean = sanitize_svg_bytes(svg_bytes)
    root = ET.fromstring(clean)
    vx, vy, vw, vh = _parse_viewbox(root)

    # Render at 128px to measure TRUE optical bounding box (including strokes & transforms)
    probe = safe_render_svg_bytes(clean, 128, sanitize=False)
    bb = probe.getchannel("A").point(lambda v: 255 if v >= 16 else 0).getbbox()

    canvas = float(recipe.get("canvas", 48))
    sym = recipe.get("symbol", {})
    opt = float(sym.get("opticalFraction", 0.56))
    ink = sym.get("ink", "#f2f2f2")
    urgent_hex = sym.get("urgent", "#d71921")
    allow_urgent = bool(sym.get("allowUrgent", False)) and urgent
    target_stroke = float(sym.get("strokeWidth", 2.0))
    tile = recipe.get("tile")

    if bb:
        # Map probe 128x128 coordinates back into viewBox space
        aspect = vw / float(vh or 1.0)
        if aspect >= 1.0:
            ren_w = 128.0
            ren_h = 128.0 / aspect
        else:
            ren_h = 128.0
            ren_w = 128.0 * aspect
        ox = (128.0 - ren_w) / 2.0
        oy = (128.0 - ren_h) / 2.0
        bx0 = vx + ((bb[0] - ox) / ren_w) * vw
        by0 = vy + ((bb[1] - oy) / ren_h) * vh
        bx1 = vx + ((bb[2] - ox) / ren_w) * vw
        by1 = vy + ((bb[3] - oy) / ren_h) * vh
        bw = max(1e-3, bx1 - bx0)
        bh = max(1e-3, by1 - by0)
        cx = 0.5 * (bx0 + bx1)
        cy = 0.5 * (by0 + by1)
    else:
        bw, bh = vw, vh
        cx, cy = vx + vw / 2.0, vy + vh / 2.0

    target = canvas * opt
    scale = target / max(bw, bh)
    # Detect whether source uses strokes predominantly (lawnicons / Arcticons)
    has_strokes = b"stroke" in clean
    # Compensate if normalizing thin strokes expands the outer stroke halo beyond optical target
    if has_strokes:
        m_sw = re.search(rb"stroke-width\s*[:=]\s*[\"']?([0-9.]+)", clean)
        if m_sw:
            orig_sw = float(m_sw.group(1))
            desired_src_sw = target_stroke / max(scale, 1e-4)
            delta_sw = desired_src_sw - orig_sw
            if delta_sw > 0.25:
                scale = target / (max(bw, bh) + delta_sw)
    # Normalize stroke width so rendered stroke matches recipe strokeWidth
    stroke_in_src = target_stroke / max(scale, 1e-4)

    # Rewrite colours & normalize stroke width iteratively
    rstack: list[ET.Element] = list(root)
    while rstack:
        elem = rstack.pop()
        tag = _local_tag(elem.tag)
        if tag == "style" and elem.text:
            elem.text = _recolor_css_block(
                elem.text,
                ink,
                stroke_override=stroke_in_src if has_strokes else None,
                allow_urgent=allow_urgent,
                urgent_hex=urgent_hex,
            )
            continue
        for attr in ("fill", "stroke", "stop-color", "color"):
            if attr in elem.attrib:
                val = elem.attrib[attr].strip()
                if val.lower() not in ("none", "transparent"):
                    rgb = parse_color(val)
                    if rgb is not None and allow_urgent and is_urgent_rgb(*rgb):
                        elem.attrib[attr] = urgent_hex
                    else:
                        elem.attrib[attr] = ink
        if "stroke-width" in elem.attrib and has_strokes:
            elem.attrib["stroke-width"] = f"{stroke_in_src:.2f}"
        if "style" in elem.attrib:
            elem.attrib["style"] = _recolor_style_decl(
                elem.attrib["style"],
                ink,
                stroke_override=stroke_in_src if has_strokes else None,
                allow_urgent=allow_urgent,
                urgent_hex=urgent_hex,
            )
        rstack.extend(list(elem))

    # If root specifies default fill="none" or stroke, inherit onto wrapper group
    root_fill = root.attrib.get("fill")
    root_stroke = root.attrib.get("stroke")
    root_sw = root.attrib.get("stroke-width")
    root_lc = root.attrib.get("stroke-linecap")
    root_lj = root.attrib.get("stroke-linejoin")

    # Serialize inner children cleanly (dropping namespace prefixes for compactness)
    ET.register_namespace("", SVG_NS)
    ET.register_namespace("xlink", XLINK_NS)
    inner_parts: list[str] = []
    for child in root:
        s = ET.tostring(child, encoding="unicode")
        s = s.replace(f' xmlns="{SVG_NS}"', "")
        inner_parts.append(s)

    g_attrs = [
        f'transform="translate({canvas / 2.0:.2f} {canvas / 2.0:.2f}) scale({scale:.5f}) translate({-cx:.2f} {-cy:.2f})"'
    ]
    if root_fill and root_fill.strip().lower() == "none":
        g_attrs.append('fill="none"')
    else:
        g_attrs.append(f'fill="{ink}"')
    if root_stroke and root_stroke.strip().lower() != "none":
        g_attrs.append(f'stroke="{ink}"')
    if root_sw:
        g_attrs.append(f'stroke-width="{stroke_in_src:.2f}"')
    if root_lc:
        g_attrs.append(f'stroke-linecap="{root_lc}"')
    if root_lj:
        g_attrs.append(f'stroke-linejoin="{root_lj}"')

    tile_svg = _tile_svg(tile, canvas)
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {int(canvas)} {int(canvas)}" '
        f'width="{int(canvas)}" height="{int(canvas)}">'
        f"{tile_svg}"
        f'<g {" ".join(g_attrs)}>{"".join(inner_parts)}</g>'
        f"</svg>\n"
    )


def svg_to_greyscale(svg_bytes: bytes, recipe: dict[str, Any]) -> str:
    """Convert any vector SVG to pure perceptual greyscale without rasterizing."""
    clean = sanitize_svg_bytes(svg_bytes)
    root = ET.fromstring(clean)
    light_lift = 0.08 if recipe.get("variant") == "light" else 0.0

    gstack: list[ET.Element] = [root]
    while gstack:
        elem = gstack.pop()
        tag = _local_tag(elem.tag)
        if tag == "style" and elem.text:
            elem.text = _recolor_css_block(elem.text, "#808080", greyscale=True, light_lift=light_lift)
            continue
        for attr in ("fill", "stroke", "stop-color", "color"):
            if attr in elem.attrib:
                val = elem.attrib[attr].strip()
                rgb = parse_color(val)
                if rgb is not None:
                    elem.attrib[attr] = to_greyscale_hex(*rgb, light_lift=light_lift)
        if "style" in elem.attrib:
            elem.attrib["style"] = _recolor_style_decl(
                elem.attrib["style"], "#808080", greyscale=True, light_lift=light_lift
            )
        gstack.extend(list(elem))
    ET.register_namespace("", SVG_NS)
    ET.register_namespace("xlink", XLINK_NS)
    out = ET.tostring(root, encoding="unicode")
    # Ensure root has valid xml/svg header
    return out + ("\n" if not out.endswith("\n") else "")


# ------------------------------------------------------------------ main entry point + content cache

def _cache_key(
    src_bytes: bytes,
    recipe: dict[str, Any],
    target_size: int | None,
    urgent: bool,
    grid_override: int | None,
) -> str:
    h = hashlib.sha256()
    h.update(ALGO_VERSION.encode("utf-8"))
    h.update(b"\0")
    h.update(src_bytes)
    h.update(b"\0")
    h.update(json.dumps(recipe, sort_keys=True, separators=(",", ":")).encode("utf-8"))
    h.update(f"\0{target_size}\0{int(urgent)}\0{grid_override}".encode("utf-8"))
    return h.hexdigest()


def filter_icon(
    source_path: Path,
    recipe: dict[str, Any],
    *,
    target_size: int | None = None,
    urgent: bool = False,
    grid_override: int | None = None,
    cache_dir: Path | None = None,
    recipes_dir: Path = RECIPES_DIR,
) -> str:
    """Apply a data-driven style recipe to any SVG or PNG icon, returning a pure SVG string."""
    # Size-based dot fallback: below minDotSize (24 px), emit plain line version
    mode = recipe.get("mode", "line")
    min_dot = int(recipe.get("minDotSize", 24))
    if mode in ("dots", "system-dots") and target_size is not None and target_size < min_dot:
        fb_name = recipe.get("fallbackLineRecipe")
        if fb_name:
            recipe = load_recipe(fb_name, recipes_dir=recipes_dir)
            mode = recipe.get("mode", "line")

    src_bytes = source_path.read_bytes()
    key = _cache_key(src_bytes, recipe, target_size, urgent, grid_override)
    if cache_dir is not None:
        cpath = cache_dir / key[:2] / f"{key}.svg"
        if cpath.is_file():
            return cpath.read_text(encoding="utf-8")

    is_svg = source_path.suffix.lower() == ".svg" and wrapped_png(src_bytes) is None

    if mode == "greyscale":
        if is_svg:
            result = svg_to_greyscale(src_bytes, recipe)
        else:
            # PNG fallback: convert via stencil line
            im = safe_render_icon(source_path, WORK)
            mask = extract_stencil_mask(im, native=True)
            d = mask_to_svg_paths(mask, 64.0, 0.84)
            ink = recipe.get("symbol", {}).get("ink", "#8c8c8c")
            result = f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width="64" height="64"><path fill="{ink}" fill-rule="evenodd" d="{d}"/></svg>\n'
    elif mode == "system-dots":
        sz = target_size or int(recipe.get("canvas", 24))
        if is_svg and _is_dotware_11x11(src_bytes):
            result = transform_dotware_svg(src_bytes, sz, recipe, urgent=urgent)
        else:
            im = safe_render_icon(source_path, 128)
            result = render_system_dots_from_image(im, sz, recipe, urgent=urgent)
    elif mode == "system-line":
        if is_svg and _is_monochrome_vector_svg(src_bytes) and not _is_dotware_11x11(src_bytes):
            result = normalize_monochrome_svg(src_bytes, recipe, urgent=urgent)
        else:
            im = safe_render_icon(source_path, WORK)
            mask = extract_stencil_mask(im, native=True)
            canvas = float(recipe.get("canvas", 16))
            opt = float(recipe.get("symbol", {}).get("opticalFraction", 0.82))
            ink = recipe.get("symbol", {}).get("ink", "#f2f2f2")
            d = mask_to_svg_paths(mask, canvas, opt, grid_res=64)
            result = (
                f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {int(canvas)} {int(canvas)}" '
                f'width="{int(canvas)}" height="{int(canvas)}">'
                f'<path fill="{ink}" fill-rule="evenodd" d="{d}"/></svg>\n'
            )
    elif mode == "dots":
        im = safe_render_icon(source_path, WORK)
        mask = extract_stencil_mask(im, native=False)
        result = render_tile_dots_svg(mask, recipe, grid_override=grid_override)
    else:  # "line" (default app tile)
        if is_svg and _is_monochrome_vector_svg(src_bytes):
            result = normalize_monochrome_svg(src_bytes, recipe, urgent=urgent)
        else:
            im = safe_render_icon(source_path, WORK)
            mask = extract_stencil_mask(im, native=False)
            canvas = float(recipe.get("canvas", 48))
            sym = recipe.get("symbol", {})
            opt = float(sym.get("opticalFraction", 0.56))
            ink = sym.get("ink", "#f2f2f2")
            d = mask_to_svg_paths(mask, canvas, opt, grid_res=96)
            tile_svg = _tile_svg(recipe.get("tile"), canvas)
            result = (
                f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {int(canvas)} {int(canvas)}" '
                f'width="{int(canvas)}" height="{int(canvas)}">'
                f"{tile_svg}"
                f'<path fill="{ink}" fill-rule="evenodd" d="{d}"/></svg>\n'
            )

    if cache_dir is not None:
        cdir = cache_dir / key[:2]
        cdir.mkdir(parents=True, exist_ok=True)
        cpath = cdir / f"{key}.svg"
        fd, tmp = tempfile.mkstemp(prefix=".ic-", suffix=".tmp", dir=str(cdir))
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as fh:
                fh.write(result)
            os.replace(tmp, cpath)
        except Exception:
            try:
                os.unlink(tmp)
            except OSError:
                pass
            raise

    return result


def measure_optical_ratio(svg_text: str, *, tile_fill: str | None = "#1e1e1e") -> float:
    """Measure the rendered symbol bounding-box fraction (max(w, h) / canvas) of a tiled SVG."""
    # Remove the background tile circle/rect so we measure the symbol itself
    stripped = svg_text
    if tile_fill:
        stripped = re.sub(
            rf'<(?:circle|rect)[^>]*fill="{re.escape(tile_fill)}"[^>]*/?>',
            "",
            stripped,
            count=1,
            flags=re.IGNORECASE,
        )
    im = safe_render_svg_bytes(stripped.encode("utf-8"), 128, sanitize=False)
    bb = im.getchannel("A").point(lambda v: 255 if v >= 20 else 0).getbbox()
    if not bb:
        return 0.0
    return max(bb[2] - bb[0], bb[3] - bb[1]) / 128.0


if __name__ == "__main__":
    import argparse

    ap = argparse.ArgumentParser(description="Filter a single SVG/PNG icon with a muda recipe.")
    ap.add_argument("source", type=Path)
    ap.add_argument("output", type=Path)
    ap.add_argument("--recipe", default="nothing-line")
    ap.add_argument("--size", type=int, default=None)
    ap.add_argument("--grid", type=int, default=None)
    ap.add_argument("--urgent", action="store_true")
    ap.add_argument("--cache-dir", type=Path, default=None)
    ns = ap.parse_args()
    rec = load_recipe(ns.recipe)
    svg = filter_icon(
        ns.source,
        rec,
        target_size=ns.size,
        urgent=ns.urgent,
        grid_override=ns.grid,
        cache_dir=ns.cache_dir,
    )
    ns.output.parent.mkdir(parents=True, exist_ok=True)
    ns.output.write_text(svg, encoding="utf-8")
