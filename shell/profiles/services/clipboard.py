#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Clipboard history for the panel (Super+V). cliphist (GPL-3.0) keeps the copies.

  clipboard.py list             JSON: { ok, items: [{ key, kind, text, picture, pinned }] }, newest first
  clipboard.py copy KEY         put it in the clipboard
  clipboard.py paste KEY        the same, then press Ctrl+V in the active window
  clipboard.py pin|unpin|delete KEY
  clipboard.py clear            all but the pinned ones

The history is in the runtime folder, gone after logout. What is pinned is in the state folder,
readable only by the user. KEY is "history id:pin id"; one of the two may be empty.
Same file in shell/profiles/services and prototype/profiles/services.
"""

import concurrent.futures
import hashlib
import json
import os
import pathlib
import re
import subprocess
import sys
import time

RUNTIME = pathlib.Path(os.environ["XDG_RUNTIME_DIR"]) / "muda-clipboard"
CACHE = RUNTIME / "cache"
PINS = pathlib.Path(os.environ.get("XDG_STATE_HOME") or pathlib.Path.home() / ".local" / "state") / "muda" / "clipboard"
MAGIC = {b"\x89PNG": "image/png", b"\xff\xd8\xff": "image/jpeg", b"GIF8": "image/gif", b"BM": "image/bmp", b"RIFF": "image/webp"}
# These take Ctrl+V as a control character
TERMINALS = re.compile(r"kitty|foot|alacritty|konsole|xterm|wezterm|ghostty|terminal|terminator|tilix|ptyxis|\.console", re.I)


def cliphist(*args, data=None):
    done = subprocess.run(["cliphist", "-db-path", str(RUNTIME / "history.db"), "-max-items", "50", *args],
                          input=data, capture_output=True, timeout=10)
    if done.returncode:
        raise RuntimeError(done.stderr.decode(errors="replace").strip() or "cliphist failed")
    return done.stdout


def picture_type(data):
    kind = next((m for start, m in MAGIC.items() if data.startswith(start)), "")
    if kind == "image/webp" and data[8:12] != b"WEBP" or kind == "image/bmp" and b"\0" not in data[:32]:
        return ""
    return kind


def describe(data):
    mime = picture_type(data)
    text = "" if mime else data[:4000].decode(errors="replace").strip()[:600]
    return {"sha": hashlib.sha256(data).hexdigest()[:32], "mime": mime, "text": text}


def write(path, data):
    """Whole or not at all."""
    new = path.with_name(path.name + ".new")
    new.write_bytes(data)
    new.replace(path)


def history():
    """[(id, what it is)], newest first. Each entry is read once and remembered in the cache."""
    if not (RUNTIME / "history.db").exists():
        return []
    ids = [line.split(b"\t")[0].decode() for line in cliphist("list").splitlines() if re.match(rb"\d+\t", line)]
    CACHE.mkdir(exist_ok=True)
    for old in CACHE.iterdir():
        if old.name.split(".")[0] not in ids:
            old.unlink(missing_ok=True)

    def look(number):
        note = CACHE / (number + ".json")
        try:
            return number, json.loads(note.read_text())
        except (OSError, ValueError):
            pass
        data = cliphist("decode", number)
        about = describe(data)
        if about["mime"]:
            write(CACHE / (number + ".picture"), data)
        write(note, json.dumps(about).encode())
        return number, about

    with concurrent.futures.ThreadPoolExecutor(8) as pool:
        return list(pool.map(look, ids))


def pins():
    found = []
    for note in PINS.glob("*.json"):
        try:
            about = json.loads(note.read_text())
            if note.stem == about["sha"] and (PINS / (note.stem + ".data")).exists():
                found.append(about)
        except (OSError, ValueError, KeyError):
            continue
    return sorted(found, key=lambda about: -about.get("time", 0))


def items():
    kept = {about["sha"]: about for about in pins()}
    out = []
    for number, about in history():
        pin = about["sha"] if kept.pop(about["sha"], None) else ""
        out.append((number, pin, about, CACHE / (number + ".picture")))
    out += [("", sha, about, PINS / (sha + ".data")) for sha, about in kept.items()]
    return [{"key": f"{number}:{pin}:{about['sha']}", "kind": "image" if about["mime"] else "text", "text": about["text"],
             "picture": str(picture) if about["mime"] else "", "pinned": bool(pin)} for number, pin, about, picture in out]


def content(number, pin):
    return (PINS / (pin + ".data")).read_bytes() if pin else cliphist("decode", number)


def copy(number, pin):
    data = content(number, pin)
    # Its copy for later pastes stays behind and must not hold our output open
    subprocess.run(["wl-copy", "--type", picture_type(data) or "text/plain;charset=utf-8"], input=data,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True, timeout=10)


def press_paste():
    # The panel gives the keyboard back to the window when it closes
    time.sleep(0.15)
    window = json.loads(subprocess.run(["hyprctl", "-j", "activewindow"], capture_output=True, timeout=5).stdout or b"{}")
    if not window.get("address"):
        return
    mods = "CTRL SHIFT" if TERMINALS.search(window.get("class", "")) else "CTRL"
    subprocess.run(["hyprctl", "dispatch", 'hl.dsp.send_shortcut({ mods = "%s", key = "V", window = "activewindow" })' % mods],
                   stdout=subprocess.DEVNULL, timeout=5)


def forget_history(number):
    cliphist("delete", data=number.encode() + b"\t\n")


def unpin(pin):
    for end in (".json", ".data"):
        (PINS / (pin + end)).unlink(missing_ok=True)


def main(action, key="::"):
    if not re.fullmatch(r"\d*:(?:[0-9a-f]{32})?:(?:[0-9a-f]{32})?", key):
        raise RuntimeError("bad key")
    number, pin, sha = key.split(":")
    RUNTIME.mkdir(mode=0o700, exist_ok=True)
    if action == "list":
        return {"items": items()}
    if action == "clear":
        cliphist("wipe")
        return {"items": items()}
    if not number and not pin:
        raise RuntimeError("bad key")
    if number:
        # Copied again since the list was made, it has a new number
        number = next((n for n, about in history() if about["sha"] == sha), "")
        if not number and not pin:
            raise RuntimeError("no longer in the history")
    if action in ("copy", "paste"):
        copy(number, pin)
        if action == "paste":
            press_paste()
        return {}
    if action == "pin" and not pin:
        data = content(number, pin)
        about = describe(data)
        PINS.mkdir(mode=0o700, parents=True, exist_ok=True)
        write(PINS / (about["sha"] + ".data"), data)
        write(PINS / (about["sha"] + ".json"), json.dumps({**about, "time": time.time()}).encode())
    elif action == "unpin" and pin:
        if not number:
            cliphist("store", data=content(number, pin)) # stays until logout, like any other
        unpin(pin)
    elif action == "delete":
        if number:
            forget_history(number)
        if pin:
            unpin(pin)
    return {"items": items()}


if __name__ == "__main__":
    os.umask(0o077)
    try:
        print(json.dumps({"ok": True, **main(*sys.argv[1:3])}))
    except (OSError, RuntimeError, ValueError, TypeError, subprocess.SubprocessError) as error:
        print(json.dumps({"ok": False, "error": str(error)}))
        sys.exit(1)
