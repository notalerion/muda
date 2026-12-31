#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Pictures and text from the screen. Nothing leaves this computer.
#   snip.py image "X,Y WxH" [--edit] [--card] [--shape JSON]   saves, copies and shows a note; the shape is a
#                                                     list of points inside the area, the rest is clear
#                                                     It prints the path. --card: no note and no editor
#   snip.py copy PICTURE                              into the clipboard
#   snip.py text PICTURE X Y W H                      parts 0-1 of the picture; prints the lines found
#                                                     as JSON and deletes the picture
#   snip.py copytext "X,Y WxH" | PICTURE              the letters of that part of the screen, or of a picture
#                                                     that is then deleted, into the clipboard, and a
#                                                     note that says how many lines
import csv
import ctypes
import io
import json
import os
import select
import shutil
import signal
import subprocess
import sys
import time
from pathlib import Path

PR_SET_PDEATHSIG = 1


def die_with_parent(parent_pid):
    try:
        libc = ctypes.CDLL("libc.so.6")
        libc.prctl(PR_SET_PDEATHSIG, signal.SIGTERM, 0, 0, 0)
    except OSError:
        pass
    if os.getppid() != parent_pid:
        os._exit(0)


def spawn_editor(editor):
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
    path = (Path(base) if base and Path(base) != Path.home() else Path.home() / "Pictures") / "Screenshots"
    path.mkdir(parents=True, exist_ok=True)
    return path


def stop_proc(proc):
    if proc and proc.poll() is None:
        proc.terminate()
        try:
            proc.wait(timeout=0.5)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()


def put_in_clipboard(file, **more):
    # --foreground keeps clipboard ownership in this child; it exits as soon as anything else is copied.
    me = os.getpid()
    with open(file, "rb") as data:
        return subprocess.Popen(
            ["wl-copy", "--foreground", "-t", "image/png"],
            stdin=data,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            preexec_fn=lambda: die_with_parent(me),
            **more,
        )


def copy(file):
    die_with_parent(os.getppid())
    put_in_clipboard(file).wait()


def image(area, edit, shape, card):
    shell_pid = os.getppid()
    die_with_parent(shell_pid)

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

    editor = ["satty", "--filename", str(file)] if shutil.which("satty") else ["xdg-open", str(file)]
    me = os.getpid()
    copy_r, copy_w = os.pipe()
    copy_proc = None
    note_proc = None

    def cleanup(*_):
        stop_proc(note_proc)
        stop_proc(copy_proc)
        sys.exit(0)

    signal.signal(signal.SIGTERM, cleanup)
    signal.signal(signal.SIGINT, cleanup)

    try:
        copy_proc = put_in_clipboard(file, pass_fds=(copy_w,))
        os.close(copy_w)
        copy_w = -1

        print(file, flush=True)
        if card:
            copy_proc.wait()
            return

        if edit:
            spawn_editor(editor)
            copy_proc.wait()
            return

        note_proc = subprocess.Popen(
            [
                "notify-send", "-a", "Snipping Tool",
                "-i", str(file), "-h", f"string:image-path:{file}",
                "--action=default=Open",
                "Screenshot copied to clipboard and saved",
                "Select here to mark up and share the image",
            ],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            preexec_fn=lambda: die_with_parent(me),
        )
        note_fd = note_proc.stdout.fileno()
        note_out = bytearray()
        watching = [copy_r, note_fd]

        while watching:
            ready, _, _ = select.select(watching, [], [])
            if note_fd in ready:
                chunk = os.read(note_fd, 256)
                if chunk:
                    note_out.extend(chunk)
                else:
                    watching.remove(note_fd)
                    note_proc.wait()
                    if note_out.decode("utf-8", "replace").strip() == "default":
                        spawn_editor(editor)
            if copy_r in ready and not os.read(copy_r, 64):
                # Another item took the clipboard (or wl-copy ended): stop waiting on the notification too.
                copy_proc.wait()
                break
    finally:
        if copy_w >= 0:
            os.close(copy_w)
        os.close(copy_r)
        stop_proc(note_proc)
        stop_proc(copy_proc)


# What tesseract calls the languages that it names in another way than the system
TESSERACT = {"en": "eng", "es": "spa", "pt": "por", "fr": "fra", "de": "deu", "it": "ita", "nl": "nld", "ca": "cat", "gl": "glg", "eu": "eus", "pl": "pol", "ru": "rus", "uk": "ukr", "tr": "tur"}


def languages():
    found = subprocess.run(["tesseract", "--list-langs"], capture_output=True, text=True).stdout.split("\n")[1:]
    mine = next((os.environ[k] for k in ("LC_ALL", "LC_MESSAGES", "LANG") if os.environ.get(k)), "")
    first = TESSERACT.get(mine[:2].lower())
    return sorted((v.strip() for v in found if v.strip() and v.strip() != "osd"), key=lambda v: v != first)


def text(file, x, y, w, h):
    from PIL import Image

    try:
        with Image.open(file) as opened:
            whole = opened.convert("L")
    finally:
        Path(file).unlink(missing_ok=True)
    print(json.dumps(lines_of(whole, x, y, w, h)))


def copy_text(what):
    from PIL import Image

    if what.startswith("/"):
        shot = Path(what).read_bytes()
        Path(what).unlink()
    else:
        shot = subprocess.run(["grim", "-g", what, "-"], capture_output=True, check=True).stdout
    with Image.open(io.BytesIO(shot)) as opened:
        whole = opened.convert("L")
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
    elif args[0] == "copytext":
        try:
            copy_text(args[1])
        except (OSError, ImportError, subprocess.CalledProcessError) as error:
            note("The text could not be read", os.path.basename(str(getattr(error, "filename", "") or "")) or type(error).__name__)
            raise
    elif args[0] == "image":
        try:
            image(args[1], "--edit" in args, json.loads(args[args.index("--shape") + 1]) if "--shape" in args else None, "--card" in args)
        except (OSError, ImportError, subprocess.CalledProcessError) as error:
            note("The screenshot could not be taken", os.path.basename(str(getattr(error, "filename", "") or "")) or type(error).__name__)
            raise


main(sys.argv[1:])
