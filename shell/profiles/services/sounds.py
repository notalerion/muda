#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Where the sounds of the system are, for sounds.qml. Asked once for a set, plays nothing itself.

  sounds.py find OURS SET...   JSON: { ok, files: { event: { file, volume } } }; the first set that has a sound gives it
  sounds.py first              JSON: { ok, first }: true once in a session, however often the shell starts

From: https://specifications.freedesktop.org/sound-theme-spec/latest/ (folders, Inherits, "a-b-c" falls to "a-b")
TRIM: dB that bring the sets of others to the loudness of ours, -26 LUFS (momentary, ffmpeg ebur128).
OURS is the folder with the sets of Muda. Sets imported for this user alone are in muda/private/*/sounds of the data folder.
"""

import configparser
import json
import os
import pathlib
import sys

EVENTS = {
    "battery": ["battery-low", "battery-caution", "dialog-warning"],
    "unplugged": ["power-unplug"],
    "plugged": ["power-plug"],
    "added": ["device-added"],
    "removed": ["device-removed"],
    "picture": ["screen-capture"],
    "login": ["desktop-login", "service-login"],
    "notice": ["message-new-instant", "message", "dialog-information"],
}
ENDINGS = (".oga", ".ogg", ".wav")
TRIM = {
    "ocean": {"message-new-instant": -13.8, "desktop-login": -14.6, "service-login": -12.4, "power-plug": -11.4, "power-unplug": -12.1,
              "device-added": -12.6, "device-removed": -12.8, "battery-low": -12.3, "battery-caution": -13.3, "dialog-warning": -12.6},
    "freedesktop": {"message-new-instant": 0.9, "service-login": -10.6, "power-plug": 6.8, "power-unplug": 6.9, "device-added": 6.8,
                    "device-removed": 6.9, "dialog-warning": 1.6, "screen-capture": -4.3},
}


def folders(ours):
    data = pathlib.Path(os.environ.get("XDG_DATA_HOME") or pathlib.Path.home() / ".local/share")
    shared = [pathlib.Path(d) / "sounds" for d in (os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":") if d]
    return [data / "sounds", *sorted(data.glob("muda/private/*/sounds")), pathlib.Path(ours), *shared]


def theme(name, places):
    """{ name, folders, inherits }, None when no such set is there"""
    found = [p / name for p in places if (p / name / "index.theme").is_file()]
    if not found or "/" in name:
        return None
    said = configparser.ConfigParser(interpolation=None, strict=False)
    try:
        said.read(found[0] / "index.theme", encoding="utf-8")
        head = said["Sound Theme"]
    except (configparser.Error, KeyError, UnicodeDecodeError):
        return None
    parts = [d for d in head.get("Directories", "stereo").replace(",", " ").split() if ".." not in d]
    return {"name": name, "folders": [f / d for f in found for d in parts], "inherits": head.get("Inherits", "").replace(",", " ").split()}


def sets(names, places):
    """The named ones first, then what they inherit, freedesktop last"""
    out, queue, seen = [], [*names], {"freedesktop"}
    while queue:
        name = queue.pop(0)
        if name in seen:
            continue
        seen.add(name)
        one = theme(name, places)
        if one:
            out.append(one)
            queue += one["inherits"]
    last = theme("freedesktop", places)
    return out + ([last] if last else [])


def shorter(name):
    parts = name.split("-")
    return ["-".join(parts[:n]) for n in range(len(parts), 0, -1)]


def sound(names, themes):
    for one in themes:
        for name in [*names, *(s for n in names for s in shorter(n)[1:])]:
            for folder in one["folders"]:
                file = next((folder / (name + e) for e in ENDINGS if (folder / (name + e)).is_file()), None)
                if file:
                    return {"file": str(file), "volume": round(10 ** (TRIM.get(one["name"], {}).get(name, 0) / 20), 3)}
    return None


def find(ours, *names):
    themes = sets(names, folders(ours))
    files = {event: sound(wanted, themes) for event, wanted in EVENTS.items()}
    return {"ok": True, "files": {event: f for event, f in files.items() if f}}


def first(ours="", *names):
    session = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", "none").replace("/", "_")
    try:
        os.close(os.open(pathlib.Path(os.environ["XDG_RUNTIME_DIR"]) / f"muda-signed-in-{session}", os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600))
    except FileExistsError:
        return {"ok": True, "first": False}
    return {"ok": True, "first": True, **({"files": find(ours, *names)["files"]} if ours else {})}


if __name__ == "__main__":
    try:
        said = {"find": find, "first": first}[sys.argv[1]](*sys.argv[2:])
    except (OSError, KeyError, TypeError, IndexError) as error:
        said = {"ok": False, "error": str(error)}
    print(json.dumps(said))
