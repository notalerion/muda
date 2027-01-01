#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""The games of this computer, one line of JSON: { ok, detector, games }.

A game: { id, title, cover, icon, source, command, folder, class, entry }. `rgd` (AUR: rusty-game-detector,
called as a program of its own) knows Steam, Heroic, Lutris, Prism Launcher and more; without it only
the games with an entry in the menu are listed. A command is a list of words and never meets a shell.
"""
import hashlib
import json
import os
import re
import shlex
import shutil
import sys
from pathlib import Path

MODULES = Path(__file__).resolve().parents[1]
sys.path[:0] = [str(MODULES), str(MODULES / "graphics")]
import graphics  # noqa: E402
import hooks  # noqa: E402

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
    return {"id": key, "title": title, "cover": "", "icon": "", "folder": "", "class": "", "entry": "", **more, "command": command, "source": source}


def detected():
    try:
        found = json.loads(hooks.asked(["rgd", "list", "--json"], 30)[1])
    except ValueError:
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
    for folder in graphics.folders():
        for path in sorted(folder.glob("*.desktop")):
            if path.name in seen:
                continue
            seen.add(path.name)
            entry = graphics.main_part(graphics.text(path))
            try:
                command = [w for w in shlex.split(entry.get("Exec", "")) if not re.fullmatch(r"%[a-zA-Z]", w)]
            except ValueError:
                continue
            if "Game" not in entry.get("Categories", "").split(";") or not command or LAUNCHERS.match(path.stem):
                continue
            if entry.get("NoDisplay", "").lower() == "true" or entry.get("Hidden", "").lower() == "true":
                continue
            out.append(game(entry.get("Name", path.stem), command, "Menu", icon=entry.get("Icon", ""),
                            entry=path.stem, **{"class": entry.get("StartupWMClass", "") or path.stem}))
    return out


found = {}
for one in [*detected(), *entries()]:
    found.setdefault(re.sub(r"\W+", "", one["title"].lower()), one)
print(json.dumps({"ok": True, "detector": bool(shutil.which("rgd")), "games": sorted(found.values(), key=lambda g: g["title"].lower())}, ensure_ascii=False))
