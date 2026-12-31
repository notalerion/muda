#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Reversible per-style Dolphin file manager configuration module (role: files).

Implements docs/MODULES.md and docs/tasks/43-files.md / 50-dolphin.md:
- `windows`: Windows 11 File Explorer layout (tabs on top, back/forward/up/refresh,
  breadcrumb bar, search on right, command bar New/Cut/Copy/Paste/Rename/Delete/Sort/View,
  Details view by default, 16 px icons, Windows 11 dark/light palette, double-click open).
- `nothing`: clean minimal monochrome layout (7 icon-only toolbar actions, compact chrome,
  strictly monochrome dark/light palette, Muda-Nothing / Muda-Nothing-Light icons, and the
  black folders of Monotile while modules/icons has not built them or is off).
- `default`: zero overrides, zero generated files; switching to default removes ours.

Safety & isolation (verified against docs/reviews/50-files-module.md):
- `launch` NEVER modifies XDG_CONFIG_HOME or XDG_DATA_HOME; it only prepends our
  read-only overlay dirs to XDG_CONFIG_DIRS and XDG_DATA_DIRS. Trash, user Dolphin
  customizations, and child apps opened from Dolphin always use the user's real home dirs.
- Never recursively deletes (rmtree) any directory: tracks every managed file we write
  in files-manifest.json and unlinks ONLY our own files by name, pruning empty dirs with
  rmdir only. Any foreign file inside our profile directory is preserved untouched.
- Never writes release/repository paths into user config or .desktop files.
- Sets inode/directory in mimeapps.list ONLY with explicit consent (respecting
  XDG_CONFIG_HOME) and setting set_default_for_folders=true, with exclusive lock,
  symlink guard, duplicate-section guard, preserved file mode, surrogateescape for
  non-UTF-8 bytes, write-ahead backup, and permanent respect for later user edits.
"""

from __future__ import annotations

import argparse
import contextlib
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
from collections.abc import Callable
from dataclasses import dataclass, field
from functools import partial
from pathlib import Path
from typing import Any
from urllib.parse import quote

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import hooks  # noqa: E402
import ini  # noqa: E402

MODULE_ROOT = Path(__file__).resolve().parent
# Beside this file in a copy of the modules alone, else where plugins/explorer/build.sh puts it
EXPLORER_PLUGIN = next((p for p in (MODULE_ROOT / "muda-explorer.so",) if p.is_file()), MODULE_ROOT.parents[1] / "build" / "plugins" / "muda-explorer.so")
REPO_ROOT = MODULE_ROOT.parent.parent
TWIN = MODULE_ROOT.parent / "twins" / "open"
PREVIEW = MODULE_ROOT / "preview"
THEMES_PROFILES_DIR = REPO_ROOT / "themes" / "profiles"
APPS_STYLES_DIR = REPO_ROOT / "modules" / "apps" / "styles"

STYLES = MODULE_ROOT / "styles"
VALID_MODES = ("dark", "light")

LOCK_FILENAME = "files.lock"
STATE_FILENAME = "files-state.json"
MANIFEST_FILENAME = "files-manifest.json"
MIME_BACKUP_FILENAME = "files-mime-backup.json"
MIME_REL = "mimeapps.list"
FOLDERS = ("Default Applications", "inode/directory")
USER_NOTE_FILENAME = "files-user-note.json"
# Dolphin reads these two only from the user's own data folder
PLACES_REL = "user-places.xbel"
FILE_MANAGER_BUS = "org.freedesktop.FileManager1"
VIEW_REL = "dolphin/view_properties/global/.directory"
HIDDEN_PLACE_GROUPS = ("Remote", "RecentlySaved", "SearchFor", "Tags")
SMALL_PLACES = {
    "user-desktop": ("folder-desktop",),
    "folder-documents": ("folder-document",),
    "folder-download": ("folder-downloads",),
    "folder-music": ("folder-sound",),
    "folder-pictures": ("folder-images", "folder-image"),
    "folder-videos": ("folder-video",),
}
SMALL_SIZES = ("16", "22", "24")
DISK_ROOT, PLACES_ONE_MAY_ENTER = "/data/", ("projects", "machines")
PLACES_OF_INSTALLER = {*PLACES_ONE_MAY_ENTER, "backups", "memory"}
DESKTOP_ID = "muda-files.desktop"
MARKER_FILENAME = ".muda-files-managed"

# Fast, local-only preview plugins (no video/office/blender/raw/ebook/directory/text plugins)
FAST_LOCAL_PREVIEW_PLUGINS = "imagethumbnail,jpegthumbnail,svgthumbnail"

DEFAULT_SETTINGS: dict[str, Any] = {
    "set_default_for_folders": True,
    "details_view_default": True,
    "show_hidden_files": False,
    "local_previews": True,
    "max_preview_mb": 10,
    "single_click_open": False,
}

# From: https://github.com/TheKimi7/monotile (modules/icons/CREDITS.md)
BLACK_PLACES = REPO_ROOT / "modules/icons/vendor/monotile/base/Monotile-Base/64x64/places"
MORE_FOLDERS = {
    "folder-image": "folder-pictures",
    "folder-sound": "folder-music",
    **dict.fromkeys(("folder-blue", "folder-root", "folder-home", "folder-text", "folder-saved-search", "folder-bookmark", "folder-new", "inode-directory", "system-file-manager"), "folder"),
}


def quote_desktop_exec_arg(arg: str) -> str:
    """Quote an Exec= argument per the Freedesktop Desktop Entry Specification."""
    specials = set(' \t\n"\'\\><~|&;$*?#()`')
    if not any(ch in specials for ch in arg):
        return arg
    escaped = arg.replace("\\", "\\\\").replace('"', '\\"').replace("$", "\\$").replace("`", "\\`")
    return f'"{escaped}"'


def resolve_user_home(config_dir: Path) -> Path:
    env_home = os.environ.get("HOME", "").strip()
    if env_home:
        return Path(env_home)
    return config_dir.parent


def find_symlink_in_relpath(base: Path, rel: str) -> Path | None:
    cur = base
    for part in Path(rel).parts:
        cur = cur / part
        if cur.is_symlink():
            return cur
    return None


def normalize_settings(raw: dict[str, Any] | None) -> dict[str, Any]:
    s = dict(DEFAULT_SETTINGS)
    if not isinstance(raw, dict):
        return s
    for bkey in (
        "set_default_for_folders",
        "details_view_default",
        "show_hidden_files",
        "local_previews",
        "single_click_open",
    ):
        if isinstance(raw.get(bkey), bool):
            s[bkey] = raw[bkey]
    mb = raw.get("max_preview_mb")
    if isinstance(mb, int) and not isinstance(mb, bool) and 1 <= mb <= 50:
        s["max_preview_mb"] = mb
    return s


def filled(own: dict[str, Any], usual: dict[str, Any]) -> dict[str, Any]:
    """`own`, and what it leaves out or gives in another form from `usual`"""
    def one(key: str, value: Any) -> Any:
        if key not in usual:
            return value
        if isinstance(value, dict) and isinstance(usual[key], dict):
            return filled(value, usual[key])
        return value if type(value) is type(usual[key]) else usual[key]

    return {key: one(key, value) for key, value in own.items()} | {key: value for key, value in usual.items() if key not in own}


@dataclass(frozen=True)
class Style:
    """A style that has a folder of its own in styles/, or the one it extends; the user's folder comes before the shipped one"""

    name: str
    layers: tuple[tuple[str, Path], ...]

    @staticmethod
    def of(styles: list[str], config_dir: Path) -> Style | None:
        folders = (config_dir / "muda" / "modules" / "files" / "styles", STYLES)

        layers = tuple((name, folder / name) for name in styles for folder in folders if (folder / name).is_dir())
        return Style(layers[0][0], layers) if layers else None

    @property
    def names(self) -> list[str]:
        return list(dict.fromkeys(name for name, _ in self.layers))

    def file(self, name: str) -> Path | None:
        return next((folder / name for _, folder in self.layers if (folder / name).is_file()), None)

    def pictures(self, folder: str) -> list[Path]:
        found = {src.name: src for _, layer in reversed(self.layers) for src in (layer / folder).glob("*.svg")}
        return [found[name] for name in sorted(found)]

    def says(self, part: str) -> dict[str, Any]:
        said = (hooks.read_json(STYLES / "usual.json") or {})[part]
        for _, folder in reversed(self.layers):
            said = filled(hooks.read_json(folder / f"{part}.json") or {}, said)
        return said

    def theme(self, mode: str) -> dict[str, Any]:
        """Letters, icons and colours: the profile file that themes/apply.py gives to the other programs"""
        said: dict[str, Any] = {}
        for name in reversed(self.names):
            said |= ((hooks.read_json(THEMES_PROFILES_DIR / f"{name}.json") or {}).get("modes") or {}).get(mode) or {}
        return said


def resolve_apps_identity(style: Style, config_dir: Path, apps_styles_dir: Path = APPS_STYLES_DIR) -> tuple[str, str]:
    """Read file-manager name and icon from @apps- style map; degrade cleanly if absent."""
    usual = (style.says("dolphin")["name"], "system-file-manager")
    name, icon = usual
    for path in (folder / f"{each}.json" for each in reversed(style.names) for folder in (apps_styles_dir, config_dir / "muda" / "modules" / "apps" / "styles")):
        data = hooks.read_json(path)
        if not data or data.get("format") != 1:
            continue
        roles = data.get("roles")
        if not isinstance(roles, dict):
            continue
        spec = roles.get("files")
        if not isinstance(spec, dict) or spec.get("preserveOriginal"):
            continue
        if isinstance(spec.get("name"), str) and spec["name"].strip():
            name = spec["name"].strip()
        if isinstance(spec.get("icon"), str) and spec["icon"].strip():
            icon = spec["icon"].strip()

    return hooks.desktop_value(name) or usual[0], hooks.desktop_value(icon) or usual[1]


def read_xdg_user_dirs(config_dir: Path, home: Path) -> dict[str, Path]:
    """Read XDG user directories from user-dirs.dirs, falling back to standard folders."""
    defaults = {
        "DESKTOP": home / "Desktop",
        "DOWNLOAD": home / "Downloads",
        "DOCUMENTS": home / "Documents",
        "PICTURES": home / "Pictures",
        "MUSIC": home / "Music",
        "VIDEOS": home / "Videos",
    }
    ud_file = config_dir / "user-dirs.dirs"
    if not ud_file.is_file():
        return defaults
    try:
        text = ud_file.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return defaults

    for line in text.splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        k = k.strip()
        if not k.startswith("XDG_") or not k.endswith("_DIR"):
            continue
        short = k[4:-4]
        if short not in defaults:
            continue
        val = v.strip()
        if len(val) >= 2 and val[0] == val[-1] and val[0] in ('"', "'"):
            val = val[1:-1]
        if val.startswith("$HOME/"):
            resolved = home / val[6:]
        elif val == "$HOME":
            resolved = home
        elif val.startswith("/"):
            resolved = Path(val)
        else:
            continue
        defaults[short] = resolved
    return defaults


def xml_escape(text: str) -> str:
    """That of xml.sax.saxutils, which loads all of urllib.request for it"""
    return text.replace("&", "&amp;").replace(">", "&gt;").replace("<", "&lt;")


def file_uri(path: Path) -> str:
    return "file://" + quote(str(path), safe="/:@")


def build_user_places_xbel(config_dir: Path, home: Path) -> str:
    """Places of a user who has none yet: the home folders; Dolphin adds the drives itself."""
    dirs = read_xdg_user_dirs(config_dir, home)

    entries = [(home, "Home", "user-home")]
    for key, title, icon in (
        ("DESKTOP", "Desktop", "user-desktop"),
        ("DOCUMENTS", "Documents", "folder-documents"),
        ("DOWNLOAD", "Downloads", "folder-downloads"),
        ("PICTURES", "Pictures", "folder-pictures"),
        ("MUSIC", "Music", "folder-music"),
        ("VIDEOS", "Videos", "folder-videos"),
    ):
        if dirs[key].is_dir() and dirs[key] != home:
            entries.append((dirs[key], title, icon))

    parts = [
        '<?xml version="1.0" encoding="UTF-8"?>',
        "<!DOCTYPE xbel>",
        '<xbel xmlns:bookmark="http://www.freedesktop.org/standards/desktop-bookmarks"'
        ' xmlns:kdepriv="http://www.kde.org/kdepriv"'
        ' xmlns:mime="http://www.freedesktop.org/standards/shared-mime-info">',
        " <info>",
        '  <metadata owner="http://www.kde.org">',
        "   <kde_places_version>4</kde_places_version>",
        # Else KDE adds its recent files again
        "   <withRecentlyUsed>true</withRecentlyUsed>",
        "   <withBaloo>true</withBaloo>",
        "   <GroupState-Places-IsHidden>false</GroupState-Places-IsHidden>",
        "   <GroupState-Remote-IsHidden>true</GroupState-Remote-IsHidden>",
        "   <GroupState-Devices-IsHidden>false</GroupState-Devices-IsHidden>",
        "   <GroupState-RemovableDevices-IsHidden>false</GroupState-RemovableDevices-IsHidden>",
        "   <GroupState-Tags-IsHidden>true</GroupState-Tags-IsHidden>",
        "   <GroupState-SearchFor-IsHidden>true</GroupState-SearchFor-IsHidden>",
        "   <GroupState-RecentlySaved-IsHidden>true</GroupState-RecentlySaved-IsHidden>",
        "  </metadata>",
        " </info>",
    ]
    parts.extend(place_xml(*entry) for entry in entries)
    parts.append("</xbel>\n")
    return "\n".join(parts)


def place_xml(path: Path, title: str, icon: str, system: bool = True) -> str:
    lines = [
        f' <bookmark href="{xml_escape(file_uri(path))}">',
        f"  <title>{title}</title>",
        "  <info>",
        '   <metadata owner="http://freedesktop.org">',
        f'    <bookmark:icon name="{icon}"/>',
        "   </metadata>",
        '   <metadata owner="http://www.kde.org">',
        f"    <ID>muda-{title.lower()}</ID>",
        *(["    <isSystemItem>true</isSystemItem>"] if system else []),
        "   </metadata>",
        "  </info>",
        " </bookmark>",
    ]
    return "\n".join(lines)


def second_disk(etc: Path = Path("/etc"), dev: Path = Path("/dev")) -> tuple[dict[str, str], Path | None]:
    """The disks whose place KDE would choose wrongly, { uuid: name of the device }, and where a person may enter.

    Several places of one btrfs are one device for KDE, and it opens the first by name: /data/backups, of root alone.
    """
    try:
        rows = [line.split() for line in (etc / "fstab").read_text(encoding="utf-8").splitlines()]
    except (OSError, ValueError):
        return {}, None
    rows = [row for row in rows if len(row) > 2 and not row[0].startswith("#")]
    system = {row[0] for row in rows if row[1] == "/"}
    disks: dict[str, set[str]] = {}
    for source, at, *_ in rows:
        if at.startswith(DISK_ROOT) and source not in system:
            disks.setdefault(source, set()).add(at[len(DISK_ROOT):])
    found: dict[str, str] = {}
    enter = None
    for source, places in disks.items():
        inside = next((Path(DISK_ROOT, p) for p in PLACES_ONE_MAY_ENTER if p in places), None)
        if len(places) == 1 or not places <= PLACES_OF_INSTALLER or not inside:
            continue
        name = source.rpartition("/")[2]
        nodes = [dev / "disk/by-uuid" / source[5:]] if source.startswith("UUID=") else [Path(source), dev / "disk/by-partlabel" / name]
        real = {node.resolve() for node in nodes if node.exists()}
        with contextlib.suppress(OSError):
            found |= {link.name: link.resolve().name for link in (dev / "disk/by-uuid").iterdir() if link.resolve() in real}
        enter = enter or inside
    return found, enter


def device_xml(uuid: str, device: str) -> str:
    """As KDE notes a drive, but not shown"""
    udi = "/org/freedesktop/UDisks2/block_devices/" + re.sub(r"[^A-Za-z0-9]", lambda m: f"_{ord(m[0]):02x}", device)
    return (
        ' <separator>\n  <info>\n   <metadata owner="http://www.kde.org">\n'
        f"    <UDI>{udi}</UDI>\n    <isSystemItem>true</isSystemItem>\n    <uuid>{xml_escape(uuid)}</uuid>\n"
        "    <IsHidden>true</IsHidden>\n   </metadata>\n  </info>\n </separator>"
    )


def build_dolphinrc(says: dict[str, Any], settings: dict[str, Any], icon_theme: str) -> str:
    changes = {
        "KDE": {"SingleClick": "true" if settings["single_click_open"] else "false"},
        "PreviewSettings": {
            "Plugins": FAST_LOCAL_PREVIEW_PLUGINS if settings["local_previews"] else "",
            "MaximumSize": str(int(settings["max_preview_mb"]) * 1024 * 1024),
        },
    }
    row_icon = next((str(size) for theme, size in says["rowIcon"].items() if icon_theme.startswith(theme)), None)
    if row_icon:
        changes["DetailsMode"] = {"IconSize": row_icon, "PreviewSize": row_icon}
    for section, values in says["dolphinrc"].items():
        changes[section] = changes.get(section, {}) | values
    return ini.patched((STYLES / "dolphinrc").read_text(encoding="utf-8"), ini.flat(changes))


def build_view_properties(says: dict[str, Any], settings: dict[str, Any]) -> str:
    """Build Dolphin's global view properties (.directory)."""
    view_mode = 1 if settings["details_view_default"] else 0  # 1=DetailsView, 0=IconsView
    previews = "true" if settings["local_previews"] else "false"
    hidden = "true" if settings["show_hidden_files"] else "false"
    roles = ",".join(f"Details_{role}" for role in says["columns"])
    widths = ",".join(map(str, says["columnWidths"]))
    return (
        "[Dolphin]\n"
        "Version=4\n"
        f"ViewMode={view_mode}\n"
        f"PreviewsShown={previews}\n"
        "SortFoldersFirst=true\n"
        "SortRole=text\n"
        "SortOrder=0\n"
        f"VisibleRoles={roles}\n"
        "GroupedSorting=false\n"
        + (f"HeaderColumnWidths={widths}\n" if widths else "") + "\n"
        "[Settings]\n"
        f"HiddenFilesShown={hidden}\n"
    )


def write_black_folders(data_out: Path, mode: str, laid: Laid) -> str:
    """The folders of Monotile, until modules/icons has built its theme or where it is off; without them Breeze"""
    light = mode == "light"
    breeze = "breeze" if light else "breeze-dark"
    icons = {src.stem.replace("-black", "", 1): src for src in BLACK_PLACES.glob("*-black*.svg")}
    if "folder" not in icons:
        return breeze
    icons |= {name: BLACK_PLACES / f"{name}.svg" for name in ("user-trash", "user-trash-full", "network-workgroup")}
    icons |= {name: icons.get(like, icons["folder"]) for name, like in MORE_FOLDERS.items()}
    name = "Muda-Files-Nothing-Light" if light else "Muda-Files-Nothing-Dark"
    theme = data_out / "icons" / name
    index = (
        "[Icon Theme]\n"
        f"Name={name}\n"
        "Comment=Folders of Monotile for the file manager of nothing\n"
        f"Inherits={'Muda-Nothing-Light' if light else 'Muda-Nothing'},{breeze},Adwaita,hicolor\n"
        "Directories=scalable/places\n\n"
        "[scalable/places]\nContext=Places\nSize=64\nMinSize=16\nMaxSize=256\nType=Scalable\n"
    )
    for path, content in {
        theme / "index.theme": index,
        **{theme / "scalable/places" / f"{icon}.svg": src.read_bytes() for icon, src in icons.items() if src.is_file()},
    }.items():
        laid.write(path, content)
    return name


def has_icon_theme(name: str, data_dir: Path) -> bool:
    search = [
        data_dir / "muda" / "private" / "windows-icons" / "icons",
        data_dir / "muda" / "private" / "windows-icons",
        data_dir / "muda" / "icons",
        data_dir / "icons",
        Path("/usr/share/icons"),
        Path("/usr/local/share/icons"),
    ]
    for base in search:
        if (base / name / "index.theme").is_file():
            return True
    return False


def choose_icon_theme(style: Style, mode: str, data_dir: Path, data_out: Path, laid: Laid) -> str:
    breeze = "breeze" if mode == "light" else "breeze-dark"
    wanted = style.theme(mode).get("icon_theme") or []
    black = style.says("dolphin")["blackFolders"]
    name = next((name for name in (wanted[:1] if black else wanted) if has_icon_theme(name, data_dir)), None)
    if name is None:
        return write_black_folders(data_out, mode, laid) if black else breeze
    built = data_dir / "muda" / "icons" / name
    if (built / "index.theme").is_file() and not (data_dir / "icons" / name / "index.theme").is_file():
        laid.link(str(built), data_out / "icons" / name)
    return name


def choose_qt_style() -> str:
    """Breeze follows the colours of the scheme; Kvantum themes bring their own, which left black on black."""
    dirs = ("/usr/lib/qt6/plugins/styles", "/usr/lib64/qt6/plugins/styles")
    return "Breeze" if any(Path(d, "breeze6.so").is_file() for d in dirs) else "Fusion"


def load_color_scheme_text(style: Style, mode: str) -> str:
    """The colours of the style, else the free schemes its profile file names, else Breeze"""
    env_root = os.environ.get("MUDA_REPO_ROOT", "").strip()
    folders = [*([Path(env_root) / "themes" / "profiles"] if env_root else []), THEMES_PROFILES_DIR, *(folder.parent for _, folder in style.layers), Path("/usr/share/color-schemes")]
    names = [f"{style.name}-{mode}", *(style.theme(mode).get("kde_color_scheme") or []), f"Breeze{mode.title()}"]
    found = next((path for name in names for path in (folder / f"{name}.colors" for folder in folders) if path.is_file()), None)
    return found.read_text(encoding="utf-8") if found else ""


def write_overlay_kdeglobals_and_qtengine(*, style: Style, mode: str, icon_theme: str, qt_style: str, cfg_out: Path, laid: Laid) -> None:
    """Write XDG_CONFIG_DIRS fallback kdeglobals/qtengine files inside our overlay dir.

    Copies the color scheme into cfg_out/qtengine/muda-dolphin.colors so no release/repo
    path is ever written into config files.
    """
    cs_text = load_color_scheme_text(style, mode)
    cs_sections = ini.read(cs_text)

    look = style.theme(mode)
    family, size = (look.get("font") or ["Inter"])[0], int(look.get("font_size") or 10)

    changes: dict[str, dict[str, str | None]] = {
        "KDE": {"widgetStyle": qt_style},
        "Icons": {"Theme": icon_theme},
    }
    general_patch: dict[str, str | None] = {
        "font": f"{family},{size},-1,5,50,0,0,0,0,0",
        "ColorScheme": cs_sections.get("General", {}).get("ColorScheme") or f"Muda{style.name.title()}{mode.title()}",
    }
    changes["General"] = general_patch

    for sec, kvs in cs_sections.items():
        if sec.startswith("Colors:") or sec.startswith("ColorEffects:") or sec == "WM":
            changes[sec] = dict(kvs)
    if style.says("dolphin")["markKeepsText"] and "Colors:Selection" in changes:
        changes["Colors:Selection"].update({k: v for k, v in cs_sections.get("Colors:View", {}).items() if k.startswith("Foreground")})

    # [$i]: these colours, font and icons win over the user's kdeglobals, for this program only
    laid.write(cfg_out / "kdeglobals", re.sub(r"(?m)^([^\[#=\n][^=\n]*)=", r"\1[$i]=", ini.patched("", ini.flat(changes))))

    qt_out_dir = cfg_out / "qtengine"
    local_colors_path = qt_out_dir / "muda-dolphin.colors"
    if cs_text:
        laid.write(local_colors_path, cs_text)

    qt_cfg: dict[str, Any] = {
        "theme": {
            "style": qt_style,
            "iconTheme": icon_theme,
            "font": {"family": family, "size": size},
        }
    }
    if cs_text:
        qt_cfg["theme"]["colorScheme"] = str(local_colors_path)
    laid.write(qt_out_dir / "config.json", json.dumps(qt_cfg, indent=2, sort_keys=True, ensure_ascii=False) + "\n")


NEW_WINDOW_SCRIPT = """#!/usr/bin/env bash
# Managed by muda modules/files. Dolphin opens its new windows with the command "dolphin".
exec "$(dirname -- "${BASH_SOURCE[0]}")/../../../launch" "$@"
"""


def build_desktop_entry(style: str, name: str, icon: str, launch_path: Path) -> str:
    safe_name = hooks.desktop_value(name)
    safe_icon = hooks.desktop_value(icon)
    safe_style = hooks.desktop_value(style)
    quoted_launch = quote_desktop_exec_arg(str(launch_path))
    return (
        "[Desktop Entry]\n"
        "Type=Application\n"
        f"Name={safe_name}\n"
        "GenericName=File Manager\n"
        "Comment=Browse and manage files\n"
        f"Icon={safe_icon}\n"
        f"Exec={quoted_launch} %u\n"
        "TryExec=dolphin\n"
        "Terminal=false\n"
        "Categories=Qt;KDE;System;FileTools;FileManager;\n"
        "MimeType=inode/directory;\n"
        "StartupWMClass=org.kde.dolphin\n"
        "Keywords=files;folders;dolphin;explorer;file manager;\n"
        "X-Muda-Managed=true\n"
        "X-Muda-Role=files\n"
        f"X-Muda-Style={safe_style}\n"
    )


@dataclass
class Laid:
    """What we have written into our two folders, by name"""

    files: set[Path] = field(default_factory=set)
    links: set[Path] = field(default_factory=set)

    def write(self, path: Path, content: str | bytes, *, executable: bool = False) -> None:
        hooks.write(path, content, executable=executable)
        self.files.add(path)

    def link(self, target: str, path: Path) -> None:
        hooks.link(target, path)
        self.links.add(path)

    @staticmethod
    def noted(state_dir: Path) -> Laid:
        data = hooks.read_json(state_dir / "muda" / MANIFEST_FILENAME) or {}
        named = data if data.get("version") == 1 else {}
        return Laid(*({Path(p) for p in named.get(kind) or [] if isinstance(p, str)} for kind in ("files", "links")))

    def note(self, state_dir: Path) -> None:
        path = state_dir / "muda" / MANIFEST_FILENAME
        if self.files or self.links:
            hooks.write_json(path, {"version": 1, "files": sorted(map(str, self.files)), "links": sorted(map(str, self.links))})
        else:
            path.unlink(missing_ok=True)


def take_ours_away(roots: tuple[Path, Path], state_dir: Path, keep: Laid) -> bool:
    """What an earlier run wrote and this one did not; a file of somebody else in our folders stays. What cannot go stays noted"""
    before = Laid.noted(state_dir)
    if not keep.files:
        before.links |= {root / "current" for root in roots}
        before.files |= {roots[0] / "launch", *(root / MARKER_FILENAME for root in roots)}
    gone = {p for p in before.links - keep.links if p.is_symlink()} | {p for p in before.files - keep.files if p.is_file() and not p.is_symlink()}
    for root in roots:
        real = {p.parent.resolve() / p.name for p in gone}
        hooks.take_away(root, [str(p.relative_to(root.resolve())) for p in real if p.is_relative_to(root.resolve())])
    left = {p for p in gone if os.path.lexists(p)}
    Laid(keep.files | left & before.files, keep.links | left & before.links).note(state_dir)
    return gone != left


def _give_back(base: Path, rel: str, warnings: list[str], without_ours: Callable[[str], str | None]) -> bool | None:
    """The one way ours leaves a file of the user. `without_ours` gives its text without ours, or None where nothing of the user is in it.

    True: changed; False: nothing of ours was there; None: must be left alone, so the note about it stays.
    """
    try:
        now = _read_user_file(base, rel, warnings)
        left = now if now is None else without_ours(now)
    except (OSError, ValueError):
        return None
    if now == left:
        return False
    if left is None:
        (base / rel).unlink()
    else:
        hooks.write(base / rel, left)
    return True


def _folder_handler(text: str, warnings: list[str]) -> str | None:
    if sum(name == FOLDERS[0] for name, _ in ini.groups_of(text)) > 1:
        warnings.append(f"skipping {MIME_REL}: duplicate [Default Applications] section")
        raise ValueError(MIME_REL)
    return ini.read(text).get(FOLDERS[0], {}).get(FOLDERS[1])


def apply_mime_default(config_dir: Path, state_dir: Path, *, wanted: bool) -> tuple[bool, list[str]]:
    """Our window as the program for folders, when the user wants it. What the user chooses later stays"""
    warnings: list[str] = []
    note_path = state_dir / "muda" / MIME_BACKUP_FILENAME
    if not wanted:
        revert_mime_default(config_dir, state_dir, warnings)
        return False, warnings
    try:
        now = _read_user_file(config_dir, MIME_REL, warnings)
        handler = _folder_handler(now or "", warnings)
    except (OSError, ValueError):
        return False, warnings

    ours = f"{DESKTOP_ID};"
    note = hooks.read_json(note_path)
    if note is None:
        hooks.write_json(note_path, {
            "version": 1,
            "config_dir": str(config_dir),
            "existed": now is not None,
            "old": handler,
            "ours": [ours, DESKTOP_ID],
        })
    elif handler not in (note.get("ours") or [ours, DESKTOP_ID]):
        warnings.append(f"{MIME_REL}: user changed inode/directory out of band; leaving user choice untouched")
        return False, warnings
    if handler != ours:
        hooks.write(config_dir / MIME_REL, ini.patched(now or "", {FOLDERS: ours}))
    return True, warnings


def revert_mime_default(config_dir: Path, state_dir: Path, warnings: list[str]) -> bool:
    note_path = state_dir / "muda" / MIME_BACKUP_FILENAME
    if not note_path.is_file():
        return False
    note = hooks.read_json(note_path)
    if note is None or note.get("version") != 1:
        warnings.append(f"corrupt mime backup {note_path}; leaving {MIME_REL} untouched")
        return False

    def without_ours(text: str) -> str | None:
        if _folder_handler(text, warnings) not in (note.get("ours") or [f"{DESKTOP_ID};", DESKTOP_ID]):
            return text
        left = ini.patched(text, {FOLDERS: note.get("old")})
        return left if left.strip() or note.get("existed") else None

    given = _give_back(config_dir, MIME_REL, warnings, without_ours)
    if given is not None:
        note_path.unlink()
    return given is True


def _place_group_re(group: str, state: str) -> re.Pattern[str]:
    return re.compile(rf"(<GroupState-{group}-IsHidden>){state}(</GroupState-{group}-IsHidden>)")


def _own_places(text: str) -> list[tuple[str, str]] | None:
    """Address and title of every place except drives; None if unreadable or something is hidden by hand."""
    import xml.etree.ElementTree as ET
    try:
        root = ET.fromstring(text)
    except (ET.ParseError, ValueError):
        return None
    places = []
    for mark in root.iter("bookmark"):
        if any(el.tag == "IsHidden" and el.text == "true" for el in mark.iter()):
            return None
        if any(el.tag.upper() == "UDI" for el in mark.iter()):
            continue
        places.append((mark.get("href", ""), mark.findtext("title") or ""))
    return places


def _pin_block(name: str) -> re.Pattern[str]:
    return re.compile(rf"[ \t]*<bookmark\b(?:(?!</bookmark>).)*<ID>muda-{name}</ID>(?:(?!</bookmark>).)*</bookmark>\n?", re.S)


def _device_block(uuid: str) -> re.Pattern[str]:
    return re.compile(rf"[ \t]*<separator\b(?:(?!</separator>).)*<uuid>{re.escape(uuid)}</uuid>(?:(?!</separator>).)*</separator>\n?", re.S)


def pin_places(data_dir: Path, state_dir: Path, base: str, home: Path, disk: tuple[dict[str, str], Path | None]) -> list[str]:
    """Projects, and one entry for the second disk in place of KDE's. Each is put there once and noted:
    what the user takes out, renames or shows again stays so. In every style."""
    warnings: list[str] = []
    note_path = state_dir / "muda" / USER_NOTE_FILENAME
    if note_path.exists() and hooks.read_json(note_path) is None:
        return []
    note = hooks.read_json(note_path) or {}
    done = set(note.get("pins", []))
    hide, enter = disk
    projects = home / "Projects"
    pins = [("projects", projects, "Projects", "folder")] if projects.is_symlink() or projects.is_dir() else []
    if hide and enter:
        pins.append(("data", enter, "Data", "drive-harddisk"))
    pins = [p for p in pins if p[0] not in done]
    hide = {uuid: device for uuid, device in hide.items() if uuid not in done}
    if not pins and not hide:
        return []
    try:
        now = _read_user_file(data_dir, PLACES_REL, warnings)
    except (OSError, ValueError):
        return warnings
    if now is None:
        now = base
        note[PLACES_REL] = {"created": base}
    if "</xbel>" not in now:
        return [*warnings, f"{PLACES_REL} is not readable; left as it is"]
    new = []
    for _, path, title, icon in pins:
        if f'href="{xml_escape(file_uri(path))}"' not in now:
            new.append(place_xml(path, title, icon, system=False))
    for uuid, device in hide.items():
        block = _device_block(uuid)
        found = block.search(now)
        if found:
            shown = re.sub(r"\s*<IsHidden>\w*</IsHidden>", "", found[0])
            now = now.replace(found[0], shown.replace("</uuid>", "</uuid>\n    <IsHidden>true</IsHidden>"))
        else:
            new.append(device_xml(uuid, device))
    head, _, tail = now.rpartition("</xbel>")
    note["pins"] = sorted(done | {p[0] for p in pins} | set(hide))
    hooks.write_json(note_path, note)
    hooks.write(data_dir / PLACES_REL, head + "".join(f"{x}\n" for x in new) + "</xbel>" + tail)
    return warnings


def drop_closed_link(home: Path, state_dir: Path) -> None:
    """The installer of 0.0.3 made ~/Backups, a link to a folder of root alone. Only that link goes, once."""
    link, target = home / "Backups", "/data/backups"
    note_path = state_dir / "muda" / USER_NOTE_FILENAME
    note = hooks.read_json(note_path)
    if note is None and note_path.exists() or (note or {}).get("backupsLink"):
        return
    with contextlib.suppress(OSError):
        if link.is_symlink() and os.readlink(link) == target and os.path.isdir(target) and not os.access(target, os.R_OK | os.X_OK):
            link.unlink()
            hooks.write_json(note_path, {**(note or {}), "backupsLink": "removed"})


def unpin_places(text: str, pins: list[str]) -> tuple[str, list[str]]:
    """The text without ours, and what the user has taken out or shown again, which stays noted"""
    kept = []
    for pin in pins:
        found = (_pin_block(pin) if pin in ("projects", "data") else _device_block(pin)).search(text)
        if not found or (pin not in ("projects", "data") and "<IsHidden>true" not in found[0]):
            kept.append(pin)
            continue
        text = text.replace(found[0], "")
    return text, kept


def _read_user_file(base: Path, rel: str, warnings: list[str]) -> str | None:
    """Text of the file, None if there is none; raises OSError or ValueError when it must be left alone."""
    link = find_symlink_in_relpath(base, rel)
    if link is not None:
        warnings.append(f"skipping {rel}: {link} is a symlink")
        raise ValueError(rel)
    path = base / rel
    return hooks.read(path) if path.exists() else None


def apply_user_data(data_dir: Path, state_dir: Path, wanted: dict[str, str], consented: set[str]) -> list[str]:
    """Places and first view of a user who has none yet; in existing places only the extra groups are hidden.

    Done once and noted. What the user changes afterwards is never touched again.
    """
    warnings: list[str] = []
    note_path = state_dir / "muda" / USER_NOTE_FILENAME
    revert_user_data(data_dir, state_dir, warnings, only=set(wanted) - consented)
    if note_path.exists() and hooks.read_json(note_path) is None:
        return [*warnings, f"corrupt note {note_path}; leaving the user's files untouched"]
    note = hooks.read_json(note_path) or {}
    for rel in sorted(consented & set(wanted)):
        text, rec = wanted[rel], note.get(rel)
        try:
            now = _read_user_file(data_dir, rel, warnings)
        except (OSError, ValueError):
            continue
        if rec is None and now is None:
            note[rel] = {"created": text}
        elif rec is None and rel == PLACES_REL:
            hide = [g for g in HIDDEN_PLACE_GROUPS if len(_place_group_re(g, "false").findall(now)) == 1]
            if not hide:
                continue
            text = now
            for group in hide:
                text = _place_group_re(group, "false").sub(r"\1true\2", text)
            note[rel] = {"hidden": hide}
        elif rec and rel == VIEW_REL and now == rec.get("created") and now != text:
            note[rel] = {"created": text}
        else:
            continue
        hooks.write_json(note_path, note)
        hooks.write(data_dir / rel, text)
    return warnings


def _without_first_text(rel: str, rec: dict[str, Any], text: str) -> str | None:
    if "created" not in rec:
        for group in rec.get("hidden", []):
            text = _place_group_re(group, "true").sub(r"\1false\2", text)
        return text
    if text == rec["created"]:
        return None
    places = _own_places(text) if rel == PLACES_REL else None
    return None if places is not None and places == _own_places(rec["created"]) else text


def revert_user_data(data_dir: Path, state_dir: Path, warnings: list[str], only: set[str] | None = None, keep_pins: bool = False) -> None:
    note_path = state_dir / "muda" / USER_NOTE_FILENAME
    note = hooks.read_json(note_path)
    if note is None:
        return
    if note.get("pins") and not keep_pins and (only is None or PLACES_REL in only):
        def without_pins(text: str) -> str:
            left, note["pins"] = unpin_places(text, note["pins"])
            return left

        _give_back(data_dir, PLACES_REL, warnings, without_pins)
        if not note["pins"]:
            del note["pins"]
    for rel in sorted(set(note) & {PLACES_REL, VIEW_REL}):
        rec = note[rel]
        if only is not None and rel not in only or keep_pins and rel == PLACES_REL and note.get("pins") and "created" in rec:
            continue
        if _give_back(data_dir, rel, warnings, partial(_without_first_text, rel, rec)) is not None:
            del note[rel]
    if note:
        hooks.write_json(note_path, note)
    else:
        note_path.unlink(missing_ok=True)


def apply_style(
    style: str,
    *,
    mode: str = "dark",
    fallback: str | None = None,
    config_dir: Path | None = None,
    data_dir: Path | None = None,
    state_dir: Path | None = None,
    settings: dict[str, Any] | None = None,
    consent_granted: bool = False,
    user_data_consent: set[str] | None = None,
    apps_styles_dir: Path = APPS_STYLES_DIR,
) -> dict[str, Any]:
    if not hooks.is_safe_name(style):
        raise ValueError(f"invalid style name: {style!r}")
    if fallback is not None and fallback != "" and not hooks.is_safe_name(fallback):
        raise ValueError(f"invalid fallback style name: {fallback!r}")
    if mode not in VALID_MODES:
        mode = "dark"

    cdir = config_dir or hooks.xdg("CONFIG")
    ddir = data_dir or hooks.xdg("DATA")
    sdir = state_dir or hooks.xdg("STATE")
    eff_settings = normalize_settings(settings)

    roots = cfg_root, data_root = hooks.owned(cdir, "muda", "files"), hooks.owned(ddir, "muda", "files")
    look = Style.of(hooks.styles_of({"profile": style, "fallback": fallback}), cdir)

    with hooks.locked(sdir / "muda" / LOCK_FILENAME):
        drop_closed_link(resolve_user_home(cdir), sdir)
        if look is None:
            warnings: list[str] = []
            revert_mime_default(cdir, sdir, warnings)
            pinned = PLACES_REL in (user_data_consent or set())
            revert_user_data(ddir, sdir, warnings, keep_pins=pinned)
            if pinned:
                home = resolve_user_home(cdir)
                warnings += pin_places(ddir, sdir, build_user_places_xbel(cdir, home), home, second_disk())
            take_ours_away(roots, sdir, Laid())
            (sdir / "muda" / STATE_FILENAME).unlink(missing_ok=True)
            return {
                "active": style,
                "applied": False,
                "untouched": True,
                "warnings": warnings,
            }

        home = resolve_user_home(cdir)
        laid = Laid()
        eff_style, says = look.name, look.says("dolphin")

        cfg_profile = cfg_root / "profiles" / eff_style
        data_profile = data_root / "profiles" / eff_style
        cfg_out = cfg_profile / "config"
        data_out = cfg_profile / "data"

        # Markers
        for marker in (cfg_root / MARKER_FILENAME, data_root / MARKER_FILENAME):
            laid.write(marker, "muda-files\n")

        icon_theme = choose_icon_theme(look, mode, ddir, data_out, laid)
        # 1. Overlay dolphinrc (XDG_CONFIG_DIRS)
        drc_path = cfg_out / "dolphinrc"
        # [$i]: Dolphin of this style neither reads nor writes the dolphinrc of the user's own Dolphin
        laid.write(drc_path, "[$i]\n" + build_dolphinrc(says, eff_settings, icon_theme))

        # 2. Toolbars. Apart from data/, because `launch` offers them only to users without their own
        for name, dst in (
            ("dolphinui.rc", cfg_profile / "ui" / "kxmlgui5" / "dolphin" / "dolphinui.rc"),
            ("dolphin.qss", cfg_profile / "dolphin.qss"),
        ):
            if src := look.file(name):
                laid.write(dst, src.read_text(encoding="utf-8"))
        explorer = json.dumps(look.says("explorer") | {"style": eff_style}, indent=2, ensure_ascii=False)
        laid.write(cfg_profile / "explorer.json", explorer + "\n")
        if says["likeExplorer"]:
            laid.write(cfg_profile / "like-explorer", "")
        for src in look.pictures("icons"):
            dst = data_out / "icons" / "hicolor" / "scalable" / "actions" / src.name
            laid.write(dst, src.read_text(encoding="utf-8"))
        for src in look.pictures("places"):
            for theme in ("Win11", "Win11-dark"):
                for size in (f"{at}/{px}" for at in ("places", "places@2x") for px in SMALL_SIZES):
                    for name in (src.stem, *SMALL_PLACES.get(src.stem, ())):
                        dst = data_out / "icons" / theme / size / f"{name}.svg"
                        laid.write(dst, src.read_text(encoding="utf-8"))
        # First view of folders; `launch` puts it where Dolphin of this style keeps its views
        dst = cfg_profile / "view.directory"
        laid.write(dst, build_view_properties(says, eff_settings))
        # The Explorer look, when it is built (plugins/explorer); without it Breeze and the qss stay
        if EXPLORER_PLUGIN.is_file():
            dst = cfg_profile / "qt" / "styles" / "muda-explorer.so"
            dst.parent.mkdir(parents=True, exist_ok=True)
            tmp = dst.with_name(f".{dst.name}.{os.getpid()}")
            shutil.copyfile(EXPLORER_PLUGIN, tmp)
            os.replace(tmp, dst)  # an open Dolphin keeps the file it has
            laid.files.add(dst)
        shim = cfg_profile / "bin" / "dolphin"
        laid.write(shim, NEW_WINDOW_SCRIPT, executable=True)
        # Properties of modules/twins; plugins/explorer looks for this command
        if says["properties"] and TWIN.is_file():
            shim = cfg_profile / "bin" / "muda-properties"
            laid.write(shim, f'#!/usr/bin/env bash\nexec {shlex.quote(str(TWIN))} properties "$@"\n', executable=True)
        if PREVIEW.is_file():
            shim = cfg_profile / "bin" / "muda-preview"
            laid.write(shim, f'#!/usr/bin/env bash\nexec {shlex.quote(str(PREVIEW))}\n', executable=True)

        qt_style = choose_qt_style()
        write_overlay_kdeglobals_and_qtengine(style=look, mode=mode, icon_theme=icon_theme, qt_style=qt_style, cfg_out=cfg_out, laid=laid)

        # 6. Launcher wrapper at fixed user path ($XDG_CONFIG_HOME/muda/files/launch)
        launch_path = cfg_root / "launch"
        laid.write(launch_path, (MODULE_ROOT / "launch").read_bytes(), executable=True)

        # 7. Desktop entry using name & icon from @apps-
        app_name, app_icon = resolve_apps_identity(look, cdir, apps_styles_dir=apps_styles_dir)
        de_path = data_profile / "applications" / DESKTOP_ID
        laid.write(de_path, build_desktop_entry(eff_style, app_name, app_icon, launch_path))

        # 8. Update atomic current symlinks
        cfg_cur = cfg_root / "current"
        data_cur = data_root / "current"
        laid.link(f"profiles/{eff_style}", cfg_cur)
        laid.link(f"profiles/{eff_style}", data_cur)
        take_ours_away(roots, sdir, laid)

        # 10. Optional default folder handler (inode/directory) ONLY with explicit consent
        mime_applied, warnings = apply_mime_default(
            cdir,
            sdir,
            wanted=consent_granted and bool(eff_settings["set_default_for_folders"]),
        )

        # 11. The two files Dolphin reads only from the user's data folder, with consent
        warnings += apply_user_data(
            ddir,
            sdir,
            {
                PLACES_REL: build_user_places_xbel(cdir, home),
                VIEW_REL: build_view_properties(says, eff_settings),
            },
            user_data_consent or set(),
        )
        if PLACES_REL in (user_data_consent or set()):
            warnings += pin_places(ddir, sdir, build_user_places_xbel(cdir, home), home, second_disk())

        state_payload = {
            "format": 1,
            "active": style,
            "effectiveStyle": eff_style,
            "mode": mode,
            "iconTheme": icon_theme,
            "qtStyle": qt_style,
            "appName": app_name,
            "appIcon": app_icon,
            "launch": str(launch_path),
            "currentConfig": str(cfg_cur),
            "currentData": str(data_cur),
            "mimeDefaultApplied": mime_applied,
            "settings": eff_settings,
            "warnings": warnings,
        }
        hooks.write_json(sdir / "muda" / STATE_FILENAME, state_payload)
        return state_payload


def undo_style(
    *,
    config_dir: Path | None = None,
    data_dir: Path | None = None,
    state_dir: Path | None = None,
) -> dict[str, Any]:
    cdir = config_dir or hooks.xdg("CONFIG")
    ddir = data_dir or hooks.xdg("DATA")
    sdir = state_dir or hooks.xdg("STATE")
    warnings: list[str] = []

    with hooks.locked(sdir / "muda" / LOCK_FILENAME):
        mime_restored = revert_mime_default(cdir, sdir, warnings)
        revert_user_data(ddir, sdir, warnings)
        removed = take_ours_away((hooks.owned(cdir, "muda", "files"), hooks.owned(ddir, "muda", "files")), sdir, Laid())
        state_file = sdir / "muda" / STATE_FILENAME
        if state_file.is_file():
            state_file.unlink()
            removed = True

    return {
        "ok": True,
        "active": "",
        "removed": removed,
        "mimeRestored": mime_restored,
        "warnings": warnings,
    }


def show_in_folder_with(launch: Path | None) -> None:
    """Who answers "Show in folder" of other programs, for this session: the window of the style, or without `launch` plain Dolphin.

    https://dbus.freedesktop.org/doc/dbus-daemon.1.html, standard_session_servicedirs: the runtime folder comes before /usr/share
    """
    runtime = os.environ.get("XDG_RUNTIME_DIR", "")
    if not runtime.startswith("/"):
        return
    service = Path(runtime) / "dbus-1/services" / f"{FILE_MANAGER_BUS}.service"
    wanted = f"[D-BUS Service]\nName={FILE_MANAGER_BUS}\nExec={shlex.quote(str(launch))} --daemon\n" if launch else ""
    if (service.read_text() if service.is_file() else "") == wanted:
        return
    if wanted:
        hooks.write(service, wanted)
    else:
        service.unlink()
    with contextlib.suppress(OSError, subprocess.SubprocessError):
        subprocess.run(["busctl", "--user", "call", "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "ReloadConfig"],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=5)


def hook_check(_asked: dict[str, Any]) -> None:
    missing = [cmd for cmd in ("dolphin", "python3") if shutil.which(cmd) is None]
    if missing:
        raise ValueError(f"missing required commands: {', '.join(missing)}")
    if not hooks.read_json(STYLES / "usual.json"):
        raise ValueError("missing style resource: usual.json")


def expand_consent_path(raw: str, config_dir: Path, data_dir: Path) -> Path:
    s = raw.strip()
    for prefix, base in (
        ("${XDG_CONFIG_HOME:-~/.config}/", config_dir),
        ("$XDG_CONFIG_HOME/", config_dir),
        ("${XDG_DATA_HOME:-~/.local/share}/", data_dir),
        ("$XDG_DATA_HOME/", data_dir),
    ):
        if s.startswith(prefix):
            return (base / s[len(prefix) :]).resolve()
    return Path(os.path.expanduser(os.path.expandvars(s))).resolve()


def has_consent(payload: dict[str, Any], target: Path, config_dir: Path, data_dir: Path) -> bool:
    paths = payload.get("consentedPaths")
    if isinstance(paths, list):
        return any(
            isinstance(p, str) and p.strip() and expand_consent_path(p, config_dir, data_dir) == target.resolve()
            for p in paths
        )
    return bool(payload.get("consentGranted", False))


def folders_of(asked: dict[str, Any]) -> dict[str, Path]:
    def around(given: str | None, kind: str) -> Path:
        folder = Path(given) if given else hooks.xdg(kind) / "muda"
        return folder.parent if folder.name == "muda" else folder

    return {"config_dir": around(asked.get("configDir"), "CONFIG"), "data_dir": hooks.xdg("DATA"), "state_dir": around(asked.get("stateDir"), "STATE")}


def hook_undo(asked: dict[str, Any]) -> None:
    said = undo_style(**folders_of(asked))
    show_in_folder_with(None)
    print(json.dumps(said))


def hook_apply(asked: dict[str, Any]) -> None:
    where = folders_of(asked)
    cdir, ddir = where["config_dir"], where["data_dir"]
    said = apply_style(
        str(asked.get("profile") or "default").strip() or "default",
        mode=str(asked.get("mode") or "dark").strip().lower(),
        fallback=str(asked.get("fallback") or "").strip() or None,
        settings=hooks.settings_of(asked),
        consent_granted=has_consent(asked, cdir / MIME_REL, cdir, ddir),
        user_data_consent={rel for rel in (PLACES_REL, VIEW_REL) if has_consent(asked, ddir / rel, cdir, ddir)},
        **where,
    )
    show_in_folder_with(Path(said["launch"]) if said.get("launch") else None)
    print(json.dumps(said))


def by_hand(words: list[str]) -> None:
    """`apply STYLE` and `undo` for modules/files/open and the tests; no file of the user is touched"""
    parser = argparse.ArgumentParser(description="The look of Dolphin for a style")
    commands = parser.add_subparsers(dest="command", required=True)
    apply, undo = commands.add_parser("apply"), commands.add_parser("undo")
    apply.add_argument("style")
    apply.add_argument("--mode", choices=VALID_MODES, default="dark")
    apply.add_argument("--fallback", help="The style it extends")
    for each in (apply, undo):
        for folder in ("config", "data", "state"):
            each.add_argument(f"--{folder}-dir", type=Path)
    asked = vars(parser.parse_args(words))
    try:
        {"apply": apply_style, "undo": undo_style}[asked.pop("command")](**asked)
    except (OSError, ValueError) as error:
        raise SystemExit(f"files: {error}") from None


if __name__ == "__main__":
    if sys.argv[1:2] and sys.argv[1].startswith("hook-"):
        hooks.run("files", **{"hook-apply": hook_apply, "hook-undo": hook_undo, "hook-check": hook_check})
    else:
        by_hand(sys.argv[1:])
