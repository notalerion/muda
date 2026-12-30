#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Icons and window names of every installed application, for services/AppIcons.qml.

Reads the icon themes and the .desktop files from disk, because Qt looks only in the theme it
started with and does not know the icons that other themes, flatpak or pixmaps have.

    app_icons.py OUT [--theme NAME] [--style NAME --roles JSON]
                                        writes OUT (JSON) and prints "changed" or "same"

OUT: {"theme", "style", "classes": {lower-case window class: file}, "icons": {lower-case name: file},
      "apps": {lower-case key: icon file}, "ids": {lower-case window class: desktop id}, "generic": file}
"classes" is the answer for every place, title bars too (hypr/hyprland/icons.lua): class -> role of
the style (--roles, from modules/apps/styles) -> picture of the style, else the app's own.
Keys of apps and ids: desktop id, its last part, StartupWMClass, program, name.
"""
from __future__ import annotations

import argparse
import configparser
import json
import os
import re
import shlex
import shutil
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

KINDS = (".svg", ".svgz", ".png", ".xpm")
# After the theme of the style and its parents. What KDE and GNOME fall back on comes first
FALLBACKS = ("breeze", "Papirus", "Adwaita", "AdwaitaLegacy", "hicolor")
# Styles in which programs keep their own picture
OFFICIAL = {"windows"}
# Programs that start something else and say nothing about the app
BEFORE = {"env", "sudo", "pkexec", "nice", "prime-run", "gamemoderun", "mangohud"}  # the program follows
WRAPPERS = {"sh", "bash", "zsh", "python", "python3", "java", "flatpak", "snap", "wine", "wine64",
            "gtk-launch", "xdg-open", "electron", "node", "bwrap", "kitty", "konsole", "xterm"}


def data_dirs() -> list[Path]:
    home = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
    system = (os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":")
    extra = [home / "flatpak/exports/share", "/var/lib/flatpak/exports/share", "/var/lib/snapd/desktop"]
    out: list[Path] = []
    for item in [home, *extra, *system]:
        path = Path(item)
        if item and path not in out and path.is_dir():
            out.append(path)
    return out


def icon_roots() -> list[Path]:
    private = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share") / "muda/private/windows-icons"
    roots = [private / "icons", private, Path.home() / ".icons"] + [d / "icons" for d in data_dirs()]
    return [r for r in roots if r.is_dir()]


def parents(theme: str, roots: list[Path]) -> list[str]:
    for root in roots:
        try:
            text = (root / theme / "index.theme").read_text(encoding="utf-8", errors="replace")
        except OSError:
            continue
        found = re.search(r"^Inherits\s*=\s*(.*)$", text, re.M)
        return [p.strip() for p in found.group(1).split(",") if p.strip()] if found else []
    return []


def chain(theme: str, roots: list[Path]) -> list[str]:
    """The theme, its parents, then the usual ones. hicolor stays last, whoever inherits it."""
    out: list[str] = []

    def add(name: str) -> None:
        if name and name not in out:
            out.append(name)
            for parent in parents(name, roots):
                add(parent)

    add(theme)
    for name in FALLBACKS:
        add(name)
    return [n for n in out if n != "hicolor"] + ["hicolor"]


def size_of(folder: str) -> int:
    if "symbolic" in folder:
        return 1
    if "scalable" in folder:
        return 128
    found = re.findall(r"(?<![\w@])(\d{1,4})(?:x\d+)?(?![\w])", folder.replace("/", " "))
    size = int(found[-1]) if found else 32
    return size if size <= 256 else 100


def scan_theme(name: str, roots: list[Path]) -> dict[str, str]:
    """Best file of each icon: one of an application first, then the biggest up to 256."""
    best: dict[str, tuple[int, str]] = {}
    seen: set[str] = set()  # themes are full of links to other themes, and may link in a circle
    for root in roots:
        base = root / name
        if not base.is_dir():
            continue
        for folder, inside, files in os.walk(base, followlinks=True):
            real = os.path.realpath(folder)
            if real in seen:
                inside.clear()
                continue
            seen.add(real)
            inside.sort()  # apps before its link apps@2x
            if not files:
                continue
            inner = folder[len(str(base)):]
            score = size_of(inner) + (1000 if "/apps" in inner else 0) - (500 if "@" in inner else 0)
            for file in files:
                stem, kind = os.path.splitext(file)
                if kind not in KINDS:
                    continue
                key = stem.lower()
                if key not in best or score > best[key][0]:
                    best[key] = (score, f"{folder}/{file}")
    return {key: path for key, (_, path) in best.items() if os.path.exists(path)}


def desktop_entries() -> list[tuple[str, dict[str, str]]]:
    out: list[tuple[str, dict[str, str]]] = []
    seen: set[str] = set()
    for base in data_dirs():
        folder = base / "applications"
        for path in sorted(folder.rglob("*.desktop")):
            ident = str(path.relative_to(folder)).replace("/", "-")[: -len(".desktop")]
            if ident in seen:
                continue
            seen.add(ident)
            parser = configparser.RawConfigParser(strict=False, interpolation=None, delimiters=("=",), comment_prefixes=("#",))
            parser.optionxform = str  # type: ignore[assignment]
            try:
                parser.read_string(path.read_text(encoding="utf-8", errors="replace"))
                out.append((ident, dict(parser["Desktop Entry"])))
            except (OSError, KeyError, configparser.Error):
                continue
    return out


def program(command: str) -> str:
    """The program of an Exec line, or "" when it only starts another one."""
    try:
        words = shlex.split(command)
    except ValueError:
        words = command.split()
    for word in words:
        name = os.path.basename(word)
        if "=" in word and not word.startswith("/") or word.startswith("-") or name.lower() in BEFORE:
            continue
        return "" if name.lower() in WRAPPERS or word.startswith("%") else re.sub(r"\.(appimage|sh|exe|py)$", "", name, flags=re.I)
    return ""


def program_file(command: str) -> Path | None:
    """The file an Exec line starts."""
    try:
        words = shlex.split(command)
    except ValueError:
        return None
    for word in words:
        if word.startswith("-") or os.path.basename(word).lower() in BEFORE or "=" in word and not word.startswith("/"):
            continue
        found = shutil.which(word)
        return Path(os.path.realpath(found)) if found and os.path.basename(word).lower() not in WRAPPERS else None
    return None


def from_appimage(file: Path, wanted: list[str], out: Path) -> bool:
    """Its own picture, read out of the file. Nothing of it is run."""
    seven = shutil.which("7z") or shutil.which("7zz")
    with file.open("rb") as image:
        head = image.read(64)
        if head[8:10] != b"AI" or not seven:
            return False
        with tempfile.TemporaryDirectory(dir=out.parent) as temp:
            disk = file
            if head[10] == 2:  # behind the program lies a squashfs
                wide = head[4] == 2
                start = struct.unpack_from("<Q" if wide else "<I", head, 40 if wide else 32)[0]
                size, count = struct.unpack_from("<HH", head, 58 if wide else 46)
                image.seek(start + size * count)
                disk = Path(temp) / "disk"
                with disk.open("wb") as part:
                    shutil.copyfileobj(image, part, 1 << 22)
            listed = subprocess.run([seven, "l", "-ba", "-slt", disk], capture_output=True, text=True, timeout=30).stdout
            best = (0, "")
            for block in listed.split("\n\n"):
                path = (re.search(r"^Path = (.+)$", block, re.M) or ["", ""])[1]
                kind = os.path.splitext(path)[1].lower()
                size = int((re.search(r"^Size = (\d+)$", block, re.M) or ["", "0"])[1])
                if kind not in (".png", ".svg") or size < 200 or re.search(r"^Symbolic Link = .", block, re.M):
                    continue  # a link is a few bytes
                named = os.path.splitext(os.path.basename(path))[0].lower() in wanted
                score = size_of(os.path.dirname(path)) + (2000 if named else 0) + (1000 if "/icons/" in path else 0) + (500 if "/" not in path else 0)
                if (named or "/icons/" in path or "/" not in path) and score > best[0]:
                    best = (score, path)
            if not best[1]:
                return False
            picture = subprocess.run([seven, "x", "-so", disk, best[1]], capture_output=True, timeout=30).stdout
    return keep(picture, out)


def from_folder(file: Path, wanted: list[str], out: Path) -> bool:
    """A picture that lies beside the program, as those in /opt or in the home have."""
    folder = file.parent.parent if file.parent.name in ("bin", "lib") else file.parent
    if str(folder) in ("/", "/usr", "/usr/local", "/usr/bin", "/usr/lib", str(Path.home()), str(Path.home() / ".local"), str(Path.home() / ".local/share")):
        return False
    best, seen = (0, Path()), 0
    for base, inside, files in os.walk(folder):
        if len(Path(base).relative_to(folder).parts) >= 4:
            inside.clear()
        for name in files:
            seen += 1
            stem, kind = os.path.splitext(name.lower())
            if kind not in (".png", ".svg") or stem not in wanted and stem not in ("icon", "logo", "app", "appicon"):
                continue
            path = Path(base) / name
            score = min(path.stat().st_size, 200000) + (1000000 if stem in wanted else 0)
            if score > best[0]:
                best = (score, path)
        if seen > 5000:
            break
    return best[0] > 0 and keep(best[1].read_bytes(), out)


def keep(picture: bytes, out: Path) -> bool:
    vector = b"<svg" in picture[:4000]
    if not vector and not picture.startswith(b"\x89PNG"):
        return False
    out.with_suffix(".svg" if vector else ".png").write_bytes(picture)
    return True


def rescue(ident: str, entry: dict[str, str]) -> str:
    """The picture of a program that no theme has: some never install theirs. Looked for once for each version of the program."""
    file = program_file(entry.get("Exec", ""))
    if not file:
        return ""
    folder = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "muda/own-icons"
    try:
        out = folder / f"{re.sub(r'[^A-Za-z0-9_-]', '_', ident)}-{int(file.stat().st_mtime)}.none"  # .none: there is not one
        hit = next((str(p) for k in (".png", ".svg") if (p := out.with_suffix(k)).exists()), "")
        if hit or out.exists():
            return hit
        folder.mkdir(parents=True, exist_ok=True)
        wanted = [*names_of(entry.get("Icon", "")), *names_of(ident), program(entry.get("Exec", "")).lower()]
        if from_appimage(file, wanted, out) or from_folder(file, wanted, out):
            return next((str(p) for k in (".png", ".svg") if (p := out.with_suffix(k)).exists()), "")
        out.touch()
    except (OSError, subprocess.SubprocessError, struct.error, ValueError) as e:
        print(f"{ident}: {e}", file=sys.stderr)
    return ""


def names_of(icon: str) -> list[str]:
    """The name as written, without extension, without folder, the last part of org.example.App."""
    low = icon.strip().lower()
    bare = re.sub(r"\.(png|svgz?|xpm|ico)$", "", low)
    base = bare.rsplit("/", 1)[-1]
    out: list[str] = []
    for name in (low, bare, base, base.replace(" ", "-"), base.rsplit(".", 1)[-1]):
        if name and name not in out:
            out.append(name)
    return out


def by_role(roles: dict[str, dict], apps: dict[str, str], ids: dict[str, str], installed: set[str],
            own: dict[str, str], icons: dict[str, str]) -> dict[str, str]:
    """Window class, desktop id or role -> file, for the apps that have a role in this style."""
    out: dict[str, str] = {}
    for role, spec in roles.items():
        wanted = [str(i).strip().lower().removesuffix(".desktop") for i in spec.get("desktopIds") or []]
        wanted = [i for i in wanted if i]
        classes = [str(c).strip().lower() for c in spec.get("wmClasses") or []]
        first = next((i for i in wanted if i in installed or i == "muda-settings"), wanted[0] if wanted else "")
        icon = str(spec.get("icon") or "").strip()
        styled = next((icons[n] for n in names_of(icon) if n in icons), "") if icon else ""
        for key in {*wanted, *classes, first.rsplit(".", 1)[-1]} - {""}:
            # A style that leaves this app alone: the picture it was installed with
            file = styled or own.get(key) or own.get(ids.get(key, "").lower()) or apps.get(key, "")
            if file:
                out[key] = file
        if styled or first in out:
            out.setdefault(role.lower(), styled or out[first])
    return out


def build(theme: str, style: str = "", roles: dict[str, dict] | None = None) -> dict[str, object]:
    roots = icon_roots()
    order = chain(theme, roots)
    icons: dict[str, str] = {}
    for name in order:
        found = scan_theme(name, roots)
        for key, path in found.items():
            icons.setdefault(key, path)
    installed_with = found  # hicolor is the last one
    for base in [*data_dirs(), Path("/usr/share")]:
        for path in sorted((base / "pixmaps").glob("*")):
            if path.suffix in KINDS:
                icons.setdefault(path.stem.lower(), str(path))

    entries = desktop_entries()
    if style in OFFICIAL:
        # As Windows does: the picture each program ships, not one redrawn by the theme. The
        # genuine Windows pictures and those of the roles (Explorer, Terminal, ...) stay
        shipped = {p.stem.lower(): str(p) for base in reversed([*data_dirs(), Path("/usr/share")])
                   for p in sorted((base / "pixmaps").glob("*")) if p.suffix in KINDS and p.exists()} | installed_with
        styled = {n for spec in (roles or {}).values() for n in names_of(str(spec.get("icon") or ""))}
        for _, entry in entries:
            for key in names_of(entry.get("Icon", "")):
                if key in shipped and key not in styled and "/muda/private/" not in icons.get(key, ""):
                    icons[key] = shipped[key]

    # A picture that nobody installed: the one inside the program or beside it, before those of other themes, which take long
    for ident, entry in entries:
        icon = entry.get("Icon", "").strip()
        if not entry.get("Exec") or entry.get("NoDisplay", "").lower() == "true" or icon.startswith("/") and os.path.exists(icon):
            continue
        if not any(n in icons for n in (*names_of(icon), *names_of(ident), program(entry["Exec"]).lower())):
            if file := rescue(ident, entry):
                for name in names_of(icon) or names_of(ident):
                    icons.setdefault(name, file)

    wanted = {icon for _, e in entries if (icon := e.get("Icon", "").strip()) and not icon.startswith("/")
              and not any(n in icons for n in names_of(icon))}
    if wanted:
        # Only other themes have it. Any picture of the app is better than a neutral one
        left = {t.name for r in roots for t in r.iterdir() if t.is_dir()} - set(order)
        for name in sorted(left):
            found = scan_theme(name, roots)
            for icon in list(wanted):
                hit = next((found[n] for n in names_of(icon) if n in found), "")
                if hit:
                    icons[names_of(icon)[0]] = hit
                    wanted.discard(icon)
            if not wanted:
                break

    here = Path(__file__).resolve().parent
    generic = next((icons[n] for n in ("application-x-executable", "application-default-icon", "exec") if n in icons),
                   str(here / "application.svg"))

    apps: dict[str, str] = {}
    ids: dict[str, str] = {}
    own: dict[str, str] = {}
    keys: list[list[tuple[str, str, str]]] = [[], [], [], [], []]
    for ident, entry in entries:
        icon = entry.get("Icon", "").strip()
        if icon.startswith("file://"):
            icon = icon[7:]
        file = icon if icon.startswith("/") and os.path.exists(icon) else \
            next((icons[n] for n in names_of(icon) if n in icons), "") if icon else ""
        # A picture by its path, which the style has made its own version of (modules/icons)
        redrawn = icons.get(ident.lower(), "") if icon.startswith("/") else ""
        if "/muda/icons/" in os.path.realpath(redrawn):
            icons[icon] = file = redrawn
        if not file:
            file = next((icons[n] for n in (*names_of(ident), program(entry.get("Exec", "")).lower()) if n in icons), "")
        plain = next((installed_with[n] for n in names_of(icon) if n in installed_with), "")
        if plain and "/muda/icons/" not in os.path.realpath(file):
            own[ident.lower()] = plain
        for level, key in enumerate((ident, entry.get("StartupWMClass", ""), ident.rsplit(".", 1)[-1],
                                     program(entry.get("Exec", "")), entry.get("Name", ""))):
            if key.strip():
                keys[level].append((key.strip().lower(), ident, file))
    # The surest key first, so that a program with ten entries does not name the wrong one
    for level in keys:
        for key, ident, file in level:
            ids.setdefault(key, ident)
            if file:
                apps.setdefault(key, file)
    installed = {ident.lower() for ident, _ in entries}
    classes = {**apps, **by_role(roles or {}, apps, ids, installed, own, icons)}
    return {"theme": theme, "style": style, "classes": classes, "icons": icons, "apps": apps, "ids": ids, "generic": generic}


def of_style(style: str, mode: str = "dark") -> str:
    """Muda beside another desktop leaves the theme of the programs alone (themes/keep.py): its own
    panels still show the icons of the style, the first of its list that is here."""
    script = Path(os.environ.get("MUDA_THEMES_SCRIPT") or "")
    if script.name != "keep.py" or not re.fullmatch(r"[\w-]+", style):
        return ""
    private = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share") / "muda/private/windows-icons/icons"
    roots = [private, Path.home() / ".icons"] + [d / "icons" for d in data_dirs()]
    try:
        themes = json.loads((script.parent / "profiles" / f"{style}.json").read_text(encoding="utf-8"))["modes"][mode]["icon_theme"]
        return next((t for t in themes if any((r / t).is_dir() for r in roots)), "")
    except (OSError, ValueError, KeyError, TypeError):
        return ""


def current_theme() -> str:
    """What the style chose, else what KDE uses."""
    state = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "muda/theme-state.json"
    try:
        data = json.loads(state.read_text(encoding="utf-8"))
        if data.get("applied") and data["resolved"].get("icon_theme"):
            return str(data["resolved"]["icon_theme"])
    except (OSError, ValueError, KeyError, AttributeError, TypeError):
        pass
    if os.environ.get("QS_ICON_THEME"):
        return os.environ["QS_ICON_THEME"]
    config = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
    try:
        found = re.search(r"^\[Icons\][^\[]*?^Theme\s*=\s*(\S+)", (config / "kdeglobals").read_text(encoding="utf-8"), re.M | re.S)
        if found:
            return found.group(1)
    except OSError:
        pass
    return "breeze"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("out", type=Path)
    parser.add_argument("--theme", default="")
    parser.add_argument("--style", default="")
    parser.add_argument("--mode", choices=("dark", "light"), default="dark")
    parser.add_argument("--roles", type=json.loads, default={})
    args = parser.parse_args()
    text = json.dumps(build(args.theme or of_style(args.style, args.mode) or current_theme(), args.style, args.roles), ensure_ascii=False, sort_keys=True)
    try:
        if args.out.read_text(encoding="utf-8") == text:
            print("same")
            return 0
    except OSError:
        pass
    args.out.parent.mkdir(parents=True, exist_ok=True)
    handle, temp = tempfile.mkstemp(dir=args.out.parent, prefix=".icons.")
    with os.fdopen(handle, "w", encoding="utf-8") as file:
        file.write(text)
    os.replace(temp, args.out)
    print("changed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
