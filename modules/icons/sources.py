# SPDX-License-Identifier: GPL-3.0-or-later
# From: modules/icons/build.py, its look-up in the packs of sources.json
"""Which icons a set has, and which free drawing each is made from. No pictures are opened here."""
from __future__ import annotations

import functools
import json
import os
import re
from collections.abc import Iterable
from pathlib import Path
from typing import Any

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
VENDOR = HERE / "vendor"

BASE = "monotile/base/Monotile-Base"
DARK = "monotile/base/Monotile-Base-Dark"
ARCTICONS = "arcticons/arcticons-dark/scalable"
DOTWARE = "dotware/icons/nothing-dots"
LAWNICONS = "lawnicons/svgs"

PROGRAMS = "apps"
FILES = ("places", "mimetypes")
CONTEXTS = {
    "actions": "Actions", "animations": "Animations", "apps": "Applications", "categories": "Categories", "devices": "Devices",
    "emblems": "Emblems", "emotes": "Emotes", "mimetypes": "MimeTypes", "places": "Places", "status": "Status",
}

OTHER = "applications-other"
FOLDER = "folder-black"
PLAIN_FOLDERS = ("folder", "folder-blue", "folder-breeze", "folder-default")
FOLDERS_OF_DOLPHIN = (
    *PLAIN_FOLDERS, "folder-open", "folder-home", "folder-desktop", "folder-downloads", "folder-network", "folder-root",
    "folder-locked", "folder-tar", "folder-txt", "folder-html", "folder-image", "folder-sound", "folder-video", "folder-temp",
    "folder-important", "folder-bookmark", "folder-favorites", "folder-activities", "folder-cloud", "folder-git",
    "folder-development", "folder-games", "inode-directory",
)

DOTWARE_FOR = {
    "actions": ("actions", "settings", "tray", "places"),
    "status": ("tray", "actions", "places", "settings"),
    "categories": ("settings", "actions", "places"),
    "devices": ("places", "actions", "tray", "settings"),
    "places": ("places", "settings", "actions"),
    "emblems": ("actions", "settings", "tray"),
    "emotes": ("actions", "tray"),
    "animations": ("actions", "tray"),
    "mimetypes": ("actions", "tray", "places", "settings"),
}
LARGE_FOR = {
    "actions": ("24x24/actions", "16x16/symbolic/actions", "16x16/actions"),
    "status": ("24x24/panel", "24x24/status", "16x16/symbolic/status", "16x16/status", "24x24/actions"),
    "devices": ("64x64/devices", "16x16/symbolic/devices", "24x24/actions"),
    "emblems": ("24x24/emblems", "16x16/symbolic/emblems", "16x16/emblems", "24x24/actions"),
    "emotes": ("24x24/emotes", "16x16/symbolic/emotes", "16x16/emotes"),
    "animations": ("24x24/animations", "24x24/actions"),
    "categories": ("64x64/categories", "16x16/symbolic/categories", "64x64/apps"),
    "places": ("16x16/symbolic/places", "64x64/places"),
    "mimetypes": ("24x24/actions", "24x24/status", "64x64/apps"),
}
SMALL_FOR = {
    "actions": ("16x16/symbolic/actions", "16x16/actions", "24x24/actions"),
    "status": ("16x16/symbolic/status", "16x16/panel", "16x16/status", "24x24/status", "16x16/actions"),
    "devices": ("16x16/symbolic/devices", "64x64/devices", "16x16/actions"),
    "emblems": ("16x16/symbolic/emblems", "16x16/emblems", "24x24/emblems"),
    "emotes": ("16x16/symbolic/emotes", "16x16/emotes", "24x24/emotes"),
    "animations": ("24x24/animations", "16x16/symbolic/actions", "16x16/actions"),
    "categories": ("16x16/symbolic/categories", "64x64/categories", "16x16/actions"),
    "places": ("16x16/symbolic/places", "64x64/places"),
    "mimetypes": ("16x16/symbolic/mimetypes", "64x64/mimetypes"),
}

SYSTEM_THEMES = [Path("/usr/share/icons", name) for name in ("hicolor", "breeze-dark", "breeze", "Adwaita")]
SYSTEM_FOLDERS = (
    "scalable/apps", "64x64/apps", "128x128/apps", "48x48/apps", "256x256/apps", "apps/48", "apps/64", "apps/32",
    "scalable/status", "scalable/actions", "scalable/places", "scalable/devices", "scalable/mimetypes",
)

Pool = dict[str, Path]


def is_safe(name: str) -> bool:
    return re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._@+-]*", name) is not None and ".." not in name


def read_json(path: Path) -> dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


def _pictures(folder: Path, ending: str) -> Pool:
    try:
        with os.scandir(folder) as entries:
            return {e.name.removesuffix(ending): Path(e.path) for e in entries if e.name.endswith(ending) and e.is_file()}
    except OSError:
        return {}


@functools.cache
def _system() -> Pool:
    folders = [theme / folder for theme in SYSTEM_THEMES for folder in SYSTEM_FOLDERS] + [Path("/usr/share/pixmaps")]
    found: Pool = {}
    for folder in folders:
        for ending in (".svg", ".png"):
            found = _pictures(folder, ending) | found
    return found


def _first(names: Iterable[str], pools: Iterable[Pool]) -> Path | None:
    names = list(names)
    return next((pool[name] for pool in pools for name in names if name in pool), None)


class Sources:
    def __init__(self, packs: dict[str, Path] | None = None) -> None:
        self.packs = packs or {pack: VENDOR / pack for pack in read_json(HERE / "sources.json")["sources"]}
        hints = read_json(HERE / "data" / "aliases.json")
        self.brands: dict[str, str] = hints["lawnicons"]
        self.also: dict[str, list[str]] = hints["systemAliases"]
        self.pool = functools.cache(self._pool)

    def _pool(self, folder: str) -> Pool:
        pack, _, inside = folder.partition("/")
        found = _pictures(self.packs[pack] / inside, ".svg")
        for name in list(found):
            found.setdefault(name.lower(), found[name])
        return found

    @functools.cached_property
    def shared(self) -> dict[str, str]:
        """Name of a program -> the drawing of Arcticons that it shares with others"""
        drawings: dict[str, str] = {}
        drawing = ""
        for line in (self.packs["arcticons"] / "mapping.yaml").read_text(encoding="utf-8").splitlines():
            if line.startswith("- "):
                name = line[2:].strip().partition("/")[2]
                drawings.setdefault(name, drawing)
                drawings.setdefault(name.lower(), drawing)
            elif line.endswith(":") and not line.startswith((" ", "#")):
                drawing = line[:-1].strip()
        return drawings

    def names_of(self, name: str) -> list[str]:
        base = name.removesuffix("-symbolic")
        tail = base.rpartition(".")[2]
        found = [name, base, base.lower(), tail, tail.lower()]
        swapped = [each.replace(*pair) for each in dict.fromkeys(found) for pair in (("-", "_"), ("_", "-"))]
        return list(dict.fromkeys([*found, *swapped, *self.also.get(name, []), *self.also.get(base, [])]))

    def program(self, name: str) -> Path | None:
        names = self.names_of(name)
        lawnicons = self.pool(LAWNICONS)
        arcticons = [self.pool(f"{ARCTICONS}/{folder}") for folder in ("apps", "preferences", "categories")]
        for each in names:
            found = _first([self.brands.get(each) or self.brands.get(each.lower()) or "", each], [lawnicons])
            if found:
                return found
        for each in names:
            shared = self.shared.get(each) or self.shared.get(each.lower()) or ""
            found = _first([each], arcticons) or _first([each.lower()], arcticons) or _first([shared], [*arcticons, lawnicons])
            if found:
                return found
        others = [f"{BASE}/64x64/{folder}" for folder in ("apps", "categories", "places", "devices", "mimetypes")]
        others += [f"{DOTWARE}/{folder}" for folder in ("apps", "settings", "places", "actions")]
        return _first(names, map(self.pool, others)) or _first(names, [_system()])

    def _monotile(self, folders: Iterable[str]) -> list[Pool]:
        return [self.pool(f"{theme}/{folder}") for folder in folders for theme in (DARK, BASE)]

    def _arcticons(self, *folders: str) -> list[Pool]:
        return [self.pool(f"{ARCTICONS}/{folder}") for folder in folders]

    def large(self, context: str, name: str) -> Path | None:
        """For 24 pixels and more: drawn as dots first"""
        names = self.names_of(name)
        spelled = [each for base in names for each in (base, f"{base}-symbolic", base.removesuffix("-symbolic"))]
        return (
            _first(spelled, [self.pool(f"{DOTWARE}/{folder}") for folder in DOTWARE_FOR[context]] + self._monotile(LARGE_FOR[context]))
            or _first(names, self._arcticons(context, "status", "actions", "devices", "places", "preferences", "apps"))
            or _first(names, [_system()])
        )

    def small(self, context: str, name: str) -> Path | None:
        """For 16 pixels: lines first"""
        names = self.names_of(name)
        spelled = [each for base in names for each in (f"{base}-symbolic", base, base.removesuffix("-symbolic"))]
        return (
            _first(spelled, self._monotile(SMALL_FOR[context]))
            or _first(names, self._arcticons(context, "actions", "status", "devices", "places", "apps"))
            or self.large(context, name)
        )

    def file(self, context: str, name: str) -> Path | None:
        """Folders in black, kinds of files as they are"""
        folders, kinds = self.pool(f"{BASE}/64x64/places"), self.pool(f"{BASE}/64x64/mimetypes")
        names = self.names_of(name)
        if context == "mimetypes":
            special = [FOLDER] if name == "inode-directory" else []
            return _first(names, [kinds]) or _first(special, [folders]) or _first(["text-x-generic"], [kinds])
        if name in PLAIN_FOLDERS:
            return folders[FOLDER]
        black = [each for base in names for each in (re.sub(r"^(folder|user)(?=-|$)", r"\1-black", base), base)]
        return (
            _first(black, [folders])
            or _first([FOLDER] if name.startswith("folder") else [], [folders])
            or _first(names, [self.pool(f"{BASE}/64x64/{folder}") for folder in ("devices", "apps")])
            or self.small(context, name)
        )

    def wanted(self, style: str) -> dict[str, set[str]]:
        """Context -> the names every set has"""
        names = {context: set(each) for context, each in read_json(HERE / "data" / "freedesktop-standard.json")["contexts"].items()}
        roles = ROOT / "modules" / "apps" / "styles" / f"{style}.json"
        names[PROGRAMS] |= {program["icon"] for program in usual_programs()}
        if roles.is_file():
            names[PROGRAMS] |= {(role.get("icon") or "").strip() for role in read_json(roles).get("roles", {}).values()}
        tray, actions, settings = ({name for name in self.pool(f"{DOTWARE}/{folder}") if not name.endswith("-symbolic")}
                                   for folder in ("tray", "actions", "settings"))
        names["status"] |= tray
        names["actions"] |= actions - names[PROGRAMS]
        names["categories"] |= {name for name in settings if name.startswith("applications-")}
        names["places"] |= {name.replace("-black", "", 1) for name in self.pool(f"{BASE}/64x64/places") if name.startswith(f"{FOLDER}-")}
        names["places"] |= set(FOLDERS_OF_DOLPHIN)
        names["mimetypes"].add("inode-directory")
        return {context: set(filter(is_safe, each)) for context, each in names.items()}


def usual_programs() -> list[dict[str, str]]:
    return read_json(HERE / "data" / "common-apps-150.json")["apps"]
