#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""The installed fonts; adding and removing those of the user.

  fonts.py list               { ok, fonts: [{ family, faces, own, file }], standIns: [{ family, by }] }: by has the widths of
                              a font of documents that is not here
  fonts.py info FAMILY        { ok, faces: [{ style, full, file, version, maker, designer, copyright, license, own }] }
  fonts.py look FILE COLOUR TEXT   { ok, title, installed, picture }: installed when every face in the file is here, by family and
                              style; picture is a PNG in base64, twice as large as it is shown. The file is read in a cage
  fonts.py install FILE...    copies them to the user's font folder: { ok, added: [family], error }
  fonts.py remove FAMILY      only files in the user's own folders; they go to the Recycle Bin

Fontconfig (fc-list, fc-match, fc-scan, fc-cache). Nothing is overwritten and nothing of the system is touched.
"""

import base64
import filecmp
import html
import os
import shutil
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(os.path.realpath(__file__)).parents[3]
sys.path.insert(0, str(Path(os.environ.get("MUDA_MODULES_ROOT") or ROOT / "modules")))
import cage  # noqa: E402
import hooks  # noqa: E402

HOME = Path.home()
LARGEST_FILE, LARGEST_DRAWN, LARGEST_LIST, LARGEST_PICTURE = 256 << 20, 64 << 20, 1 << 20, 4 << 20
WIDTH, DPI, TALLEST = 1024, 144, 4096
FONT_FOLDERS = ("/etc/fonts", "/var/cache/fontconfig")
TARGET = Path(os.environ.get("XDG_DATA_HOME") or HOME / ".local/share") / "fonts"
OWN = (TARGET, HOME / ".fonts")
ENDINGS = (".ttf", ".otf", ".ttc", ".otc")
STAND_INS = {"Calibri": "Carlito", "Cambria": "Caladea", "Arial": "Liberation Sans", "Times New Roman": "Liberation Serif", "Courier New": "Liberation Mono"}
FORMAT = "%{family[0]}\t%{style[0]}\t%{fullname[0]}\t%{index}\t%{file}\n"


def rows_of(said):
    rows = [line.split("\t", 4) for line in said.splitlines()]
    return [r for r in rows if len(r) == 5 and r[0]]


def fc(*args):
    return rows_of(subprocess.run(args, capture_output=True, text=True, errors="replace").stdout)


def is_own(path):
    return any(str(path).startswith(f"{folder}/") for folder in OWN)


def every():
    return fc("fc-list", "--format", FORMAT)


def stand_ins():
    """What fontconfig answers, not what it should: the real font, or a rule of the user, wins"""
    answers = {family: subprocess.run(["fc-match", "--format", "%{family[0]}", family], capture_output=True, text=True, errors="replace").stdout for family in STAND_INS}
    return [{"family": family, "by": by} for family, by in STAND_INS.items() if answers[family] == by]


def fonts():
    found = {}
    for family, style, _full, _index, path in every():
        # The bitmap and Type 1 fonts of old programs cannot be shown
        if not path.lower().endswith(ENDINGS):
            continue
        entry = found.setdefault(family, {"family": family, "styles": set(), "own": False, "file": path})
        entry["styles"].add(style)
        entry["own"] = entry["own"] or is_own(path)
        if style in ("Regular", "Book", "Roman"):
            entry["file"] = path
    out = [{"family": e["family"], "faces": len(e["styles"]), "own": e["own"], "file": e["file"]} for e in found.values()]
    return {"ok": True, "fonts": sorted(out, key=lambda e: e["family"].lower()), "standIns": stand_ins()}


def names(path, index):
    """What the font says about itself: the `name` table, {number: text}."""
    try:
        data = Path(path).read_bytes()
        start = struct.unpack_from(">I", data, 12 + 4 * index)[0] if data[:4] == b"ttcf" else 0
        for i in range(struct.unpack_from(">H", data, start + 4)[0]):
            tag, _sum, offset, _length = struct.unpack_from(">4sIII", data, start + 12 + 16 * i)
            if tag == b"name":
                break
        else:
            return {}
        count, texts = struct.unpack_from(">HH", data, offset + 2)
        out = {}
        for i in range(count):
            platform, _enc, language, number, length, at = struct.unpack_from(">6H", data, offset + 6 + 12 * i)
            raw = data[offset + texts + at:offset + texts + at + length]
            if platform == 3 and language == 0x409:
                out[number] = raw.decode("utf-16-be", "replace")
            elif platform == 1 and language == 0:
                out.setdefault(number, raw.decode("mac-roman", "replace"))
        return {k: v.replace("\0", "").strip()[:1500] for k, v in out.items()}
    except (OSError, struct.error):
        return {}


def info(family):
    faces, seen = [], {}
    # The user's own first: programs take those, and they can be removed
    for name, style, full, index, path in sorted(every(), key=lambda r: not is_own(r[4])):
        if name != family or style in seen:
            continue
        seen[style] = path
        # The upper half of the number is the instance of a variable font
        said = names(path, int(index or 0) & 0xFFFF)
        faces.append({"style": style, "full": full or said.get(4, ""), "file": path, "version": said.get(5, ""), "maker": said.get(8, ""),
                      "designer": said.get(9, ""), "copyright": said.get(0, ""), "license": said.get(13, ""), "own": is_own(path)})
    faces.sort(key=lambda f: (f["style"] not in ("Regular", "Book", "Roman"), f["style"]))
    return {"ok": True, "family": family, "faces": faces}


def faces_in(path):
    """Read in a cage: a broken font meets no other program before it is known to be one"""
    if not os.path.isfile(path) or os.path.getsize(path) > LARGEST_FILE:
        return []
    said = cage.said_of(path, "fc-scan", "--format", FORMAT, "/in", most=LARGEST_LIST, folders=FONT_FOLDERS)
    return [(family, style) for family, style, *_ in rows_of(said.decode("utf-8", "replace"))]


def fits_the_window(picture):
    if len(picture) < 24 or not picture.startswith(b"\x89PNG\r\n\x1a\n"):
        return False
    width, height = struct.unpack_from(">II", picture, 16)
    return width <= 2 * WIDTH and height <= TALLEST


def look(path, colour, text):
    faces = faces_in(path)
    if not faces:
        return {"ok": False}
    lines = [(32, "AaBbCcDdEeFfGg"), (18, "ABCDEFGHIJKLMNOPQRSTUVWXYZ abcdefghijklmnopqrstuvwxyz 0123456789 .,;:!?&@€"), (14, text), (24, text)]
    letters = "\n".join(f'<span foreground="{html.escape(colour)}" size="{size}pt">{html.escape(line)}</span>' for size, line in lines)
    draw = ["vips", "text", ".png", letters, "--rgba", "--font", ", ".join(faces[0]), "--fontfile", "/in", "--width", str(WIDTH), "--dpi", str(DPI), "--spacing", "12"]
    drawn = cage.said_of(path, *draw, most=LARGEST_PICTURE, folders=FONT_FOLDERS) if os.path.getsize(path) <= LARGEST_DRAWN else b""
    here = {(family, style) for family, style, *_ in every()}
    return {"ok": True, "title": " ".join(faces[0]), "installed": here.issuperset(faces),
            "picture": base64.b64encode(drawn).decode() if fits_the_window(drawn) else ""}


def install(*paths):
    added, bad = [], []
    for path in map(Path, paths):
        fits = path.suffix.lower() in ENDINGS and path.is_file() and path.stat().st_size <= LARGEST_FILE
        found = kept(path) if fits else []
        if found:
            added.append(found[0][0])
        else:
            bad.append(path.name)
    if added:
        subprocess.run(["fc-cache", str(TARGET)], capture_output=True)
    return {"ok": not bad, "added": added, "error": "bad" if bad else "", "names": bad}


def kept(path):
    """The copy is what is checked, so that nobody can put another file in its place meanwhile"""
    TARGET.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".muda-", dir=TARGET) as folder:
        part = Path(folder) / "font"
        shutil.copyfile(path, part)
        found = faces_in(part)
        target, n = TARGET / path.name, 1
        while os.path.lexists(target) and not (target.is_file() and filecmp.cmp(part, target, shallow=False)):
            n += 1
            target = TARGET / f"{path.stem} ({n}){path.suffix}"
        if found and not target.exists():
            part.replace(target)
        return found


def remove(family):
    files = {path for name, _style, _full, _index, path in every() if name == family and is_own(path)}
    if not files:
        raise OSError("system")
    try:
        hooks.to_bin(*sorted(files))
    finally:
        subprocess.run(["fc-cache", *(str(f) for f in OWN if f.is_dir())], capture_output=True)


if __name__ == "__main__":
    hooks.serve({"list": fonts, "info": info, "look": look, "install": install, "remove": remove})
