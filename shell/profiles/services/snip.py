#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Pictures and text from the screen. Nothing leaves this computer.
#   snip.py image "X,Y WxH" SHAPE FOLDER USUAL [--loose]
#                                                     saves it, prints the path and holds the clipboard; SHAPE:
#                                                     points inside the area as JSON, the rest is clear, or ""
#                                                     USUAL: the folder that is taken while FOLDER cannot be used
#                                                     --loose: a picture nobody asked to keep, gone after a day
#   snip.py keep PICTURE FOLDER USUAL [--loose]       the same with a picture that is there, which then goes
#   snip.py long PPM FOLDER USUAL [--loose] [--unsure]  the same with one that muda-core joined; --unsure: its name says
#                                                     that a part may be missing
#   snip.py open PICTURE                              in the program that marks up pictures
#   snip.py text PICTURE X Y W H                      parts 0-1 of the picture; prints { lines, codes, reader }
#                                                     and deletes the picture; reader: codes can be read here
#   snip.py freeze SCREENS                            every screen as it is now, into files; SCREENS: JSON
#                                                     [{name, x, y, width, height}], printed with `file` in each
#   snip.py thaw SCREENS                              deletes them
#                                                     --still SCREENS, with image and copytext: the part is cut
#                                                     from these, not from the screen, and they go
#   snip.py copytext "X,Y WxH" | PICTURE              the letters of that part of the screen, or of a picture
#                                                     that is then deleted, into the clipboard, and a
#                                                     note that says how many lines; prints { codes } as soon
#                                                     as there are some, and { reader, nothing } at the end
import csv
import ctypes
import errno
import html
import io
import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

sys.path.insert(0, os.environ.get("MUDA_MODULES_ROOT") or str(Path(__file__).resolve().parents[3] / "modules"))
import codes  # noqa: E402
import hooks  # noqa: E402

PR_SET_PDEATHSIG = 1


def die_with_parent():
    parent = os.getppid()
    try:
        libc = ctypes.CDLL("libc.so.6")
        libc.prctl(PR_SET_PDEATHSIG, signal.SIGTERM, 0, 0, 0)
    except OSError:
        pass
    if os.getppid() != parent:
        os._exit(0)


def open_editor(file):
    editor = ["satty", "--filename", file] if shutil.which("satty") else ["xdg-open", file]
    run_app = Path(__file__).resolve().parents[2] / "assets" / "run-app.sh"
    cmd = [str(run_app), *editor] if run_app.is_file() else editor
    subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)


def note(title, text, *more):
    return subprocess.run(["notify-send", "-a", "Snipping Tool", "-i", "camera-photo", "-h", "boolean:x-muda:true", *more, title, text], capture_output=True, text=True).stdout.strip()


def become_clipboard(file):
    with open(file, "rb") as data, open(os.devnull, "wb") as nothing:
        os.dup2(data.fileno(), 0)
        os.dup2(nothing.fileno(), 1)
        os.dup2(nothing.fileno(), 2)
    for number in (signal.SIGPIPE, signal.SIGXFSZ):
        signal.signal(number, signal.SIG_DFL)
    os.execvp("wl-copy", ["wl-copy", "--foreground", "-t", "image/png"])


def png(picture):
    out = io.BytesIO()
    picture.save(out, "PNG")
    return out.getvalue()


STILL = "muda-still-"


def freeze(screens):
    runtime = Path(os.environ["XDG_RUNTIME_DIR"])
    for left_over in runtime.glob(f"{STILL}*"):
        shutil.rmtree(left_over, ignore_errors=True)
    folder = Path(tempfile.mkdtemp(prefix=STILL, dir=runtime))
    stills = [{**screen, "file": str(folder / f"{number}.ppm")} for number, screen in enumerate(screens)]
    runs = [subprocess.Popen(["grim", "-t", "ppm", "-o", still["name"], still["file"]]) for still in stills]
    if any([run.wait() for run in runs]):
        shutil.rmtree(folder)
        sys.exit("grim gave no picture")
    print(json.dumps(stills))


def thaw(stills):
    for folder in {Path(still["file"]).parent for still in stills}:
        if folder.name.startswith(STILL):
            shutil.rmtree(folder, ignore_errors=True)


def cut_from(stills, area):
    from PIL import Image

    place, size = area.split()
    left, top = (int(v) for v in place.split(","))
    width, height = (int(v) for v in size.split("x"))
    pictures = []
    for still in stills:
        x1, y1 = max(left, still["x"]), max(top, still["y"])
        x2, y2 = min(left + width, still["x"] + still["width"]), min(top + height, still["y"] + still["height"])
        if x1 >= x2 or y1 >= y2:
            continue
        with Image.open(still["file"]) as opened:
            own = opened.width / still["width"]
            part = opened.crop(tuple(round(v * own) for v in (x1 - still["x"], y1 - still["y"], x2 - still["x"], y2 - still["y"])))
        pictures.append((own, part, x1 - left, y1 - top, x2 - left, y2 - top))
    scale = max(own for own, *_ in pictures)
    whole = Image.new("RGBA", (round(width * scale), round(height * scale)))
    for own, part, x1, y1, x2, y2 in pictures:
        box = tuple(round(v * scale) for v in (x1, y1, x2, y2))
        room = (box[2] - box[0], box[3] - box[1])
        whole.paste(part if part.size == room else part.resize(room, Image.Resampling.LANCZOS), box[:2])
    return png(whole)


def grab(area, stills):
    if stills:
        try:
            return cut_from(stills, area)
        finally:
            thaw(stills)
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
    return png(clear)


def image(area, shape, folder, usual, stills):
    shot = grab(area, stills)
    keep(cut_out(shot, area, shape) if shape else shot, folder, usual)


UNSURE = " (a part may be missing)"


def written(shot, folder, more):
    file = hooks.reserve(folder / (time.strftime("Screenshot %Y-%m-%d %H%M%S") + more + ".png"))
    try:
        file.write_bytes(shot)
    except OSError:
        file.unlink(missing_ok=True)
        raise
    return file


def saved(shot, folder, usual, more):
    there = hooks.place(folder, usual, len(shot))
    try:
        return written(shot, there, more)
    except OSError:
        if there == usual:
            raise
        return written(shot, hooks.place(usual, usual, 0), more)


def forget_old(folder):
    for file in folder.glob("Screenshot *.png"):
        if file.stat().st_mtime < time.time() - DAY:
            file.unlink(missing_ok=True)


DAY = 24 * 60 * 60


def keep(shot, folder, usual, source=None, more=""):
    file = saved(shot, folder, usual, more)
    del shot
    if file.parent != folder:
        note("The folder for screenshots cannot be used", html.escape(f"{folder} is gone, full or read only. The picture is in {usual}", quote=False))
    if source:
        hooks.on_disk(file)
        Path(source).unlink(missing_ok=True)
    if not shutil.which("wl-copy"):
        raise FileNotFoundError(errno.ENOENT, os.strerror(errno.ENOENT), "wl-copy")
    print(file, flush=True)
    become_clipboard(file)


def as_png(file):
    from PIL import Image

    try:
        with Image.open(file) as opened:
            return png(opened)
    finally:
        Path(file).unlink(missing_ok=True)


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


def part_of(whole, x, y, w, h):
    left, top = round(x * whole.width), round(y * whole.height)
    return left, top, whole.crop((left, top, round((x + w) * whole.width), round((y + h) * whole.height)))


def text(file, x, y, w, h):
    whole = grey(taken(file))
    left, top, part = part_of(whole, x, y, w, h)
    found = codes.found_in(part)
    whole.paste(codes.without(part, [box for _, box in found]), (left, top))
    lines = lines_of(whole, x, y, w, h)
    print(json.dumps({"lines": lines, "codes": codes.told(text for text, _ in found), "reader": codes.ready(), "nothing": not lines}))


def copy_text(what, stills):
    whole = grey(taken(what) if what.startswith("/") else grab(what, stills))
    seen = codes.found_in(whole)
    told = codes.told(text for text, _ in seen)
    if told:
        print(json.dumps({"codes": told}), flush=True)
        whole = codes.without(whole, [box for _, box in seen])
    said = note("Reading the text", "This can take a while", "-p") if whole.width * whole.height > LARGE else ""
    instead = ["-r", said] if said else []
    found = [line["text"] for line in lines_of(whole, 0, 0, 1, 1)]
    print(json.dumps({"reader": codes.ready(), "nothing": not found}), flush=True)
    if not found:
        if not told or said:
            note("No other text found" if told else "No text found", "Nothing was copied", *instead)
        return
    subprocess.run(["wl-copy", "--type", "text/plain;charset=utf-8"], input="\n".join(found).encode(), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True)
    note("Text copied", "1 line" if len(found) == 1 else f"{len(found)} lines", *instead)


LARGE = 1_500_000  # pixels: most of a screen, which can take tesseract half a minute


def lines_of(whole, x, y, w, h):
    from PIL import Image

    left, top, part = part_of(whole, x, y, w, h)
    # Letters of a screen are small for tesseract; in a large part twice the size finds more than three times, and sooner
    zoom = 2 if part.width * part.height > LARGE else 3
    large = png(part.resize((part.width * zoom, part.height * zoom), Image.Resampling.LANCZOS))
    run = subprocess.run(["tesseract", "-", "-", "-l", "+".join(languages()) or "eng", "--psm", "11" if part.height > 60 else "7", "tsv"], input=large, capture_output=True, check=True)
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
    stills = json.loads(args[args.index("--still") + 1]) if "--still" in args else []
    if args[0] == "text":
        text(args[1], *(float(v) for v in args[2:6]))
    elif args[0] == "freeze":
        freeze(json.loads(args[1]))
    elif args[0] == "thaw":
        thaw(json.loads(args[1]))
    elif args[0] == "open":
        open_editor(args[1])
    elif args[0] == "copytext":
        try:
            copy_text(args[1], stills)
        except (OSError, ImportError, subprocess.CalledProcessError) as error:
            note("The text could not be read", os.path.basename(str(getattr(error, "filename", "") or "")) or type(error).__name__)
            raise
    elif args[0] in ("image", "keep", "long"):
        folder, usual = (Path(each) for each in (args[3:5] if args[0] == "image" else args[2:4]))
        die_with_parent()
        try:
            if "--loose" in args:
                forget_old(folder)
            if args[0] == "keep":
                keep(Path(args[1]).read_bytes(), folder, usual, args[1], UNSURE if UNSURE in args[1] else "")
            elif args[0] == "long":
                keep(as_png(args[1]), folder, usual, more=UNSURE if "--unsure" in args else "")
            else:
                image(args[1], json.loads(args[2]) if args[2] else None, folder, usual, stills)
        except (OSError, ImportError, subprocess.CalledProcessError) as error:
            note("The picture could not be saved" if args[0] == "keep" else "The screenshot could not be taken", os.path.basename(str(getattr(error, "filename", "") or "")) or type(error).__name__)
            raise


main(sys.argv[1:])
