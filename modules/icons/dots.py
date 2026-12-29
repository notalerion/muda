#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""SVG in, dot-matrix SVG out: sample cell coverage on a whole-pixel grid, one circle per lit cell.

Preserves bilateral symmetry and odd single-dot strokes; wraps modules/icons/filter.py's
safe bounded SVG renderer so untrusted SVGs cannot read local files or exceed limits.
"""

from __future__ import annotations

import sys
from pathlib import Path
from PIL import Image

try:
    from .filter import alpha_to_dots_cells, safe_render_svg_bytes
except ImportError:
    from filter import alpha_to_dots_cells, safe_render_svg_bytes


def cover(svg: str | Path, n: int, o: int = 16) -> tuple[Image.Image, Image.Image]:
    im = safe_render_svg_bytes(Path(svg).read_bytes(), n * o, sanitize=True)
    bb = im.getchannel("A").getbbox()
    if not bb:
        empty = Image.new("RGBA", (n, n), (0, 0, 0, 0))
        return empty.getchannel("A"), empty
    im = im.crop(bb)
    s = max(im.size)
    q = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    q.paste(im, ((s - im.width) // 2, (s - im.height) // 2))
    return q.getchannel("A").resize((n, n), Image.BOX), q


def dots(svg: str | Path, n: int, mode: str = "dot", t: int = 70, fill: str = "#f2f2f2") -> str:
    _, q = cover(svg, n)
    cells = alpha_to_dots_cells(
        q.getchannel("A"),
        n,
        threshold=t,
        preserve_symmetry=True,
        odd_stroke=(mode == "dot"),
        coverage_sizing=(mode != "dot"),
    )
    out = [f'<circle cx="{x + 0.5:.2f}" cy="{y + 0.5:.2f}" r="{r:.2f}"/>' for x, y, r in cells]
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {n} {n}" fill="{fill}">{"".join(out)}</svg>\n'


if __name__ == "__main__":
    if len(sys.argv) < 4:
        sys.exit("usage: dots.py INPUT.svg GRID OUTPUT.svg [dot|size]")
    Path(sys.argv[3]).write_text(dots(sys.argv[1], int(sys.argv[2]), *(sys.argv[4:5])), encoding="utf-8")
