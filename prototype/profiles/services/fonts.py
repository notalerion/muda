#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""The installed fonts; adding and removing those of the user.

  fonts.py list               { ok, fonts: [{ family, faces, own, file }] }
  fonts.py info FAMILY        { ok, faces: [{ style, full, file, version, maker, designer, copyright, license, own }] }
  fonts.py install FILE...    copies them to the user's font folder: { ok, added: [family], error }
  fonts.py remove FAMILY      only files in the user's own folders; they go to the Recycle Bin

Fontconfig (fc-list, fc-scan, fc-cache). Nothing is overwritten and nothing of the system is touched.
Same file in shell/profiles/services and prototype/profiles/services.
"""

import filecmp
import json
import os
import shutil
import struct
import subprocess
import sys
from pathlib import Path

HOME = Path.home()
TARGET = Path(os.environ.get("XDG_DATA_HOME") or HOME / ".local/share") / "fonts"
OWN = (TARGET, HOME / ".fonts")
ENDINGS = (".ttf", ".otf", ".ttc", ".otc")
FORMAT = "%{family[0]}\t%{style[0]}\t%{fullname[0]}\t%{index}\t%{file}\n"


def fc(*args):
    done = subprocess.run(args, capture_output=True, text=True, errors="replace")
    rows = [line.split("\t", 4) for line in done.stdout.splitlines()]
    return [r for r in rows if len(r) == 5 and r[0]]


def is_own(path):
    return any(str(path).startswith(f"{folder}/") for folder in OWN)


def every():
    return fc("fc-list", "--format", FORMAT)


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
    return {"ok": True, "fonts": sorted(out, key=lambda e: e["family"].lower())}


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


def install(*paths):
    added, bad = [], []
    for path in map(Path, paths):
        found = fc("fc-scan", "--format", FORMAT, str(path)) if path.suffix.lower() in ENDINGS and path.is_file() else []
        if not found:
            bad.append(path.name)
            continue
        TARGET.mkdir(parents=True, exist_ok=True)
        target, n = TARGET / path.name, 1
        while os.path.lexists(target) and not (target.is_file() and filecmp.cmp(path, target, shallow=False)):
            n += 1
            target = TARGET / f"{path.stem} ({n}){path.suffix}"
        if not target.exists():
            # Under another name first, so that no half font is ever read
            part = target.with_name(f".{target.name}.part")
            shutil.copyfile(path, part)
            part.replace(target)
        added.append(found[0][0])
    if added:
        subprocess.run(["fc-cache", str(TARGET)], capture_output=True)
    return {"ok": not bad, "added": added, "error": "bad" if bad else "", "names": bad}


def remove(family):
    files = {path for name, _style, _full, _index, path in every() if name == family and is_own(path)}
    if not files:
        raise OSError("system")
    done = subprocess.run(["gio", "trash", "--", *sorted(files)], capture_output=True, text=True)
    subprocess.run(["fc-cache", *(str(f) for f in OWN if f.is_dir())], capture_output=True)
    return {"ok": done.returncode == 0, "error": done.stderr.strip()}


if __name__ == "__main__":
    try:
        said = {"list": fonts, "info": info, "install": install, "remove": remove}[sys.argv[1]](*sys.argv[2:])
    except (OSError, ValueError, KeyError, TypeError, IndexError) as error:
        said = {"ok": False, "error": str(error)}
    print(json.dumps(said))
