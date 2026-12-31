# SPDX-License-Identifier: GPL-3.0-or-later
"""Files of the kernel, below /sys only.

  { "file": "/sys/class/leds/*::kbd_backlight/brightness", "text": "{level}" }

A part like name=asus stands for the folder whose file `name` says asus: /sys/class/hwmon/name=asus/fan1_input.
"order": a file such as multi_index; {rgb} is then written in the order it tells.
"""

import glob
import os
import pathlib
import re
import subprocess

from . import Failed

ROOT = os.environ.get("MUDA_DEVICES_ROOT", "").rstrip("/")  # a made-up machine


def places(pattern):
    if not pattern.startswith("/sys/") or ".." in pattern.split("/"):
        return []
    found = [ROOT + "/sys"]
    for part in pattern.split("/")[2:]:
        said = re.fullmatch(r"([a-z_]+)=(.+)", part)
        if said:
            found = [f for base in found for f in sorted(glob.glob(glob.escape(base) + "/*"))
                     if text(f"{f}/{said[1]}") == said[2]]
        elif glob.has_magic(part):
            found = [f for base in found for f in sorted(glob.glob(glob.escape(base) + "/" + part))]
        else:
            found = [f"{base}/{part}" for base in found if os.path.exists(f"{base}/{part}")]
    return found


def text(path):
    try:
        return pathlib.Path(path).read_text().strip()
    except (OSError, ValueError):
        return ""


def find(way):
    return [p[len(ROOT):] for p in places(way["file"])]


def there(way):
    return bool(places(way["file"]))


def light_name(path):
    """(leds, asus::kbd_backlight) for what systemd-logind may write for the user, else None"""
    parts = path[len(ROOT):].split("/")
    return (parts[3], parts[4]) if parts[1:3] == ["sys", "class"] and len(parts) == 6 and parts[3] in ("leds", "backlight") and parts[5] == "brightness" else None


def refused(way):
    for path in places(way["file"]):
        if not os.access(path, os.W_OK) and not light_name(path):
            return f"Only the administrator may write {path[len(ROOT):]}"
    return ""


def read(way):
    found = places(way["file"])
    if not found:
        raise Failed(f"{way['file']} is not there")
    return text(found[0])


def write(way):
    found = places(way["file"])
    if not found:
        raise Failed(f"{way['file']} is not there")
    value = str(way.get("text", ""))
    if way.get("order"):
        order = read({"file": way["order"]}).split() or ["red", "green", "blue"]
        colours = dict(zip(("red", "green", "blue"), value.split()))
        value = " ".join(colours.get(name, "0") for name in order)
    for path in found:
        if os.access(path, os.W_OK):
            try:
                pathlib.Path(path).write_text(value)
            except OSError as problem:
                raise Failed(f"{path[len(ROOT):]}: {problem.strerror}") from None
        elif light_name(path) and not ROOT:
            try:
                done = subprocess.run(["busctl", "--system", "call", "org.freedesktop.login1", "/org/freedesktop/login1/session/auto",
                                       "org.freedesktop.login1.Session", "SetBrightness", "ssu", *light_name(path), value],
                                      capture_output=True, text=True, timeout=5)
            except (OSError, subprocess.TimeoutExpired) as problem:
                raise Failed(f"The light was not changed: {problem}") from None
            if done.returncode:
                raise Failed(done.stderr.strip() or f"{path} was not changed")
        else:
            raise Failed(refused(way) or f"{path[len(ROOT):]} was not changed")


class Frames:
    """One light with a file for its colour; "text" with {rgb} or {hex}"""

    def __init__(self, way):
        self.way = way

    def send(self, colours):
        words = {"rgb": " ".join(map(str, colours[0])), "hex": "%02x%02x%02x" % tuple(colours[0])}
        write({**self.way, "text": re.sub(r"\{(\w+)\}", lambda m: words.get(m[1], m[0]), self.way["text"])})

    def close(self):
        pass


def frames(way):
    return Frames(way)
