#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""The icon themes of a style, dark and light, made from free drawings (sources.json) by its recipes.

  build.py build [FOLDER]                     the whole set, as it comes
  build.py sync-installed [--only-if-active] [--again]
                                              programs installed since; --again: also those that have one
  build.py vendor UPSTREAM                    copies the drawings the sets need from the packs into vendor/
"""
from __future__ import annotations

import argparse
import contextlib
import functools
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
from collections.abc import Iterable
from dataclasses import asdict, dataclass, field
from pathlib import Path
from typing import Any, NamedTuple

sys.path[:0] = [str(Path(__file__).resolve().parent), str(Path(__file__).resolve().parent.parent)]
import hooks  # noqa: E402
import recipes  # noqa: E402
import sources as S  # noqa: E402

SIZES = ("16x16", "24x24", "32x32", "scalable")
BUTTONS = {"16x16": ("small-line", "small"), "24x24": ("grid-24", "large"), "32x32": ("grid-32", "large"), "scalable": ("grid-32", "large")}
FILES = {"16x16": ("small-line", "small"), "24x24": ("greyscale", "file"), "32x32": ("greyscale", "file"), "scalable": ("greyscale", "file")}
KINDS = {context: BUTTONS for context in S.CONTEXTS if context != S.PROGRAMS} | {
    "places": FILES,
    "mimetypes": FILES,
    "categories": BUTTONS | {"scalable": ("line", "small")},
}
LOOKS = ("line", "dots", "original")
MAY_BE_RED = set(S.CONTEXTS) - {S.PROGRAMS, *S.FILES, "categories"}
URGENT = re.compile(
    r"muted?|silent|disabled|offline|disconnected|unavailable|missing|error|danger|warning|critical|alert|caution|urgent|important"
    r"|battery-(?:000|010|020|empty|low)|battery-.*charging|notification-active|notifications-new|mail-unread|record|call-stop"
    r"|process-stop|security-low|network-.*limited|dialog-cancel|appointment-missed|task-due|task-past-due|user-busy|changes-prevent"
    r"|window-close|application-exit|system-shutdown",
    re.IGNORECASE,
)


def icons_folder() -> Path:
    return hooks.xdg("DATA") / "muda" / "icons"


def themes(style: str) -> dict[str, str]:
    return {shade: look["theme"] for shade, look in recipes.shades(style).items()}


@dataclass(frozen=True)
class Choice:
    """What the user chose in Settings, kept beside the themes that were made with it"""

    style: str = "nothing"
    appStyle: str = "line"
    dotDensity: int = 24
    perApp: dict[str, str] = field(default_factory=dict)

    @classmethod
    def of(cls, style: str, settings: dict[str, Any]) -> Choice:
        look, dots = str(settings.get("appStyle")), str(settings.get("dotDensity"))
        pairs = (item.partition("=") for item in re.split(r"[,;\n]+", str(settings.get("perAppOverrides") or "")))
        named = {name.strip(): own.strip().lower() for name, _, own in pairs}
        return cls(
            style, look if look in LOOKS else "line", int(dots) if dots in ("24", "32") else 24,
            {name: own for name, own in sorted(named.items()) if own in LOOKS},
        )

    @classmethod
    def made(cls, folder: Path) -> Choice:
        kept = hooks.read_json(folder / MADE_WITH) or {}
        return cls(**{key: kept[key] for key in cls.__dataclass_fields__ if key in kept})


MADE_WITH = ".muda-icons-fingerprint.json"


def own_pictures(style: str, config: Path | None = None) -> dict[str, Path]:
    """Icons the user put in by hand: they win"""
    folder = (config or hooks.config_dir()) / "icons" / "overrides" / style
    found = sorted(folder.glob("*.png")) + sorted(folder.glob("*.svg"))
    return {path.stem: path for path in found if path.is_file() and S.is_safe(path.stem)}


def made_with(choice: Choice, own: dict[str, Path]) -> dict[str, Any]:
    files = sorted((path.name, path.stat()) for path in own.values())
    listed = "".join(f"{name}:{stat.st_size}:{stat.st_mtime_ns}\n" for name, stat in files)
    return {**asdict(choice), "algo": recipes.ANOTHER_ONE_DRAWS_ALL_ICONS_AGAIN, "overridesDigest": hashlib.sha256(listed.encode()).hexdigest()}


class Drawing(NamedTuple):
    source: Path
    kind: str
    shade: str
    urgent: bool


class Icon(NamedTuple):
    context: str
    name: str
    files: dict[str, tuple[str | None, Path]]
    """Size -> the kind of recipe and what it is made from; no kind: the picture as it is"""


def as_it_is(context: str, name: str, picture: Path) -> Icon:
    return Icon(context, name, dict.fromkeys(SIZES, (None, picture)))


def program(sources: S.Sources, choice: Choice, name: str, picture: Path | None = None) -> Icon | None:
    picture = picture or sources.program(name) or sources.small("categories", S.OTHER)
    look = choice.perApp.get(name, choice.appStyle)
    if picture is None:
        return None
    if look == "original":
        return as_it_is(S.PROGRAMS, name, picture)
    kind = "line" if look == "line" else f"dots-{choice.dotDensity}"
    return Icon(S.PROGRAMS, name, dict.fromkeys(SIZES, (kind, picture)) | {"16x16": ("line", picture)})


def button_or_file(sources: S.Sources, context: str, name: str) -> Icon | None:
    kinds = KINDS[context]
    found = {way: getattr(sources, way)(context, name) for way in dict.fromkeys(way for _, way in kinds.values())}
    usual = next(filter(None, found.values()), None)
    return Icon(context, name, {size: (kind, found[way] or usual) for size, (kind, way) in kinds.items()}) if usual else None


def put(path: Path, content: bytes) -> None:
    try:
        if path.read_bytes() == content:
            return
    except OSError:
        path.parent.mkdir(parents=True, exist_ok=True)
    fresh = path.with_name(f".{path.name}.{os.getpid()}.tmp")
    fresh.write_bytes(content)
    fresh.replace(path)


def link(path: Path, target: str) -> None:
    if not path.is_symlink() or os.readlink(path) != target:
        hooks.link(target, path)


def _draw(order: tuple[Drawing, dict[str, Any], Path]) -> tuple[Drawing, bytes, str]:
    import filter as F

    drawing, recipe, kept = order
    try:
        text = F.draw(drawing.source, recipe, urgent=drawing.urgent).encode()
    except Exception as error:
        return drawing, F.stand_in(recipe).encode(), f"skipped corrupt/unsafe icon {drawing.source}: {error}"
    put(kept, text)
    return drawing, text, ""


def draw_all(style: str, drawings: set[Drawing], workers: int | None = None) -> tuple[dict[Drawing, bytes], dict[Path, str]]:
    """The text of each, and which sources could not be read"""
    cache = hooks.xdg("CACHE") / "muda" / "icons" / "v1"
    content = functools.cache(lambda source: hashlib.sha256(source.read_bytes()).hexdigest() if source.is_file() else "")
    done, orders = {}, []
    for drawing in sorted(drawings):
        recipe = recipes.recipe(style, drawing.kind, drawing.shade)
        said = json.dumps([recipes.ANOTHER_ONE_DRAWS_ALL_ICONS_AGAIN, content(drawing.source), recipe, drawing.urgent], sort_keys=True)
        key = hashlib.sha256(said.encode()).hexdigest()
        kept = cache / key[:2] / f"{key}.svg"
        if kept.is_file():
            done[drawing] = kept.read_bytes()
        else:
            orders.append((drawing, recipe, kept))
    if not orders:
        return done, {}

    import concurrent.futures
    import multiprocessing

    import filter as F

    F.svg.empty_folder()
    workers = min(workers or 8, os.cpu_count() or 4, len(orders))
    with concurrent.futures.ProcessPoolExecutor(workers, multiprocessing.get_context("fork")) as pool:
        results = list(pool.map(_draw, orders, chunksize=max(1, min(16, len(orders) // workers))))
    done |= {drawing: text for drawing, text, _ in results}
    unread = {drawing.source: why for drawing, _, why in results if why}
    for why in unread.values():
        print(f"WARN: {why}", file=sys.stderr)
    return done, unread


def write(folder: Path, style: str, icons: Iterable[Icon], *, workers: int | None = None, stand_ins: bool = True) -> dict[str, Any]:
    """`stand_ins`: an icon that cannot be read gets a sign of ours, else it is left out"""
    icons = list(icons)

    def drawings(icon: Icon, shade: str) -> dict[str, Drawing | Path]:
        urgent = icon.context in MAY_BE_RED and URGENT.search(icon.name) is not None
        return {size: Drawing(source, kind, shade, urgent) if kind else source for size, (kind, source) in icon.files.items()}

    needed = {each for icon in icons for shade in themes(style) for each in drawings(icon, shade).values() if isinstance(each, Drawing)}
    drawn, unread = draw_all(style, needed, workers)
    if not stand_ins:
        icons = [icon for icon in icons if not unread.keys() & {source for _, source in icon.files.values()}]
    for shade, theme in themes(style).items():
        for icon in icons:
            for size, made in drawings(icon, shade).items():
                ending = ".svg" if isinstance(made, Drawing) else made.suffix.lower()
                if ending not in (".svg", ".png"):
                    continue
                path = folder / theme / size / icon.context / f"{icon.name}{ending}"
                path.with_name(f"{icon.name}{'.png' if ending == '.svg' else '.svg'}").unlink(missing_ok=True)
                put(path, drawn[made] if isinstance(made, Drawing) else made.read_bytes())
        if shutil.which("gtk-update-icon-cache") and (folder / theme / "index.theme").is_file():
            with contextlib.suppress(OSError, subprocess.SubprocessError):
                subprocess.run(["gtk-update-icon-cache", "-f", "-q", "-t", str(folder / theme)], capture_output=True, timeout=10)
    return {"drawn": len(needed), "icons": len(icons), "warnings": list(unread.values())}


def index_of(look: dict[str, Any]) -> str:
    sizes = {"16x16": "Size=16\nType=Fixed", "22x22": "Size=22\nType=Fixed", "24x24": "Size=24\nType=Fixed",
             "32x32": "Size=32\nType=Fixed", "scalable": "Size=48\nType=Scalable\nMinSize=36\nMaxSize=512"}
    folders = {f"{size}/{context}": f"Context={title}\n{kind}\n" for size, kind in sizes.items() for context, title in S.CONTEXTS.items()}
    head = f"[Icon Theme]\nName={look['theme']}\nComment={look['comment']}\nInherits={look['inherits']}\nExample=folder\n"
    return head + f"Directories={','.join(folders)}\n\n" + "\n".join(f"[{name}]\n{body}" for name, body in folders.items())


def lay_out(folder: Path, style: str) -> None:
    """The themes without their icons: programs find them by name from here on"""
    for look in recipes.shades(style).values():
        theme = folder / look["theme"]
        for size in SIZES:
            for context in S.CONTEXTS:
                (theme / size / context).mkdir(parents=True, exist_ok=True)
        if (theme / "22x22").is_dir() and not (theme / "22x22").is_symlink():
            shutil.rmtree(theme / "22x22")
        link(theme / "22x22", "24x24")
        put(theme / "index.theme", index_of(look).encode())


def build(folder: Path, choice: Choice = Choice(), own: dict[str, Path] = {}, *, workers: int | None = None) -> dict[str, Any]:
    sources = S.Sources()
    wanted = [(context, name) for context, names in sorted(sources.wanted(choice.style).items()) for name in sorted(names)]
    icons, missing = [], []
    for context, name in wanted:
        if name in own:
            icon = as_it_is(context, name, own[name])
        elif context == S.PROGRAMS:
            icon = program(sources, choice, name)
        else:
            icon = button_or_file(sources, context, name)
        icons.append(icon) if icon else missing.append(f"{context}/{name}")

    lay_out(folder, choice.style)
    report = write(folder, choice.style, icons, workers=workers)

    second_names = {p["id"]: p["icon"] for p in S.usual_programs() if p["id"] != p["icon"] and S.is_safe(p["id"])}
    for theme in themes(choice.style).values():
        for size in SIZES:
            for icon in icons:
                symbolic = folder / theme / size / icon.context / f"{icon.name}-symbolic.svg"
                if icon.context != S.PROGRAMS and icon.name not in own and not icon.name.endswith("-symbolic") and not symbolic.exists():
                    link(symbolic, f"{icon.name}.svg")
            for second, first in second_names.items():
                file = next((folder / theme / size / S.PROGRAMS).glob(f"{first}.[sp][vn]g"), None)
                if file:
                    link(file.with_name(f"{second}{file.suffix}"), file.name)
    return {**report, "missing": missing}


def desktop_entry(path: Path) -> dict[str, str]:
    try:
        text = path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return {}
    entry = re.split(r"^\s*\[", text.partition("[Desktop Entry]")[2], maxsplit=1, flags=re.MULTILINE)[0]
    return dict(re.findall(r"^[ \t]*(\w+)[ \t]*=[ \t]*(.*?)[ \t\r]*$", entry, re.MULTILINE))


def installed(folders: Iterable[Path]) -> dict[str, Path | None]:
    """Name of the icon -> its file, where the program names one"""
    entries: dict[str, str] = {}
    for folder in folders:
        for path in sorted(folder.glob("*.desktop")):
            entry = desktop_entry(path)
            if entry.get("Icon") and entry.get("NoDisplay", "").lower() != "true":
                entries.setdefault(path.stem, entry["Icon"])
    icons = {}
    for name, icon in entries.items():
        file = Path(icon) if os.path.isabs(icon) else None
        icons.setdefault(name if file else icon, file if file and file.is_file() else None)
    return {name: file for name, file in icons.items() if S.is_safe(name)}


def program_folders() -> list[Path]:
    try:
        desktop = subprocess.run(["xdg-user-dir", "DESKTOP"], capture_output=True, text=True, timeout=5).stdout.strip()
    except (OSError, subprocess.SubprocessError):
        desktop = ""
    share = Path.home() / ".local" / "share"
    return [
        share / "applications", Path("/usr/share/applications"), Path("/var/lib/flatpak/exports/share/applications"),
        share / "flatpak" / "exports" / "share" / "applications", Path(desktop or Path.home() / "Desktop"),
    ]


def sync_installed(folder: Path, choice: Choice, own: dict[str, Path], programs: dict[str, Path | None], *, again: bool = False) -> dict[str, Any]:
    theme = folder / next(iter(themes(choice.style).values()))
    there = set() if again else {path.stem for size in SIZES for path in (theme / size).glob("*/*")}
    sources = S.Sources()
    icons = [
        as_it_is(S.PROGRAMS, name, own[name]) if name in own else program(sources, choice, name, file)
        for name, file in programs.items() if name not in there
    ]
    return write(folder, choice.style, filter(None, icons), stand_ins=False) if any(icons) else {"icons": 0}


def vendor(upstream: Path) -> int:
    folders = {pack: Path(about["localPath"]).name for pack, about in S.read_json(S.HERE / "sources.json")["sources"].items()}
    sources = S.Sources({pack: upstream / folder for pack, folder in folders.items()})
    icons = [
        program(sources, Choice(style), name) if context == S.PROGRAMS else button_or_file(sources, context, name)
        for style in recipes.styles() for context, names in sources.wanted(style).items() for name in names
    ]
    files = {source for icon in filter(None, icons) for _, source in icon.files.values()}
    copies = {S.VENDOR / pack / file.relative_to(root): file for pack, root in sources.packs.items() for file in files if file.is_relative_to(root)}
    for copy, file in copies.items():
        copy.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(file, copy)
    drawn = {copy.stem.lower() for copy in copies}
    blocks = re.findall(r"^(?!#)(\S.*):\n((?:- .*\n)+)", (sources.packs["arcticons"] / "mapping.yaml").read_text(encoding="utf-8"), re.MULTILINE)
    (S.VENDOR / "arcticons" / "mapping.yaml").write_text("".join(f"{drawing}:\n{names}" for drawing, names in blocks if drawing.lower() in drawn), encoding="utf-8")
    return len(copies)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("build").add_argument("folder", type=Path, nargs="?", default=icons_folder())
    sync = commands.add_parser("sync-installed")
    sync.add_argument("--only-if-active", action="store_true")
    sync.add_argument("--again", action="store_true")
    commands.add_parser("vendor").add_argument("upstream", type=Path)
    asked = parser.parse_args()
    if asked.command == "build":
        print(json.dumps(build(asked.folder), indent=2))
    elif asked.command == "vendor":
        print(vendor(asked.upstream), "files")
    else:
        os.nice(10)
        with hooks.locked(hooks.state_dir() / "icons" / "programs.lock"):
            if asked.only_if_active and not (icons_folder() / "current").is_symlink():
                return
            choice = Choice.made(icons_folder())
            print(json.dumps(sync_installed(icons_folder(), choice, own_pictures(choice.style), installed(program_folders()), again=asked.again)))


if __name__ == "__main__":
    main()
