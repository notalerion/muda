#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Pictures and text from the screen. Nothing leaves this computer.
#   snip.py image "X,Y WxH" [SHAPE]                   saves it, prints the path and holds the clipboard; SHAPE:
#                                                     points inside the area as JSON, the rest is clear
#   snip.py keep PICTURE                              the same with a picture that is there, which then goes
#   snip.py copy PICTURE                              into the clipboard
#   snip.py open PICTURE                              in the program that marks up pictures
#   snip.py text PICTURE X Y W H                      parts 0-1 of the picture; prints the lines found
#                                                     as JSON and deletes the picture
#   snip.py copytext "X,Y WxH" | PICTURE              the letters of that part of the screen, or of a picture
#                                                     that is then deleted, into the clipboard, and a
#                                                     note that says how many lines
import csv
import ctypes
import errno
import io
import json
import os
import shutil
import signal
import subprocess
import sys
import time
from pathlib import Path

sys.path.insert(0, os.environ.get("MUDA_MODULES_ROOT") or str(Path(__file__).resolve().parents[3] / "modules"))
import hooks  # noqa: E402

PR_SET_PDEATHSIG = 1


def die_with_parent(parent_pid):
    try:
        libc = ctypes.CDLL("libc.so.6")
        libc.prctl(PR_SET_PDEATHSIG, signal.SIGTERM, 0, 0, 0)
    except OSError:
        pass
    if os.getppid() != parent_pid:
        os._exit(0)


def open_editor(file):
    editor = ["satty", "--filename", file] if shutil.which("satty") else ["xdg-open", file]
    run_app = Path(__file__).resolve().parents[2] / "assets" / "run-app.sh"
    cmd = [str(run_app), *editor] if run_app.is_file() else editor
    subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)


def note(title, text, *more):
    return subprocess.run(["notify-send", "-a", "Snipping Tool", "-i", "camera-photo", *more, title, text], capture_output=True, text=True).stdout.strip()


def folder():
    try:
        base = subprocess.run(["xdg-user-dir", "PICTURES"], capture_output=True, text=True).stdout.strip()
    except OSError:
        base = ""
    # Without a folder of its own xdg-user-dir names the home folder
    return (Path(base) if base and Path(base) != Path.home() else Path.home() / "Pictures") / "Screenshots"


def become_clipboard(file):
    with open(file, "rb") as data, open(os.devnull, "wb") as nothing:
        os.dup2(data.fileno(), 0)
        os.dup2(nothing.fileno(), 1)
        os.dup2(nothing.fileno(), 2)
    for number in (signal.SIGPIPE, signal.SIGXFSZ):
        signal.signal(number, signal.SIG_DFL)
    os.execvp("wl-copy", ["wl-copy", "--foreground", "-t", "image/png"])


def copy(file):
    die_with_parent(os.getppid())
    become_clipboard(file)


def grab(area):
    return subprocess.run(["grim", "-g", area, "-"], capture_output=True, check=True).stdout


def cut_out(shot, area, shape):
    from PIL import Image, ImageDraw

    width, height = (int(v) for v in area.split()[1].split("x"))
    with Image.open(io.BytesIO(shot)) as opened:
        picture = opened.convert("RGBA")
    # Four times as large, so that the edge gets smooth
    mask = Image.new("L", (picture.width * 4, picture.height * 4))
    ImageDraw.Draw(mask).polygon([(x * mask.width / width, y * mask.height / height) for x, y in shape], fill=255)
    clear = Image.new("RGBA", picture.size)
    clear.paste(picture, mask=mask.resize(picture.size, Image.Resampling.LANCZOS))
    out = io.BytesIO()
    clear.save(out, "PNG")
    return out.getvalue()


def image(area, shape):
    die_with_parent(os.getppid())
    shot = grab(area)
    keep(cut_out(shot, area, shape) if shape else shot)


def keep(shot, source=None):
    file = hooks.reserve(folder() / time.strftime("Screenshot %Y-%m-%d %H%M%S.png"))
    file.write_bytes(shot)
    del shot
    if source:
        Path(source).unlink(missing_ok=True)
    if not shutil.which("wl-copy"):
        raise FileNotFoundError(errno.ENOENT, os.strerror(errno.ENOENT), "wl-copy")
    print(file, flush=True)
    become_clipboard(file)


# What tesseract calls the languages that it names in another way than the system
TESSERACT = {"en": "eng", "es": "spa", "pt": "por", "fr": "fra", "de": "deu", "it": "ita", "nl": "nld", "ca": "cat", "gl": "glg", "eu": "eus", "pl": "pol", "ru": "rus", "uk": "ukr", "tr": "tur"}


def languages():
    found = subprocess.run(["tesseract", "--list-langs"], capture_output=True, text=True).stdout.split("\n")[1:]
    mine = next((os.environ[k] for k in ("LC_ALL", "LC_MESSAGES", "LANG") if os.environ.get(k)), "")
    first = TESSERACT.get(mine[:2].lower())
    return sorted((v.strip() for v in found if v.strip() and v.strip() != "osd"), key=lambda v: v != first)


def taken(file):
    try:
        return Path(file).read_bytes()
    finally:
        Path(file).unlink(missing_ok=True)


def grey(shot):
    from PIL import Image

    with Image.open(io.BytesIO(shot)) as opened:
        return opened.convert("L")


def text(file, x, y, w, h):
    print(json.dumps(lines_of(grey(taken(file)), x, y, w, h)))


def copy_text(what):
    whole = grey(taken(what) if what.startswith("/") else grab(what))
    said = note("Reading the text", "This can take a while", "-p") if whole.width * whole.height > LARGE else ""
    instead = ["-r", said] if said else []
    found = [line["text"] for line in lines_of(whole, 0, 0, 1, 1)]
    if not found:
        note("No text found", "Nothing was copied", *instead)
        return
    subprocess.run(["wl-copy", "--type", "text/plain;charset=utf-8"], input="\n".join(found).encode(), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True)
    note("Text copied", "1 line" if len(found) == 1 else f"{len(found)} lines", *instead)


LARGE = 1_500_000  # pixels: most of a screen, which can take tesseract half a minute


def lines_of(whole, x, y, w, h):
    from PIL import Image

    left, top = round(x * whole.width), round(y * whole.height)
    part = whole.crop((left, top, round((x + w) * whole.width), round((y + h) * whole.height)))
    # Letters of a screen are small for tesseract; in a large part twice the size finds more than three times, and sooner
    zoom = 2 if part.width * part.height > LARGE else 3
    data = io.BytesIO()
    part.resize((part.width * zoom, part.height * zoom), Image.Resampling.LANCZOS).save(data, "PNG")
    run = subprocess.run(["tesseract", "-", "-", "-l", "+".join(languages()) or "eng", "--psm", "11" if part.height > 60 else "7", "tsv"], input=data.getvalue(), capture_output=True, check=True)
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
    return out


def main(args):
    if args[0] == "text":
        text(args[1], *(float(v) for v in args[2:6]))
    elif args[0] == "copy":
        copy(args[1])
    elif args[0] == "open":
        open_editor(args[1])
    elif args[0] == "copytext":
        try:
            copy_text(args[1])
        except (OSError, ImportError, subprocess.CalledProcessError) as error:
            note("The text could not be read", os.path.basename(str(getattr(error, "filename", "") or "")) or type(error).__name__)
            raise
    elif args[0] in ("image", "keep"):
        try:
            if args[0] == "keep":
                die_with_parent(os.getppid())
                keep(Path(args[1]).read_bytes(), args[1])
            else:
                image(args[1], json.loads(args[2]) if len(args) > 2 else None)
        except (OSError, ImportError, subprocess.CalledProcessError) as error:
            note("The screenshot could not be taken", os.path.basename(str(getattr(error, "filename", "") or "")) or type(error).__name__)
            raise


main(sys.argv[1:])
