# SPDX-License-Identifier: GPL-3.0-or-later
# New: looked at stylepak (makes an extension of the GTK 3 theme as root) and at Gradience (gives whole folders, never takes
# them back). Flatpak binds a granted xdg-config or xdg-data path into the folders of the program by itself:
# https://github.com/flatpak/flatpak/blob/1.18.6/common/flatpak-context.c (flatpak_context_append_bwrap_filesystem)
"""Programs in Flatpak wear the style: they may read the files of the look, and nothing else.

Light or dark, letters, pointer and the names of the themes reach them through the portal. The themes themselves lie where
they see nothing: the GTK theme is copied to where they look, with our rules for GTK 3 in it, and a folder of icons is linked
there. Qt programs get a kdeglobals of the look alone. Not given: ~/.config/gtk-3.0, it has the bookmarks of the user, nor
their kdeglobals. flatpak-look.json has what is ours; it is written before anything is touched.
"""
from __future__ import annotations

import hashlib
import os
import re
import shutil
from collections.abc import Iterable, Sequence
from pathlib import Path
from typing import Any, NamedTuple

from give_back import hooks, ini

NOTE = "flatpak-look.json"
RIGHTS = ("Context", "filesystems")
SHARED = Path("/usr/share")
QT = "muda/flatpak"
MARK = ".muda"
LOOK = ("xdg-config/gtk-4.0:ro", "xdg-data/themes:ro", f"xdg-data/{QT}:ro")
NOTHING: dict[str, Any] = {"rights": [], "environment": {}, "themes": {}, "links": {}, "half": False}


class Theme(NamedTuple):
    source: Path
    rules: str

    def stamp(self) -> list[Any]:
        folders = (self.source, self.source / "gtk-3.0", self.source / "gtk-4.0")
        return [str(self.source), [path.stat().st_mtime_ns for path in folders if path.is_dir()], hashlib.sha256(self.rules.encode()).hexdigest()]


class Wish(NamedTuple):
    rights: Sequence[str] = ()
    environment: dict[str, str] = {}
    themes: dict[str, Theme] = {}
    links: dict[str, str] = {}
    kdeglobals: str = ""


def items(value: str | None) -> list[str]:
    return [item for item in re.split(r"(?<!\\);", value or "") if item]


def place(item: str) -> str:
    """What a right is about, whether it gives or refuses"""
    return re.sub(r":(ro|rw|create)$", "", item.removeprefix("!"))


def rights_in(text: str) -> list[str]:
    return items(ini.read(text).get(RIGHTS[0], {}).get(RIGHTS[1]))


def refused_by_the_system() -> set[str]:
    folder = Path("/var/lib/flatpak/overrides")
    files = [path for path in folder.iterdir() if path.is_file()] if folder.is_dir() else []
    return {place(item) for path in files for item in rights_in(hooks.read(path)) if item.startswith("!")}


def with_rights(there: list[str], ours: list[str], wanted: Iterable[str], refused: set[str], half: bool) -> tuple[list[str], list[str]]:
    """All rights afterwards, and those we gave. What the user says about the same place stays, what they took away stays away;
    `half`: we were ended while writing, so what is missing was not taken away"""
    theirs = [item for item in there if item not in ours]
    said = {place(item) for item in theirs} | refused
    given = [item for item in wanted if place(item) not in said]
    return theirs + [item for item in given if half or item in there or item not in ours], given


def with_environment(there: dict[str, str], ours: dict[str, str], wanted: dict[str, str], half: bool) -> tuple[dict[str, str | None], dict[str, str]]:
    """What is to be changed, and what we set; the same rules"""
    free = {key for key in {**ours, **wanted} if there.get(key) in (None, ours.get(key))}
    given = {key: value for key, value in wanted.items() if key in free}
    return {key: given.get(key) for key in sorted(free) if half or key in there or key not in ours}, given


def write_override(path: Path, text: str, rights: list[str], environment: dict[str, str | None]) -> None:
    changes: dict = {("Environment", key): value for key, value in environment.items()}
    if rights != rights_in(text):
        changes[RIGHTS] = "".join(f"{item};" for item in rights) or None
    fresh = ini.patched(text, changes)
    if fresh == text:
        return
    if fresh.strip():
        hooks.write(path, fresh)
    else:
        path.unlink(missing_ok=True)


def inherited(theme: Path) -> list[str]:
    parents = ini.read(hooks.read(theme / "index.theme")).get("Icon Theme", {}).get("Inherits", "")
    return [name.strip() for name in parents.split(",") if name.strip()]


def home_right(folder: Path) -> str | None:
    data = hooks.xdg("DATA").resolve()
    return f"xdg-data/{folder.relative_to(data)}:ro" if folder != data and folder.is_relative_to(data) else None


def right_behind(theme: Path) -> str | None:
    """Of our own folders the whole, so that a running program finds the light icons too; of the user's the theme alone"""
    real = theme.resolve()
    return home_right(real.parent if real.is_relative_to(hooks.xdg("DATA").resolve() / "muda") else real)


def chain(name: str | None, folders: list[Path]) -> list[Path]:
    """The theme and those it is built on, each where it is found first"""
    found: dict[str, Path] = {}
    left = [name] if name else []
    while left:
        each = left.pop()
        theme = next((folder / each for folder in folders if each not in found and (folder / each / "index.theme").is_file()), None)
        if theme:
            found[each] = theme
            left += inherited(theme)
    return list(found.values())


def icons(name: str | None, icon_dirs: Iterable[Path], shown: Path) -> tuple[dict[str, str], set[str]]:
    """Links for the themes in folders Flatpak does not show, and the rights to read what is behind a link"""
    links, rights = {}, set()
    for theme in chain(name, list(icon_dirs)):
        hidden = theme.parent not in (shown, SHARED / "icons")
        if (hidden or theme.parent == shown and theme.is_symlink()) and (right := right_behind(theme)):
            rights.add(right)
            links |= {theme.name: str(theme)} if hidden else {}
    return links, rights


def is_theirs(folder: Path) -> bool:
    return folder.is_symlink() or folder.exists() and not (folder / MARK).is_file()


def source_of(theme: str, gtk_dirs: Iterable[Path], shown: Path) -> Path | None:
    """The theme of the system. One that the user has in the folder itself is seen without us"""
    if is_theirs(shown / theme):
        return None
    return next((folder / theme for folder in gtk_dirs if folder != shown and (folder / theme).is_dir()), None)


def copy(theme: Theme, target: Path) -> None:
    fresh = target.with_name(f".{target.name}.muda")
    shutil.rmtree(fresh, ignore_errors=True)
    for name in ("gtk-3.0", "gtk-4.0"):
        if (theme.source / name).is_dir():
            shutil.copytree(theme.source / name, fresh / name)
    for name in ("gtk.css", "gtk-dark.css"):
        if (sheet := fresh / "gtk-3.0" / name).is_file():
            hooks.write(sheet, f"{hooks.read(sheet)}\n{theme.rules}")
    if (theme.source / "index.theme").is_file():
        shutil.copy2(theme.source / "index.theme", fresh)
    (fresh / MARK).touch()
    if target.is_dir():
        shutil.rmtree(target)
    fresh.replace(target)


def load(state_dir: Path) -> dict[str, Any]:
    note = hooks.read_json(state_dir / NOTE) or {}
    return {key: note[key] if isinstance(note.get(key), type(usual)) else usual for key, usual in NOTHING.items()}


def give(state_dir: Path, wish: Wish = Wish()) -> None:
    """Sets what is wanted and takes back what is no longer. Nothing wanted: all of it"""
    if wish == Wish() and not (state_dir / NOTE).exists():
        return
    with hooks.locked(state_dir / "flatpak-look.lock"):
        settle(state_dir, wish)


def settle(state_dir: Path, wish: Wish) -> None:
    note, data = load(state_dir), hooks.xdg("DATA")
    override = (Path(os.environ.get("FLATPAK_USER_DIR") or data / "flatpak") / "overrides/global").resolve()
    text = hooks.read(override) if override.is_file() else ""
    rights, given = with_rights(rights_in(text), note["rights"], wish.rights, refused_by_the_system() if wish.rights else set(), note["half"])
    environment, set_by_us = with_environment(ini.read(text).get("Environment", {}), note["environment"], wish.environment, note["half"])
    now = {"rights": given, "environment": set_by_us, "themes": {name: theme.stamp() for name, theme in wish.themes.items()}, "links": wish.links, "half": False}
    hooks.write_json(state_dir / NOTE, {
        "half": True, "rights": list(dict.fromkeys(note["rights"] + given)), **{key: {**note[key], **now[key]} for key in ("environment", "themes", "links")}})

    for name in note["themes"].keys() - wish.themes.keys():
        if name not in ("", ".", "..") and "/" not in name and not is_theirs(data / "themes" / name):
            shutil.rmtree(data / "themes" / name, ignore_errors=True)
    for name, theme in wish.themes.items():
        target = data / "themes" / name
        if not is_theirs(target) and (note["themes"].get(name) != now["themes"][name] or not target.is_dir()):
            target.parent.mkdir(parents=True, exist_ok=True)
            copy(theme, target)
    for name in {**note["links"], **wish.links}:
        path = data / "icons" / name
        ours = path.is_symlink() and os.readlink(path) in (note["links"].get(name), wish.links.get(name))
        if name in wish.links and (ours or not (path.exists() or path.is_symlink())):
            hooks.link(wish.links[name], path)
        elif ours:
            path.unlink()
    if wish.kdeglobals:
        hooks.write(data / QT / "kdeglobals", wish.kdeglobals)
    else:
        shutil.rmtree(data / QT, ignore_errors=True)
    write_override(override, text, rights, environment)

    if now == NOTHING:
        (state_dir / NOTE).unlink(missing_ok=True)
    else:
        hooks.write_json(state_dir / NOTE, now)


def wear(look: dict[str, Any], rules: str, kdeglobals: dict[str, dict[str, Any]], gtk_dirs: Iterable[Path], icon_dirs: Iterable[Path], state_dir: Path) -> None:
    """Afterwards the GTK theme is read from its copy, a path that is the same in there and out here"""
    if not shutil.which("flatpak"):
        return give(state_dir)
    data, gtk = hooks.xdg("DATA"), look["gtk_theme"]
    source = source_of(gtk, gtk_dirs, data / "themes") if gtk else None
    links, behind = icons(look["icon_theme"], icon_dirs, data / "icons")
    give(state_dir, Wish(
        rights=[*LOOK, *sorted(behind)],
        environment={"QT_QPA_PLATFORMTHEME": "kde", "XDG_CONFIG_DIRS": f"{data / QT}:/app/etc/xdg:/etc/xdg"},
        themes={gtk: Theme(source, rules)} if source else {},
        links=links,
        kdeglobals=ini.patched("", ini.flat(kdeglobals)),
    ))
    if source:
        look["gtk_theme_dir"] = str(data / "themes" / gtk)
