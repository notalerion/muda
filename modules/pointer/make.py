#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Makes the pointers that Muda brings along: make.py -> own/THEME.tar.xz and previews/THEME.png. By hand, when a drawing changed.

From: https://github.com/vinceliuice/Fluent-icon-theme (cursors, GPL-3.0), the white ones as they are
From: https://github.com/ful1e5/Bibata_Cursor (GPL-3.0) as lines by https://github.com/LOSEARDES77/Bibata-Cursor-hyprcursor;
      for Muda-Dots every colour is black and the wheel of waiting is a ring of dots
Needs git, rsvg-convert and Pillow. As lines for Hyprland, as pictures for programs without it.
"""
import io, math, re, subprocess, sys, tarfile, tempfile, zipfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import pointers

FLUENT = "https://github.com/vinceliuice/Fluent-icon-theme", "c8a244f571ef8fb47812bdc9dbce76546cedce69"
SIZES = (24, 32, 48, 64, 96)
ALSO = {"ew-resize": "size_hor", "ns-resize": "size_ver", "all-resize": "fleur", "no-drop": "not-allowed", "x-cursor": "X_cursor"}
DOTS, STEP = 8, 100
CHANGED = ("Bibata Modern Classic, https://github.com/ful1e5/Bibata_Cursor, GPL-3.0, as lines by https://github.com/LOSEARDES77/Bibata-Cursor-hyprcursor.\n"
           "Changed for Muda, 31 December 2026: every colour is black, waiting is a ring of dots.\n\n")
ABOUT = {"Muda-Fluent": "Fluent cursors by vinceliuice, GPL-3.0", "Muda-Dots": "Bibata by ful1e5, one colour, waiting in dots, GPL-3.0"}


def bare(svg):
    """Without what the program of its author wrote into it: folders of that computer, for one"""
    svg = re.sub(r"<metadata.*?</metadata>|<sodipodi:namedview[^>]*/>|<sodipodi:namedview.*?</sodipodi:namedview>", "", svg, flags=re.S)
    return re.sub(r'\s(?:inkscape|sodipodi):[\w-]+="[^"]*"', "", svg)


def fluent(temp):
    """{name: ([svg], (x, y) of the point from 0 to 1, delay, [other names])}"""
    git = lambda *a: subprocess.run(["git", "-C", temp, *a], check=True)
    git("init", "-q")
    git("fetch", "-q", "--depth", "1", "--filter=blob:none", FLUENT[0], FLUENT[1])
    git("sparse-checkout", "set", "--no-cone", "/cursors/src/", "/cursors/LICENSE")
    git("checkout", "-q", FLUENT[1])
    source, shapes = Path(temp) / "cursors/src", {}
    for config in sorted((source / "config").glob("*.cursor")):
        rows = [line.split() for line in config.read_text().splitlines() if line.strip()]
        rows = [row for row in rows if row[3].startswith("x1/")]
        drawn = [bare((source / "svg-white" / Path(row[3]).name).with_suffix(".svg").read_text()) for row in rows]
        shapes[config.stem] = drawn, (int(rows[0][1]) / 32, int(rows[0][2]) / 32), int(rows[0][4]) if len(rows[0]) > 4 else 0, []
    pairs = [line.split() for line in (source / "cursorList").read_text().splitlines() if line.strip()]
    for other, name in [*pairs, *ALSO.items()]:
        if other not in shapes and name in shapes and not any(other in shape[3] for shape in shapes.values()):
            shapes[name][3].append(other)
    return shapes, (source.parent / "LICENSE").read_text()


def ring(x, y, radius, lit):
    """The dot that is lit is the largest, those behind it fade"""
    out = ""
    for i in range(DOTS):
        turn, age = 2 * math.pi * i / DOTS - math.pi / 2, (lit - i) % DOTS
        size = radius * max(0.11, 0.24 - 0.03 * age)
        out += f'<circle cx="{x + math.cos(turn) * radius * 0.66:.1f}" cy="{y + math.sin(turn) * radius * 0.66:.1f}" r="{size:.1f}" fill="#FFFFFF"/>'
    return out


def dots(temp):
    base = "Bibata-Modern-Classic"
    pointers.unpack(pointers.LINES % base, pointers.LINES_SUM[base], temp)
    shapes = {}
    for file in sorted(Path(temp).rglob("*.hlc")):
        with zipfile.ZipFile(file) as pack:
            meta = pack.read("meta.hl").decode()
            drawn = [pack.read(name).decode() for name in re.findall(r"define_size = 0, ([^,\s]+)", meta)]
        hot = tuple(float(re.search(rf"hotspot_{k} = ([\d.]+)", meta)[1]) for k in "xy")
        delay = 0
        if len(drawn) > 1:
            still = re.sub(r'<path [^>]*fill-opacity="0\.8"/>\n?', "", drawn[0])
            place = (118, 162, 62) if file.stem == "left_ptr_watch" else (128, 128, 90)
            drawn, delay = [still.replace("</svg>", ring(*place, lit) + "</svg>") for lit in range(DOTS)], STEP
        drawn = [re.sub(r"#(?!000000|FFFFFF)[0-9A-Fa-f]{6}\b", "#000000", svg) for svg in drawn]
        shapes[file.stem] = drawn, hot, delay, re.findall(r"define_override = (\S+)", meta)
    return shapes, CHANGED + (pointers.HERE.parents[1] / "LICENSE").read_text()


def frame(svg, hot, delay, size):
    from PIL import Image
    png = subprocess.run(["rsvg-convert", "-w", str(size), "-h", str(size)], input=svg.encode(), capture_output=True, check=True).stdout
    im = Image.open(io.BytesIO(png)).convert("RGBA").convert("RGBa")
    return size, size, size, *(min(size - 1, round(v * size)) for v in hot), delay, im.tobytes("raw", "BGRa")


def theme(name, shapes, licence, folder):
    (folder / "cursors").mkdir(parents=True)
    (folder / "hyprcursors").mkdir()
    with ThreadPoolExecutor() as pool:
        for shape, (drawn, hot, delay, others) in shapes.items():
            pointers.write(folder / "cursors" / shape, list(pool.map(lambda job: frame(job[1], hot, delay, job[0]), [(s, svg) for s in SIZES for svg in drawn])))
            meta = f"resize_algorithm = none\nhotspot_x = {hot[0]:.4f}\nhotspot_y = {hot[1]:.4f}\n\n"
            with zipfile.ZipFile(folder / "hyprcursors" / f"{shape}.hlc", "w") as pack:  # not packed twice
                for i, svg in enumerate(drawn):
                    pack.writestr(zipfile.ZipInfo(f"{i:02}.svg"), svg)
                    meta += f"define_size = 0, {i:02}.svg" + (f", {delay}" if delay else "") + "\n"
                pack.writestr(zipfile.ZipInfo("meta.hl"), meta + "".join(f"define_override = {other}\n" for other in others))
            for other in others:
                if not (folder / "cursors" / other).exists():
                    (folder / "cursors" / other).symlink_to(shape)
    (folder / "manifest.hl").write_text(f"name = {name}\ndescription = {ABOUT[name]}\nversion = 1\ncursors_directory = hyprcursors\n")
    (folder / "index.theme").write_text(f"[Icon Theme]\nName={name}\nComment={ABOUT[name]}\n")
    if licence:
        (folder / "LICENSE").write_text(licence)


def main():
    own = pointers.HERE / "own"
    own.mkdir(exist_ok=True)
    for name, source in (("Muda-Fluent", fluent), ("Muda-Dots", dots)):
        if sys.argv[1:] and name not in sys.argv[1:]:
            continue
        with tempfile.TemporaryDirectory() as temp, tempfile.TemporaryDirectory() as made:
            folder = Path(made) / name
            theme(name, *source(temp), folder)
            pointers.draw(folder, pointers.HERE / "previews" / f"{name}.png")
            with tarfile.open(own / f"{name}.tar.xz", "w:xz", preset=9) as tar:
                tar.add(folder, name, filter=lambda i: i.replace(deep=False, mtime=0, uid=0, gid=0, uname="", gname=""))


if __name__ == "__main__":
    main()
