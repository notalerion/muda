#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""The games of this computer, one line of JSON: { ok, detector, games }.

A game: { id, title, cover, icon, source, command, folder, class }. `rgd` (AUR: rusty-game-detector,
called as a program of its own) knows Steam, Heroic, Lutris, Prism Launcher and more; without it only
the games with an entry in the menu are listed. A command is a list of words and never meets a shell.
"""
import configparser
import hashlib
import json
import os
import pathlib
import re
import shlex
import shutil
import subprocess

LAUNCHERS = re.compile(r"^(steam|lutris|com\.heroicgameslauncher|heroic|org\.prismlauncher|net\.lutris|com\.valvesoftware)", re.I)


def words(command):
    """rgd prints a command as Rust does: VAR="x" "program" "word"."""
    try:
        parts = shlex.split(str(command or ""))
    except ValueError:
        return []
    env = []
    while parts and re.match(r"^[A-Za-z_]\w*=", parts[0]):
        env.append(parts.pop(0))
    return ["env", *env, *parts] if env and parts else parts


def there(path):
    return str(path) if path and os.path.isfile(str(path)) else ""


def game(title, command, source, **more):
    key = hashlib.sha1(f"{source}\0{title}".encode()).hexdigest()[:12]
    return {"id": key, "title": title, "cover": "", "icon": "", "folder": "", "class": "", **more, "command": command, "source": source}


def detected():
    if not shutil.which("rgd"):
        return []
    try:
        done = subprocess.run(["rgd", "list", "--json"], capture_output=True, text=True, timeout=30)
        found = json.loads(done.stdout)
    except (OSError, ValueError, subprocess.SubprocessError):
        return []
    out = []
    for one in found if isinstance(found, list) else found.get("games", []):
        command = words(one.get("launch_command"))
        if one.get("title") and command:
            out.append(game(str(one["title"]), command, str(one.get("source") or ""), cover=there(one.get("path_box_art")),
                            icon=there(one.get("path_icon")), folder=str(one.get("path_game_dir") or "")))
    return out


def entries():
    out, seen = [], set()
    data = [os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share"),
            *(os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":")]
    for root in data:
        for path in sorted(pathlib.Path(root, "applications").glob("*.desktop")):
            if path.name in seen:
                continue
            seen.add(path.name)
            parser = configparser.ConfigParser(interpolation=None, strict=False, delimiters=("=",))
            try:
                parser.read(path, encoding="utf-8")
                entry = parser["Desktop Entry"]
                command = [w for w in shlex.split(entry.get("Exec", "")) if not re.fullmatch(r"%[a-zA-Z]", w)]
            except (configparser.Error, KeyError, ValueError, OSError, UnicodeDecodeError):
                continue
            if "Game" not in entry.get("Categories", "").split(";") or not command or LAUNCHERS.match(path.stem):
                continue
            if entry.get("NoDisplay", "").lower() == "true" or entry.get("Hidden", "").lower() == "true":
                continue
            out.append(game(entry.get("Name", path.stem), command, "Menu", icon=entry.get("Icon", ""),
                            **{"class": entry.get("StartupWMClass", "") or path.stem}))
    return out


found = {}
for one in [*detected(), *entries()]:
    found.setdefault(re.sub(r"\W+", "", one["title"].lower()), one)
print(json.dumps({"ok": True, "detector": bool(shutil.which("rgd")), "games": sorted(found.values(), key=lambda g: g["title"].lower())}, ensure_ascii=False))
