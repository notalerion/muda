#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Pictures and text from the screen. Nothing leaves this computer.
#   snip.py image "X,Y WxH" [--edit] [--shape JSON]   saves, copies and shows a note; the shape is a
#                                                     list of points inside the area, the rest is clear
#   snip.py text PICTURE X Y W H                      parts 0-1 of the picture; prints the lines found
#                                                     as JSON and deletes the picture
#   snip.py can-read                                  prints true when tesseract is there
import csv
import io
import json
import os
import shutil
import subprocess
import sys
import time
from pathlib import Path


def note(title, text, *more):
    return subprocess.run(["notify-send", "-a", "Snipping Tool", *more, title, text], capture_output=True, text=True).stdout.strip()


def folder():
    try:
        base = subprocess.run(["xdg-user-dir", "PICTURES"], capture_output=True, text=True).stdout.strip()
    except OSError:
        base = ""
    # Without a folder of its own xdg-user-dir names the home folder
    path = (Path(base) if base and Path(base) != Path.home() else Path.home() / "Pictures") / "Screenshots"
    path.mkdir(parents=True, exist_ok=True)
    return path


def image(area, edit, shape):
    where = folder()
    name = time.strftime("Screenshot %Y-%m-%d %H%M%S")
    file = where / f"{name}.png"
    number = 1
    while file.exists():
        number += 1
        file = where / f"{name} ({number}).png"
    subprocess.run(["grim", "-g", area, str(file)], check=True)
    if shape:
        from PIL import Image, ImageDraw

        width, height = (int(v) for v in area.split()[1].split("x"))
        with Image.open(file) as opened:
            picture = opened.convert("RGBA")
        # Four times as large, so that the edge gets smooth
        mask = Image.new("L", (picture.width * 4, picture.height * 4))
        ImageDraw.Draw(mask).polygon([(x * mask.width / width, y * mask.height / height) for x, y in shape], fill=255)
        clear = Image.new("RGBA", picture.size)
        clear.paste(picture, mask=mask.resize(picture.size, Image.Resampling.LANCZOS))
        clear.save(file)
    with open(file, "rb") as data:
        subprocess.run(["wl-copy", "-t", "image/png"], stdin=data)
    editor = ["satty", "--filename", str(file)] if shutil.which("satty") else ["xdg-open", str(file)]
    if edit:
        subprocess.Popen(editor, start_new_session=True)
    elif note("Screenshot copied to clipboard and saved", "Select here to mark up and share the image", "-i", str(file), "-h", f"string:image-path:{file}", "--action=default=Open") == "default":
        subprocess.Popen(editor, start_new_session=True)


def text(file, x, y, w, h):
    from PIL import Image

    try:
        with Image.open(file) as opened:
            whole = opened.convert("L")
    finally:
        Path(file).unlink(missing_ok=True)
    left, top = round(x * whole.width), round(y * whole.height)
    part = whole.crop((left, top, round((x + w) * whole.width), round((y + h) * whole.height)))
    # Letters of a screen are small for tesseract
    zoom = 3
    data = io.BytesIO()
    part.resize((part.width * zoom, part.height * zoom), Image.Resampling.LANCZOS).save(data, "PNG")
    found = subprocess.run(["tesseract", "--list-langs"], capture_output=True, text=True).stdout.split("\n")[1:]
    languages = [v.strip() for v in found if v.strip() and v.strip() != "osd"]
    run = subprocess.run(["tesseract", "-", "-", "-l", "+".join(languages) or "eng", "--psm", "11" if part.height > 60 else "7", "tsv"], input=data.getvalue(), capture_output=True, check=True)
    lines = {}
    for word in csv.DictReader(io.StringIO(run.stdout.decode()), delimiter="\t", quoting=csv.QUOTE_NONE):
        if word["level"] != "5" or float(word["conf"]) < 30 or not word["text"].strip():
            continue
        box = [int(word[k]) for k in ("left", "top", "width", "height")]
        lines.setdefault((word["block_num"], word["par_num"], word["line_num"]), []).append((box, word["text"]))
    out = []
    for words in lines.values():
        x1, y1 = min(b[0] for b, _ in words), min(b[1] for b, _ in words)
        x2, y2 = max(b[0] + b[2] for b, _ in words), max(b[1] + b[3] for b, _ in words)
        out.append({
            "x": (left + x1 / zoom) / whole.width, "y": (top + y1 / zoom) / whole.height,
            "w": (x2 - x1) / zoom / whole.width, "h": (y2 - y1) / zoom / whole.height,
            "text": " ".join(t for _, t in words)})
    print(json.dumps(out))


def main(args):
    if args[0] == "can-read":
        print("true" if shutil.which("tesseract") else "false")
    elif args[0] == "text":
        text(args[1], *(float(v) for v in args[2:6]))
    elif args[0] == "image":
        try:
            image(args[1], "--edit" in args, json.loads(args[args.index("--shape") + 1]) if "--shape" in args else None)
        except (OSError, ImportError, subprocess.CalledProcessError) as error:
            note("The screenshot could not be taken", os.path.basename(str(getattr(error, "filename", "") or "")) or type(error).__name__)
            raise


main(sys.argv[1:])
