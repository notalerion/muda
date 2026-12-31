#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Reversible per-style Dolphin file manager configuration module (role: files).

Implements docs/MODULES.md and docs/tasks/43-files.md / 50-dolphin.md:
- `windows`: Windows 11 File Explorer layout (tabs on top, back/forward/up/refresh,
  breadcrumb bar, search on right, command bar New/Cut/Copy/Paste/Rename/Delete/Sort/View,
  Details view by default, 16 px icons, Windows 11 dark/light palette, double-click open).
- `nothing`: clean minimal monochrome layout (7 icon-only toolbar actions, compact chrome,
  strictly monochrome dark/light palette, Muda-Nothing / Muda-Nothing-Light icons with a
  built-in monochrome folder fallback via XDG_DATA_DIRS so Dolphin never shows blue folders
  even if modules/icons is absent).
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
import fcntl
import json
import os
import re
import shlex
import shutil
import stat
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any, Iterator
from urllib.parse import quote

SAFE_NAME_RE = re.compile(r"^[a-zA-Z0-9_-]+$")
CTRL_CHARS_RE = re.compile(r"[\x00-\x1f\x7f]")
SECTION_RE = re.compile(r"^\s*\[(.+)\]\s*$")
KV_RE = re.compile(r"^(\s*)([^#;=\s][^=]*?)(\s*=\s*)(.*)$")

MODULE_ROOT = Path(__file__).resolve().parent
# Beside this file in a copy of the modules alone, else where plugins/explorer/build.sh puts it
EXPLORER_PLUGIN = next((p for p in (MODULE_ROOT / "muda-explorer.so",) if p.is_file()), MODULE_ROOT.parents[1] / "build" / "plugins" / "muda-explorer.so")
REPO_ROOT = MODULE_ROOT.parent.parent
TWIN = MODULE_ROOT.parent / "twins" / "open"
PREVIEW = MODULE_ROOT / "preview"
THEMES_PROFILES_DIR = REPO_ROOT / "themes" / "profiles"
APPS_STYLES_DIR = REPO_ROOT / "modules" / "apps" / "styles"

SUPPORTED_STYLES = ("windows", "nothing")
VALID_MODES = ("dark", "light")

LOCK_FILENAME = "files.lock"
STATE_FILENAME = "files-state.json"
MANIFEST_FILENAME = "files-manifest.json"
MIME_BACKUP_FILENAME = "files-mime-backup.json"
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

# Default fallback names/icons if modules/apps is absent (docs/FOCUS.md stub rule)
FALLBACK_IDENTITY = {
    "windows": {"name": "File Explorer", "icon": "system-file-manager"},
    "nothing": {"name": "Files", "icon": "system-file-manager"},
}

DEFAULT_SETTINGS: dict[str, Any] = {
    "set_default_for_folders": True,
    "details_view_default": True,
    "show_hidden_files": False,
    "local_previews": True,
    "max_preview_mb": 10,
    "single_click_open": False,
}

# Breeze icon sizes to shadow for monochrome folders when Muda-Nothing is not built yet
BREEZE_PLACE_SIZES = ("16", "22", "32", "48", "64")


def is_safe_name(name: Any) -> bool:
    return isinstance(name, str) and bool(SAFE_NAME_RE.match(name))


def sanitize_desktop_value(val: str) -> str:
    return CTRL_CHARS_RE.sub("", str(val or "")).strip()


def quote_desktop_exec_arg(arg: str) -> str:
    """Quote an Exec= argument per the Freedesktop Desktop Entry Specification."""
    specials = set(' \t\n"\'\\><~|&;$*?#()`')
    if not any(ch in specials for ch in arg):
        return arg
    escaped = arg.replace("\\", "\\\\").replace('"', '\\"').replace("$", "\\$").replace("`", "\\`")
    return f'"{escaped}"'


def default_config_dir() -> Path:
    xdg = os.environ.get("XDG_CONFIG_HOME", "").strip()
    return Path(xdg) if xdg else (Path.home() / ".config")


def default_data_dir() -> Path:
    xdg = os.environ.get("XDG_DATA_HOME", "").strip()
    return Path(xdg) if xdg else (Path.home() / ".local" / "share")


def default_state_dir() -> Path:
    xdg = os.environ.get("XDG_STATE_HOME", "").strip()
    return Path(xdg) if xdg else (Path.home() / ".local" / "state")


def resolve_user_home(config_dir: Path) -> Path:
    env_home = os.environ.get("HOME", "").strip()
    if env_home:
        return Path(env_home)
    return config_dir.parent


def ensure_safe_owned_root(base: Path, *parts: str) -> Path:
    resolved_base = base.resolve()
    if resolved_base in (Path("/"), Path("/usr"), Path("/etc")):
        raise ValueError(f"refusing unsafe base directory: {base}")
    cur = base
    for part in parts:
        cur = cur / part
        if cur.is_symlink():
            raise ValueError(f"refusing to write through symlink: {cur}")
    return cur


def find_symlink_in_relpath(base: Path, rel: str) -> Path | None:
    cur = base
    for part in Path(rel).parts:
        cur = cur / part
        if cur.is_symlink():
            return cur
    return None


@contextlib.contextmanager
def state_lock(state_dir: Path) -> Iterator[None]:
    muda_state = state_dir / "muda"
    muda_state.mkdir(parents=True, exist_ok=True)
    lock_path = muda_state / LOCK_FILENAME
    with open(lock_path, "a+", encoding="utf-8") as fh:
        fcntl.flock(fh.fileno(), fcntl.LOCK_EX)
        try:
            yield
        finally:
            fcntl.flock(fh.fileno(), fcntl.LOCK_UN)


def atomic_write_text(
    path: Path,
    text: str,
    *,
    executable: bool = False,
    errors: str = "strict",
) -> None:
    """Atomically write text while preserving existing file mode (never leaving 0600)."""
    path.parent.mkdir(parents=True, exist_ok=True)
    target_mode: int | None = None
    if path.exists() and not path.is_symlink():
        with contextlib.suppress(OSError):
            target_mode = stat.S_IMODE(path.stat().st_mode)
    if target_mode is None:
        target_mode = 0o755 if executable else 0o644
    elif executable:
        target_mode |= 0o111

    fd, tmp = tempfile.mkstemp(prefix=f".{path.name}.", suffix=".tmp", dir=str(path.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8", errors=errors) as fh:
            fh.write(text)
            fh.flush()
            os.fsync(fh.fileno())
        os.chmod(tmp, target_mode)
        os.replace(tmp, path)
    except BaseException:
        with contextlib.suppress(OSError):
            os.unlink(tmp)
        raise


def atomic_write_json(path: Path, payload: dict[str, Any]) -> None:
    atomic_write_text(path, json.dumps(payload, indent=2, sort_keys=True, ensure_ascii=False) + "\n")


def atomic_symlink(target: str, link_path: Path) -> None:
    link_path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix=".muda-ln-", dir=str(link_path.parent))
    os.close(fd)
    os.unlink(tmp)
    try:
        os.symlink(target, tmp)
        os.replace(tmp, link_path)
    except BaseException:
        with contextlib.suppress(OSError):
            os.unlink(tmp)
        raise


def read_json(path: Path) -> dict[str, Any] | None:
    if not path.is_file():
        return None
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        return data if isinstance(data, dict) else None
    except (OSError, json.JSONDecodeError):
        return None


def count_ini_section(text: str, section_name: str) -> int:
    count = 0
    for line in text.splitlines():
        m = SECTION_RE.match(line)
        if m and m.group(1) == section_name:
            count += 1
    return count


def read_ini_keys(text: str) -> dict[str, dict[str, str]]:
    result: dict[str, dict[str, str]] = {}
    cur_sec: str | None = None
    for line in text.splitlines():
        m = SECTION_RE.match(line)
        if m:
            cur_sec = m.group(1)
            result.setdefault(cur_sec, {})
            continue
        if cur_sec is not None:
            kv = KV_RE.match(line)
            if kv:
                _, raw_k, _, val = kv.groups()
                result[cur_sec][raw_k.strip()] = val
    return result


def patch_ini_text(text: str, changes: dict[str, dict[str, str | None]]) -> str:
    """Line-preserving INI patcher supporting set (str) and delete (None)."""
    lines = text.splitlines()
    to_set: dict[str, dict[str, str]] = {}
    to_del: dict[str, set[str]] = {}
    for sec, kvs in changes.items():
        for k, v in kvs.items():
            if v is None:
                to_del.setdefault(sec, set()).add(k)
            else:
                to_set.setdefault(sec, {})[k] = v

    out: list[str] = []
    cur_sec: str | None = None

    def flush(sec: str | None) -> None:
        if sec and sec in to_set and to_set[sec]:
            blanks: list[str] = []
            while out and out[-1].strip() == "":
                blanks.append(out.pop())
            for k, v in to_set[sec].items():
                out.append(f"{k}={v}")
            to_set[sec].clear()
            out.extend(reversed(blanks))

    for line in lines:
        m = SECTION_RE.match(line)
        if m:
            flush(cur_sec)
            cur_sec = m.group(1)
            out.append(line)
            continue
        if cur_sec is not None:
            kv = KV_RE.match(line)
            if kv:
                indent, raw_k, sep, _ = kv.groups()
                sk = raw_k.strip()
                if cur_sec in to_del and sk in to_del[cur_sec]:
                    continue
                if cur_sec in to_set and sk in to_set[cur_sec]:
                    val = to_set[cur_sec].pop(sk)
                    out.append(f"{indent}{sk}{sep}{val}")
                    continue
        out.append(line)

    flush(cur_sec)

    for sec, kvs in to_set.items():
        if not kvs:
            continue
        if out and out[-1].strip() != "":
            out.append("")
        out.append(f"[{sec}]")
        for k, v in kvs.items():
            out.append(f"{k}={v}")

    # Prune sections left empty after key deletion
    pruned: list[str] = []
    i = 0
    while i < len(out):
        m = SECTION_RE.match(out[i])
        if m and m.group(1) in to_del:
            j = i + 1
            has_body = False
            while j < len(out) and not SECTION_RE.match(out[j]):
                if out[j].strip() != "":
                    has_body = True
                j += 1
            if not has_body:
                i = j
                continue
        pruned.append(out[i])
        i += 1

    while pruned and pruned[-1].strip() == "":
        pruned.pop()

    return "\n".join(pruned) + ("\n" if pruned else "")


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


def resolve_effective_style(style: str, fallback: str | None = None) -> str | None:
    if style == "default":
        return None
    if style in SUPPORTED_STYLES:
        return style
    if fallback in SUPPORTED_STYLES:
        return fallback
    return None


def resolve_apps_identity(
    style: str,
    config_dir: Path,
    apps_styles_dir: Path = APPS_STYLES_DIR,
) -> tuple[str, str]:
    """Read file-manager name and icon from @apps- style map; degrade cleanly if absent."""
    fallback = FALLBACK_IDENTITY.get(style, {"name": "Files", "icon": "system-file-manager"})
    name = fallback["name"]
    icon = fallback["icon"]

    candidates = [
        apps_styles_dir / f"{style}.json",
        config_dir / "muda" / "modules" / "apps" / "styles" / f"{style}.json",
    ]
    for path in candidates:
        data = read_json(path)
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

    return sanitize_desktop_value(name) or fallback["name"], sanitize_desktop_value(icon) or fallback["icon"]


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


def build_dolphinrc(style: str, settings: dict[str, Any], icon_theme: str = "") -> str:
    """Build Dolphin's XDG_CONFIG_DIRS cascade dolphinrc for windows or nothing."""
    max_bytes = int(settings["max_preview_mb"]) * 1024 * 1024
    single_click = "true" if settings["single_click_open"] else "false"
    # Rows are the icon + 4 px, Explorer has 28. The free Win11 set has coloured small folders only at 16 px
    row_icon = 20 if icon_theme.startswith("Muda-Windows-Private") else 16
    plugins = FAST_LOCAL_PREVIEW_PLUGINS if settings["local_previews"] else ""

    if style == "windows":
        return (
            "# SPDX-License-Identifier: GPL-3.0-or-later\n"
            "# Managed by muda modules/files (windows: File Explorer layout).\n"
            "[General]\n"
            "AlwaysShowTabBar=false\n"
            "ShowCloseButtonOnTabs=true\n"
            "OpenNewTabAfterLastTab=true\n"
            "EditableUrl=false\n"
            "ShowFullPath=false\n"
            "ShowFullPathInTitlebar=false\n"
            "GlobalViewProps=true\n"
            "RememberOpenedTabs=false\n"
            "SplitView=false\n"
            "FilterBar=false\n"
            "BrowseThroughArchives=false\n"
            "DynamicView=false\n"
            "LockPanels=true\n"
            "RenameInline=true\n"
            "ShowSelectionToggle=false\n"
            "ShowToolTips=false\n"
            "ShowStatusBar=1\n"
            "ShowZoomSlider=false\n"
            "ShowPasteBarAfterCopying=false\n"
            "EnlargeSmallPreviews=false\n"
            "\n"
            "[ContentDisplay]\n"
            "DirectorySizeMode=None\n"
            "UseShortRelativeDates=false\n"
            "\n"
            "[DetailsMode]\n"
            "UseSystemFont=true\n"
            f"IconSize={row_icon}\n"
            f"PreviewSize={row_icon}\n"
            "HighlightEntireRow=true\n"
            "ExpandableFolders=false\n"
            "LeftPadding=8\n"
            "RightPadding=12\n"
            "\n"
            "[IconsMode]\n"
            "UseSystemFont=true\n"
            "IconSize=48\n"
            "PreviewSize=64\n"
            "MaximumTextLines=2\n"
            "\n"
            "[CompactMode]\n"
            "UseSystemFont=true\n"
            "IconSize=16\n"
            "PreviewSize=16\n"
            "\n"
            "[PlacesPanel]\n"
            "IconSize=16\n"
            "\n"
            "[InformationPanel]\n"
            "previewsShown=false\n"
            "\n"
            "[KDE]\n"
            f"SingleClick={single_click}\n"
            "\n"
            "[MainWindow]\n"
            "MenuBar=Disabled\n"
            "ToolBarsMovable=Disabled\n"
            "\n"
            "[MainWindow][Toolbar mainToolBar]\n"
            "IconSize=16\n"
            "ToolButtonStyle=IconOnly\n"
            "\n"
            "[MainWindow][Toolbar commandBar]\n"
            "IconSize=16\n"
            "ToolButtonStyle=TextBesideIcon\n"
            "\n"
            "[PreviewSettings]\n"
            f"Plugins={plugins}\n"
            "MaximumRemoteSize=0\n"
            f"MaximumSize={max_bytes}\n"
            "\n"
            "[VersionControl]\n"
            "enabledPlugins=\n"
        )

    return (
        "# SPDX-License-Identifier: GPL-3.0-or-later\n"
        "# Managed by muda modules/files (nothing: minimal monochrome layout).\n"
        "[General]\n"
        "AlwaysShowTabBar=false\n"
        "ShowCloseButtonOnTabs=true\n"
        "OpenNewTabAfterLastTab=true\n"
        "EditableUrl=false\n"
        "ShowFullPath=false\n"
        "ShowFullPathInTitlebar=false\n"
        "GlobalViewProps=true\n"
        "RememberOpenedTabs=false\n"
        "SplitView=false\n"
        "FilterBar=false\n"
        "BrowseThroughArchives=false\n"
        "DynamicView=false\n"
        "LockPanels=true\n"
        "RenameInline=true\n"
        "ShowSelectionToggle=false\n"
        "ShowToolTips=false\n"
        "ShowStatusBar=1\n"
        "ShowZoomSlider=false\n"
        "ShowPasteBarAfterCopying=false\n"
        "EnlargeSmallPreviews=false\n"
        "\n"
        "[DetailsMode]\n"
        "UseSystemFont=true\n"
        "IconSize=16\n"
        "PreviewSize=16\n"
        "HighlightEntireRow=true\n"
        "ExpandableFolders=false\n"
        "LeftPadding=10\n"
        "RightPadding=12\n"
        "\n"
        "[IconsMode]\n"
        "UseSystemFont=true\n"
        "IconSize=48\n"
        "PreviewSize=64\n"
        "MaximumTextLines=2\n"
        "\n"
        "[CompactMode]\n"
        "UseSystemFont=true\n"
        "IconSize=16\n"
        "PreviewSize=16\n"
        "\n"
        "[PlacesPanel]\n"
        "IconSize=16\n"
        "\n"
        "[InformationPanel]\n"
        "previewsShown=false\n"
        "\n"
        "[KDE]\n"
        f"SingleClick={single_click}\n"
        "\n"
        "[MainWindow]\n"
        "MenuBar=Disabled\n"
        "ToolBarsMovable=Disabled\n"
        "\n"
        "[MainWindow][Toolbar mainToolBar]\n"
        "IconSize=16\n"
        "ToolButtonStyle=IconOnly\n"
        "\n"
        "[PreviewSettings]\n"
        f"Plugins={plugins}\n"
        "MaximumRemoteSize=0\n"
        f"MaximumSize={max_bytes}\n"
        "\n"
        "[VersionControl]\n"
        "enabledPlugins=\n"
    )


def build_view_properties(style: str, settings: dict[str, Any]) -> str:
    """Build Dolphin's global view properties (.directory)."""
    view_mode = 1 if settings["details_view_default"] else 0  # 1=DetailsView, 0=IconsView
    previews = "true" if settings["local_previews"] else "false"
    hidden = "true" if settings["show_hidden_files"] else "false"
    roles = "text,modificationtime,type,size" if style == "windows" else "text,size,modificationtime"
    roles = ",".join(f"Details_{role}" for role in roles.split(","))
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
        + ("HeaderColumnWidths=300,150,170,100\n" if style == "windows" else "") + "\n"
        "[Settings]\n"
        f"HiddenFilesShown={hidden}\n"
    )


def _mono_folder_svg(fill: str, stroke: str, badge_path: str = "") -> str:
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" width="48" height="48">\n'
        f'  <path d="M5 12c0-1.66 1.34-3 3-3h10.5l3.5 4H40c1.66 0 3 1.34 3 3v21c0 1.66-1.34 3-3 3H8c-1.66 0-3-1.34-3-3V12z"'
        f' fill="{fill}" stroke="{stroke}" stroke-width="2" stroke-linejoin="round"/>\n'
        f'  <path d="M5 17h38" stroke="{stroke}" stroke-width="1.5" opacity="0.45"/>\n'
        + (f"  {badge_path}\n" if badge_path else "")
        + "</svg>\n"
    )


def _mono_glyph_svg(stroke: str, body: str) -> str:
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24"'
        f' fill="none" stroke="{stroke}" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">\n'
        f"  {body}\n"
        "</svg>\n"
    )


def write_nothing_monochrome_fallback_icons(
    data_out: Path,
    mode: str,
    written_files: set[Path],
) -> str:
    """Emit strictly-monochrome (R==G==B) fallback folder icons for Dolphin in nothing.

    Writes both:
    1. Standalone theme `Muda-Files-Nothing-{Dark,Light}` (for XDG_CONFIG_DIRS fallback).
    2. Matching `places/{16,22,32,48,64}` folder SVGs under `icons/breeze-dark/` (dark)
       or `icons/breeze/` (light) WITHOUT shadowing `index.theme`, so even if user/theme
       kdeglobals falls back to `breeze-dark`/`breeze` when `Muda-Nothing` is not built,
       Dolphin's XDG_DATA_DIRS lookup renders strictly monochrome folders instead of blue ones.
    """
    is_light = mode == "light"
    theme_name = "Muda-Files-Nothing-Light" if is_light else "Muda-Files-Nothing-Dark"
    breeze_name = "breeze" if is_light else "breeze-dark"
    inherits = "breeze,Adwaita,hicolor" if is_light else "breeze-dark,Adwaita,hicolor"
    fill = "#E0E0E0" if is_light else "#262626"
    stroke = "#141414" if is_light else "#F2F2F2"

    theme_dir = data_out / "icons" / theme_name
    places_dir = theme_dir / "scalable" / "places"

    index_path = theme_dir / "index.theme"
    index_text = (
        "[Icon Theme]\n"
        f"Name={theme_name}\n"
        "Comment=Built-in monochrome folder fallback for muda nothing file manager\n"
        f"Inherits={inherits}\n"
        "Directories=scalable/places\n"
        "\n"
        "[scalable/places]\n"
        "Context=Places\n"
        "Size=48\n"
        "MinSize=16\n"
        "MaxSize=256\n"
        "Type=Scalable\n"
    )
    atomic_write_text(index_path, index_text)
    written_files.add(index_path)

    folder_base = _mono_folder_svg(fill, stroke)
    folder_open = (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" width="48" height="48">\n'
        f'  <path d="M5 12c0-1.66 1.34-3 3-3h10.5l3.5 4H39c1.66 0 3 1.34 3 3v3H9l-4 17V12z"'
        f' fill="{fill}" stroke="{stroke}" stroke-width="2" stroke-linejoin="round"/>\n'
        f'  <path d="M9 20h34l-4 17c-.3 1.2-1.4 2-2.7 2H7.5c-1.5 0-2.6-1.4-2.2-2.9L9 20z"'
        f' fill="{fill}" stroke="{stroke}" stroke-width="2" stroke-linejoin="round"/>\n'
        "</svg>\n"
    )

    badges = {
        "folder-downloads": f'<path d="M24 22v10m-4-4 4 4 4-4" fill="none" stroke="{stroke}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>',
        "folder-download": f'<path d="M24 22v10m-4-4 4 4 4-4" fill="none" stroke="{stroke}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>',
        "folder-documents": f'<path d="M20 22h8m-8 4h8m-8 4h5" fill="none" stroke="{stroke}" stroke-width="2" stroke-linecap="round"/>',
        "folder-pictures": f'<rect x="18" y="22" width="12" height="9" rx="1" fill="none" stroke="{stroke}" stroke-width="1.8"/><circle cx="21.5" cy="25" r="1" fill="{stroke}"/>',
        "folder-music": f'<path d="M22 31v-7l6-1.5V29" fill="none" stroke="{stroke}" stroke-width="2" stroke-linecap="round"/><circle cx="20.5" cy="31" r="1.6" fill="{stroke}"/><circle cx="26.5" cy="29.5" r="1.6" fill="{stroke}"/>',
        "folder-videos": f'<polygon points="21,22 29,26.5 21,31" fill="none" stroke="{stroke}" stroke-width="2" stroke-linejoin="round"/>',
        "folder-desktop": f'<rect x="18" y="22" width="12" height="8" rx="1" fill="none" stroke="{stroke}" stroke-width="1.8"/><path d="M21 33h6" stroke="{stroke}" stroke-width="2" stroke-linecap="round"/>',
    }

    svgs: dict[str, str] = {
        "folder": folder_base,
        "folder-open": folder_open,
        "folder-visiting": folder_open,
        "inode-directory": folder_base,
        "folder-blue": folder_base,
        "folder-root": folder_base,
        "folder-home": folder_base,
        "folder-publicshare": folder_base,
        "folder-templates": folder_base,
        "folder-tar": folder_base,
        "folder-text": folder_base,
        "folder-image": folder_base,
        "folder-sound": folder_base,
        "folder-video": folder_base,
        "folder-saved-search": folder_base,
        "folder-recent": folder_base,
        "folder-remote": folder_base,
        "folder-network": folder_base,
        "folder-favorites": folder_base,
        "folder-bookmark": folder_base,
        "folder-locked": folder_base,
        "folder-new": folder_base,
        "system-file-manager": folder_base,
        "user-home": _mono_glyph_svg(stroke, '<path d="M3 11.5 12 4l9 7.5"/><path d="M6 10v9h12v-9"/>'),
        "user-desktop": _mono_glyph_svg(stroke, '<rect x="3" y="4" width="18" height="12" rx="1.5"/><path d="M8 20h8M12 16v4"/>'),
        "user-trash": _mono_glyph_svg(stroke, '<path d="M4 7h16M9 7V4h6v3M7 7l1 13h8l1-13"/>'),
        "user-trash-full": _mono_glyph_svg(stroke, '<path d="M4 7h16M9 7V4h6v3M7 7l1 13h8l1-13M10 11v6M14 11v6"/>'),
        "computer": _mono_glyph_svg(stroke, '<rect x="3" y="4" width="18" height="12" rx="1.5"/><path d="M8 20h8M12 16v4"/>'),
        "drive-harddisk": _mono_glyph_svg(stroke, f'<rect x="4" y="6" width="16" height="12" rx="2"/><circle cx="16" cy="14" r="1" fill="{stroke}"/>'),
        "network-workgroup": _mono_glyph_svg(stroke, '<circle cx="12" cy="12" r="8"/><path d="M4 12h16M12 4a12 12 0 0 1 0 16M12 4a12 12 0 0 0 0 16"/>'),
    }
    for name, badge in badges.items():
        svgs[name] = _mono_folder_svg(fill, stroke, badge)

    for icon_name, content in svgs.items():
        p = places_dir / f"{icon_name}.svg"
        atomic_write_text(p, content)
        written_files.add(p)

    # Also shadow blue Breeze folder icons at standard Breeze place sizes in XDG_DATA_DIRS
    breeze_folder_names = (
        "folder",
        "folder-open",
        "folder-visiting",
        "inode-directory",
        "folder-blue",
        "folder-documents",
        "folder-downloads",
        "folder-download",
        "folder-pictures",
        "folder-music",
        "folder-videos",
        "folder-desktop",
    )
    for sz in BREEZE_PLACE_SIZES:
        bdir = data_out / "icons" / breeze_name / "places" / sz
        for icon_name in breeze_folder_names:
            bp = bdir / f"{icon_name}.svg"
            atomic_write_text(bp, svgs[icon_name])
            written_files.add(bp)

    return theme_name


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


def choose_icon_theme(
    style: str,
    mode: str,
    data_dir: Path,
    data_out: Path,
    written_files: set[Path],
    written_links: set[Path],
) -> str:
    if style == "windows":
        candidates = (
            ("Muda-Windows-Private-dark", "Muda-Windows-Private", "Win11-dark", "Qogir-Dark", "breeze-dark")
            if mode == "dark"
            else ("Muda-Windows-Private", "Win11", "Qogir-Light", "breeze")
        )
        for c in candidates:
            if has_icon_theme(c, data_dir):
                return c
        return "breeze-dark" if mode == "dark" else "breeze"

    preferred = "Muda-Nothing-Light" if mode == "light" else "Muda-Nothing"
    if has_icon_theme(preferred, data_dir):
        direct_muda = data_dir / "muda" / "icons" / preferred
        exported_xdg = data_dir / "icons" / preferred
        if (direct_muda / "index.theme").is_file() and not (exported_xdg / "index.theme").is_file():
            link_path = data_out / "icons" / preferred
            atomic_symlink(str(direct_muda), link_path)
            written_links.add(link_path)
        return preferred
    return write_nothing_monochrome_fallback_icons(data_out, mode, written_files)


def choose_qt_style() -> str:
    """Breeze follows the colours of the scheme; Kvantum themes bring their own, which left black on black."""
    dirs = ("/usr/lib/qt6/plugins/styles", "/usr/lib64/qt6/plugins/styles")
    return "Breeze" if any(Path(d, "breeze6.so").is_file() for d in dirs) else "Fusion"


def load_color_scheme_text(style: str, mode: str) -> str:
    """Load profile-specific Dolphin KDE color scheme (self-contained in module, or themes/profiles/)."""
    fname = f"{style}-{mode}.colors"
    candidates = [
        THEMES_PROFILES_DIR / fname,
        MODULE_ROOT / "styles" / fname,
    ]
    env_root = os.environ.get("MUDA_REPO_ROOT", "").strip()
    if env_root:
        candidates.insert(0, Path(env_root) / "themes" / "profiles" / fname)
    for p in candidates:
        if p.is_file():
            return p.read_text(encoding="utf-8")
    sys_candidates = (
        ("FluentDark.colors", "BreezeDark.colors")
        if style == "windows" and mode == "dark"
        else ("FluentLight.colors", "BreezeLight.colors")
        if style == "windows"
        else ("KvFlat.colors", "BreezeDark.colors")
        if mode == "dark"
        else ("KvFlatLight.colors", "BreezeLight.colors")
    )
    for sys_fname in sys_candidates:
        p = Path("/usr/share/color-schemes") / sys_fname
        if p.is_file():
            return p.read_text(encoding="utf-8")
    return ""


def write_overlay_kdeglobals_and_qtengine(
    *,
    style: str,
    mode: str,
    icon_theme: str,
    qt_style: str,
    cfg_out: Path,
    written_files: set[Path],
) -> None:
    """Write XDG_CONFIG_DIRS fallback kdeglobals/qtengine files inside our overlay dir.

    Copies the color scheme into cfg_out/qtengine/muda-dolphin.colors so no release/repo
    path is ever written into config files.
    """
    cs_text = load_color_scheme_text(style, mode)
    cs_sections = read_ini_keys(cs_text) if cs_text else {}

    # Letters of the style: its profile file, the same that themes/apply.py gives to the other programs
    look = ((read_json(THEMES_PROFILES_DIR / f"{style}.json") or {}).get("modes") or {}).get(mode) or {}
    family, size = (look.get("font") or ["Inter"])[0], int(look.get("font_size") or 10)

    changes: dict[str, dict[str, str | None]] = {
        "KDE": {"widgetStyle": qt_style},
        "Icons": {"Theme": icon_theme},
    }
    general_patch: dict[str, str | None] = {
        "font": f"{family},{size},-1,5,50,0,0,0,0,0",
        "ColorScheme": cs_sections.get("General", {}).get("ColorScheme") or f"Muda{style.title()}{mode.title()}",
    }
    changes["General"] = general_patch

    for sec, kvs in cs_sections.items():
        if sec.startswith("Colors:") or sec.startswith("ColorEffects:") or sec == "WM":
            changes[sec] = dict(kvs)
    if style == "windows" and "Colors:Selection" in changes:  # Explorer marks in grey, so the text keeps its colour
        changes["Colors:Selection"].update({k: v for k, v in cs_sections.get("Colors:View", {}).items() if k.startswith("Foreground")})

    kde_path = cfg_out / "kdeglobals"
    # [$i]: these colours, font and icons win over the user's kdeglobals, for this program only
    atomic_write_text(kde_path, re.sub(r"(?m)^([^\[#=\n][^=\n]*)=", r"\1[$i]=", patch_ini_text("", changes)))
    written_files.add(kde_path)

    qt_out_dir = cfg_out / "qtengine"
    local_colors_path = qt_out_dir / "muda-dolphin.colors"
    if cs_text:
        atomic_write_text(local_colors_path, cs_text)
        written_files.add(local_colors_path)

    qt_cfg: dict[str, Any] = {
        "theme": {
            "style": qt_style,
            "iconTheme": icon_theme,
            "font": {"family": family, "size": size},
        }
    }
    if cs_text:
        qt_cfg["theme"]["colorScheme"] = str(local_colors_path)
    qt_path = qt_out_dir / "config.json"
    atomic_write_json(qt_path, qt_cfg)
    written_files.add(qt_path)


NEW_WINDOW_SCRIPT = """#!/usr/bin/env bash
# Managed by muda modules/files. Dolphin opens its new windows with the command "dolphin".
exec "$(dirname -- "${BASH_SOURCE[0]}")/../../../launch" "$@"
"""


def build_launch_script() -> str:
    """Launcher stored at $XDG_CONFIG_HOME/muda/files/launch, without paths of a release.

    XDG_CONFIG_HOME and XDG_DATA_HOME stay the user's, so the trash, Dolphin's own settings
    and everything opened from Dolphin never write into our folder.
    """
    return """#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Managed by muda modules/files. Starts Dolphin with the look of the active style, through
# XDG_CONFIG_DIRS, XDG_DATA_DIRS and options only: the user's own files win.
set -euo pipefail

real_data="${XDG_DATA_HOME:-$HOME/.local/share}"
src="${BASH_SOURCE[0]}"
if [[ ! -L $src && $src == /* && $src != */./* && $src != */../* ]]; then
    script_dir="${src%/*}"
else
    script_dir="$(cd -P -- "$(dirname -- "$src")" && pwd)"
fi
cur="$script_dir/current"

# The real Dolphin, not our command for new windows
path=
IFS=: read -ra dirs <<<"$PATH"
for dir in "${dirs[@]}"; do
    [[ $dir == "$script_dir"/* ]] || path+="${path:+:}$dir"
done
dolphin="$(PATH="$path" type -P dolphin)" || { echo "files: Dolphin is not installed" >&2; exit 127; }

if [[ ! -d $cur/config ]]; then
    PATH="$path" exec "$dolphin" "$@"
fi

# A window opened from a window of ours has the folders already
if [[ ":${XDG_CONFIG_DIRS:-}:" != *":$cur/config:"* ]]; then
    extra="$cur/data"
    # The style plugin loads our toolbars itself. Without it: given a newer layout, KDE rewrites the
    # toolbars the user made, so ours stays away
    [[ -r $cur/qt/styles/muda-explorer.so || -e $real_data/kxmlgui5/dolphin/dolphinui.rc ]] || extra="$cur/ui:$extra"
    private="$real_data/muda/private/windows-icons"
    [[ ! -d $private/icons ]] || extra+=":$private"
    [[ ! -d $real_data/muda/apps/current ]] || extra+=":$real_data/muda/apps/current"
    export XDG_CONFIG_DIRS="$cur/config:${XDG_CONFIG_DIRS:-/etc/xdg}"
    export XDG_DATA_DIRS="$extra:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
fi
export QT_WAYLAND_DISABLE_WINDOWDECORATION="${QT_WAYLAND_DISABLE_WINDOWDECORATION:-1}"
export PATH="$cur/bin:$path"

look=()
[[ ! -e /usr/lib/qt6/plugins/styles/breeze6.so && ! -e /usr/lib64/qt6/plugins/styles/breeze6.so ]] || look=(-style breeze)
target="$(readlink -- "$cur" 2>/dev/null || printf '%s' "$cur")"
style="${target##*/}"
if [[ $look && -r $cur/qt/styles/muda-explorer.so ]]; then
    look=(-style muda-explorer)
    [[ $style == windows ]] || look=(-style muda-files)
    export QT_PLUGIN_PATH="$cur/qt${QT_PLUGIN_PATH:+:$QT_PLUGIN_PATH}"
    export MUDA_FILES_UI="$cur/ui/kxmlgui5/dolphin/dolphinui.rc"
    # Views of folders and the size of the window: apart from those of the user's own Dolphin
    view="$real_data/muda/files-$style/dolphin/view_properties/global"
    if [[ -r $cur/view.directory && ( ! -r $view/shipped || $cur/view.directory -nt $view/shipped ) ]] && ! cmp -s "$cur/view.directory" "$view/shipped"; then
        mkdir -p "$view" && cp "$cur/view.directory" "$view/.directory" && cp "$cur/view.directory" "$view/shipped"
    fi
    state="${XDG_STATE_HOME:-$HOME/.local/state}/muda/files-$style"
    if [[ -d $state ]] || mkdir -p "$state"; then
        export MUDA_FILES_STATE="${XDG_STATE_HOME:-}" XDG_STATE_HOME="$state" # the plugin gives the user's back
    fi
    if [[ $style == windows ]]; then
        # KDE has gaps in European Portuguese: better Brazilian words there than English ones
        [[ ${LC_ALL:-${LC_MESSAGES:-${LANG:-}}} != pt_PT* || ${LANGUAGE:-} ]] || export LANGUAGE=pt_PT:pt:pt_BR
        (($#)) || set -- recentlyused:/files # Explorer opens on Home
    fi
fi
[[ ! -r $cur/dolphin.qss ]] || look+=(-stylesheet "$cur/dolphin.qss")
exec "$dolphin" "${look[@]}" "$@"
"""


def build_desktop_entry(style: str, name: str, icon: str, launch_path: Path) -> str:
    safe_name = sanitize_desktop_value(name)
    safe_icon = sanitize_desktop_value(icon)
    safe_style = sanitize_desktop_value(style)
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


def _prune_empty_parents(path: Path, stop_at: Path) -> None:
    """Remove empty parent directories strictly inside stop_at (never deleting non-empty dirs)."""
    try:
        stop_res = stop_at.resolve()
    except OSError:
        return
    cur = path.parent
    while True:
        try:
            cur_res = cur.resolve()
        except OSError:
            break
        if cur_res == stop_res or stop_res not in cur_res.parents:
            # Also try removing stop_at itself if completely empty
            if cur_res == stop_res:
                with contextlib.suppress(OSError):
                    cur.rmdir()
            break
        try:
            cur.rmdir()
        except OSError:
            break
        cur = cur.parent


def _load_manifest(state_dir: Path) -> tuple[set[Path], set[Path]]:
    data = read_json(state_dir / "muda" / MANIFEST_FILENAME)
    if not data or data.get("version") != 1:
        return set(), set()
    files = {Path(p) for p in (data.get("files") or []) if isinstance(p, str)}
    links = {Path(p) for p in (data.get("links") or []) if isinstance(p, str)}
    return files, links


def _save_manifest(state_dir: Path, files: set[Path], links: set[Path]) -> None:
    manifest_path = state_dir / "muda" / MANIFEST_FILENAME
    if not files and not links:
        manifest_path.unlink(missing_ok=True)
        return
    atomic_write_json(
        manifest_path,
        {
            "version": 1,
            "files": sorted(str(p) for p in files),
            "links": sorted(str(p) for p in links),
        },
    )


def _is_within_owned_roots(path: Path, roots: tuple[Path, ...]) -> bool:
    for r in roots:
        try:
            rr = r.resolve()
            pr = path.parent.resolve()
            if pr == rr or rr in pr.parents:
                return True
        except OSError:
            continue
    return False


def remove_managed_files_only(
    *,
    config_dir: Path,
    data_dir: Path,
    state_dir: Path,
    keep_files: set[Path] | None = None,
    keep_links: set[Path] | None = None,
) -> bool:
    """Unlink ONLY files/symlinks we previously wrote by exact path; never rmtree directories.

    Any foreign file inside our directories is preserved untouched.
    """
    cfg_root = ensure_safe_owned_root(config_dir, "muda", "files")
    data_root = ensure_safe_owned_root(data_dir, "muda", "files")
    owned_roots = (cfg_root, data_root)
    keep_f = keep_files or set()
    keep_l = keep_links or set()

    prev_files, prev_links = _load_manifest(state_dir)
    # Include fixed known top-level files when doing full cleanup (keep sets empty)
    if not keep_f and not keep_l:
        prev_links.update({cfg_root / "current", data_root / "current"})
        prev_files.update({cfg_root / "launch", cfg_root / MARKER_FILENAME, data_root / MARKER_FILENAME})

    removed = False
    for lp in sorted(prev_links - keep_l):
        if not _is_within_owned_roots(lp, owned_roots):
            continue
        if lp.is_symlink():
            lp.unlink()
            removed = True
            for r in owned_roots:
                _prune_empty_parents(lp, r)

    for fp in sorted(prev_files - keep_f):
        if not _is_within_owned_roots(fp, owned_roots):
            continue
        if fp.is_file() and not fp.is_symlink():
            fp.unlink()
            removed = True
            for r in owned_roots:
                _prune_empty_parents(fp, r)

    if not keep_f and not keep_l:
        for r in owned_roots:
            with contextlib.suppress(OSError):
                r.rmdir()
        _save_manifest(state_dir, set(), set())

    return removed


def apply_mime_default(
    config_dir: Path,
    state_dir: Path,
    *,
    consent_granted: bool,
    enable_default: bool,
) -> tuple[bool, list[str]]:
    """Set or revert [Default Applications] inode/directory in mimeapps.list safely.

    - Never writes unless consent_granted AND enable_default are both True.
    - Refuses symlinked mimeapps.list.
    - Refuses files with duplicate [Default Applications] sections.
    - Preserves file permissions and non-UTF-8 bytes (surrogateescape).
    - Respects later out-of-band user choices across mode/style switches (never overwrites).
    """
    warnings: list[str] = []
    backup_path = state_dir / "muda" / MIME_BACKUP_FILENAME

    if not enable_default or not consent_granted:
        if backup_path.is_file():
            revert_mime_default(config_dir, state_dir, warnings)
        return False, warnings

    sym = find_symlink_in_relpath(config_dir, "mimeapps.list")
    if sym is not None:
        warnings.append(f"skipping mimeapps.list: {sym} is a symlink")
        return False, warnings

    mime_path = config_dir / "mimeapps.list"
    existed = mime_path.is_file()
    existing_text = (
        mime_path.read_text(encoding="utf-8", errors="surrogateescape") if existed else ""
    )

    if existed and count_ini_section(existing_text, "Default Applications") > 1:
        warnings.append("skipping mimeapps.list: duplicate [Default Applications] section")
        return False, warnings

    cur_map = read_ini_keys(existing_text)
    cur_val = cur_map.get("Default Applications", {}).get("inode/directory")

    desired_val = f"{DESKTOP_ID};"
    ours_vals = [desired_val, DESKTOP_ID]

    backup = read_json(backup_path)
    if backup is not None:
        recorded_ours = backup.get("ours") or ours_vals
        if cur_val not in recorded_ours:
            # User changed inode/directory out of band after we set it: respect their choice permanently.
            warnings.append("mimeapps.list: user changed inode/directory out of band; leaving user choice untouched")
            return False, warnings
    else:
        backup = {
            "version": 1,
            "config_dir": str(config_dir),
            "existed": existed,
            "old": cur_val,
            "ours": ours_vals,
        }
        # Write-ahead backup BEFORE touching mimeapps.list
        atomic_write_json(backup_path, backup)

    if cur_val != desired_val:
        updated = patch_ini_text(existing_text, {"Default Applications": {"inode/directory": desired_val}})
        atomic_write_text(mime_path, updated, errors="surrogateescape")

    return True, warnings


def revert_mime_default(config_dir: Path, state_dir: Path, warnings: list[str]) -> bool:
    backup_path = state_dir / "muda" / MIME_BACKUP_FILENAME
    if not backup_path.is_file():
        return False

    backup = read_json(backup_path)
    if backup is None or backup.get("version") != 1:
        warnings.append(f"corrupt mime backup {backup_path}; leaving mimeapps.list untouched")
        return False

    sym = find_symlink_in_relpath(config_dir, "mimeapps.list")
    if sym is not None:
        # Keep backup_path intact so undo can still restore if the symlink is later removed.
        warnings.append(f"skipping mimeapps.list restore: {sym} is a symlink (backup kept)")
        return False

    mime_path = config_dir / "mimeapps.list"
    restored = False
    if mime_path.is_file():
        existing_text = mime_path.read_text(encoding="utf-8", errors="surrogateescape")
        if count_ini_section(existing_text, "Default Applications") > 1:
            warnings.append("skipping mimeapps.list restore: duplicate [Default Applications] section (backup kept)")
            return False
        cur_map = read_ini_keys(existing_text)
        cur_val = cur_map.get("Default Applications", {}).get("inode/directory")
        ours_vals = backup.get("ours") or [f"{DESKTOP_ID};", DESKTOP_ID]
        if cur_val in ours_vals:
            old_val = backup.get("old")
            updated = patch_ini_text(existing_text, {"Default Applications": {"inode/directory": old_val}})
            if updated.strip() == "" and not backup.get("existed"):
                mime_path.unlink(missing_ok=True)
            else:
                atomic_write_text(mime_path, updated, errors="surrogateescape")
            restored = True
    backup_path.unlink(missing_ok=True)
    return restored


def _place_group_re(group: str, state: str) -> re.Pattern[str]:
    return re.compile(rf"(<GroupState-{group}-IsHidden>){state}(</GroupState-{group}-IsHidden>)")


def _own_places(text: str) -> list[tuple[str, str]] | None:
    """Address and title of every place except drives; None if unreadable or something is hidden by hand."""
    import xml.etree.ElementTree as ET
    try:
        root = ET.fromstring(text)
    except ET.ParseError:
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
    if note_path.exists() and read_json(note_path) is None:
        return []
    note = read_json(note_path) or {}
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
    atomic_write_json(note_path, note)
    atomic_write_text(data_dir / PLACES_REL, head + "".join(f"{x}\n" for x in new) + "</xbel>" + tail)
    return warnings


def drop_closed_link(home: Path, state_dir: Path) -> None:
    """The installer of 0.0.3 made ~/Backups, a link to a folder of root alone. Only that link goes, once."""
    link, target = home / "Backups", "/data/backups"
    note_path = state_dir / "muda" / USER_NOTE_FILENAME
    note = read_json(note_path)
    if note is None and note_path.exists() or (note or {}).get("backupsLink"):
        return
    with contextlib.suppress(OSError):
        if link.is_symlink() and os.readlink(link) == target and os.path.isdir(target) and not os.access(target, os.R_OK | os.X_OK):
            link.unlink()
            atomic_write_json(note_path, {**(note or {}), "backupsLink": "removed"})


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


def _read_user_file(data_dir: Path, rel: str, warnings: list[str]) -> str | None:
    """Text of the file, None if there is none; raises OSError or ValueError when it must be left alone."""
    link = find_symlink_in_relpath(data_dir, rel)
    if link is not None:
        warnings.append(f"skipping {rel}: {link} is a symlink")
        raise ValueError(rel)
    path = data_dir / rel
    return path.read_text(encoding="utf-8") if path.exists() else None


def apply_user_data(data_dir: Path, state_dir: Path, wanted: dict[str, str], consented: set[str]) -> list[str]:
    """Places and first view of a user who has none yet; in existing places only the extra groups are hidden.

    Done once and noted. What the user changes afterwards is never touched again.
    """
    warnings: list[str] = []
    note_path = state_dir / "muda" / USER_NOTE_FILENAME
    revert_user_data(data_dir, state_dir, warnings, only=set(wanted) - consented)
    if note_path.exists() and read_json(note_path) is None:
        return [*warnings, f"corrupt note {note_path}; leaving the user's files untouched"]
    note = read_json(note_path) or {}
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
        atomic_write_json(note_path, note)
        atomic_write_text(data_dir / rel, text)
    return warnings


def revert_user_data(data_dir: Path, state_dir: Path, warnings: list[str], only: set[str] | None = None, keep_pins: bool = False) -> None:
    note_path = state_dir / "muda" / USER_NOTE_FILENAME
    note = read_json(note_path)
    if note is None:
        return
    if note.get("pins") and not keep_pins and (only is None or PLACES_REL in only):
        with contextlib.suppress(OSError, ValueError):
            now = _read_user_file(data_dir, PLACES_REL, warnings)
            text, note["pins"] = unpin_places(now or "", note["pins"])
            if now is not None and text != now:
                atomic_write_text(data_dir / PLACES_REL, text)
        if not note["pins"]:
            del note["pins"]
    for rel in sorted(set(note) & {PLACES_REL, VIEW_REL}):
        if keep_pins and rel == PLACES_REL and note.get("pins") and "created" in note[rel]:
            continue
        if only is not None and rel not in only:
            continue
        rec = note[rel]
        try:
            now = _read_user_file(data_dir, rel, warnings)
        except (OSError, ValueError):
            continue
        if now is not None and "created" in rec:
            same = now == rec["created"]
            if rel == PLACES_REL and not same:
                places = _own_places(now)
                same = places is not None and places == _own_places(rec["created"])
            if same:
                (data_dir / rel).unlink()
        elif now is not None:
            text = now
            for group in rec.get("hidden", []):
                text = _place_group_re(group, "true").sub(r"\1false\2", text)
            if text != now:
                atomic_write_text(data_dir / rel, text)
        del note[rel]
    if note:
        atomic_write_json(note_path, note)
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
    if not is_safe_name(style):
        raise ValueError(f"invalid style name: {style!r}")
    if fallback is not None and fallback != "" and not is_safe_name(fallback):
        raise ValueError(f"invalid fallback style name: {fallback!r}")
    if mode not in VALID_MODES:
        mode = "dark"

    cdir = config_dir or default_config_dir()
    ddir = data_dir or default_data_dir()
    sdir = state_dir or default_state_dir()
    eff_settings = normalize_settings(settings)

    cfg_root = ensure_safe_owned_root(cdir, "muda", "files")
    data_root = ensure_safe_owned_root(ddir, "muda", "files")
    eff_style = resolve_effective_style(style, fallback)

    with state_lock(sdir):
        drop_closed_link(resolve_user_home(cdir), sdir)
        if eff_style is None:
            warnings: list[str] = []
            revert_mime_default(cdir, sdir, warnings)
            pinned = PLACES_REL in (user_data_consent or set())
            revert_user_data(ddir, sdir, warnings, keep_pins=pinned)
            if pinned:
                home = resolve_user_home(cdir)
                warnings += pin_places(ddir, sdir, build_user_places_xbel(cdir, home), home, second_disk())
            remove_managed_files_only(config_dir=cdir, data_dir=ddir, state_dir=sdir)
            (sdir / "muda" / STATE_FILENAME).unlink(missing_ok=True)
            return {
                "active": style,
                "applied": False,
                "untouched": True,
                "warnings": warnings,
            }

        home = resolve_user_home(cdir)
        written_files: set[Path] = set()
        written_links: set[Path] = set()

        cfg_profile = cfg_root / "profiles" / eff_style
        data_profile = data_root / "profiles" / eff_style
        cfg_out = cfg_profile / "config"
        data_out = cfg_profile / "data"

        # Markers
        for marker in (cfg_root / MARKER_FILENAME, data_root / MARKER_FILENAME):
            atomic_write_text(marker, "muda-files\n")
            written_files.add(marker)

        icon_theme = choose_icon_theme(eff_style, mode, ddir, data_out, written_files, written_links)
        # 1. Overlay dolphinrc (XDG_CONFIG_DIRS)
        drc_path = cfg_out / "dolphinrc"
        # [$i]: Dolphin of this style neither reads nor writes the dolphinrc of the user's own Dolphin
        atomic_write_text(drc_path, "[$i]\n" + build_dolphinrc(eff_style, eff_settings, icon_theme))
        written_files.add(drc_path)

        # 2. Toolbars. Apart from data/, because `launch` offers them only to users without their own
        style_src = MODULE_ROOT / "styles" / eff_style
        for src, dst in (
            (style_src / "dolphinui.rc", cfg_profile / "ui" / "kxmlgui5" / "dolphin" / "dolphinui.rc"),
            (style_src / "dolphin.qss", cfg_profile / "dolphin.qss"),
        ):
            atomic_write_text(dst, src.read_text(encoding="utf-8"))
            written_files.add(dst)
        for src in sorted((style_src / "icons").glob("*.svg")):
            dst = data_out / "icons" / "hicolor" / "scalable" / "actions" / src.name
            atomic_write_text(dst, src.read_text(encoding="utf-8"))
            written_files.add(dst)
        for src in sorted((style_src / "places").glob("*.svg")):
            for theme in ("Win11", "Win11-dark"):
                for size in (f"{at}/{px}" for at in ("places", "places@2x") for px in SMALL_SIZES):
                    for name in (src.stem, *SMALL_PLACES[src.stem]):
                        dst = data_out / "icons" / theme / size / f"{name}.svg"
                        atomic_write_text(dst, src.read_text(encoding="utf-8"))
                        written_files.add(dst)
        # First view of folders; `launch` puts it where Dolphin of this style keeps its views
        dst = cfg_profile / "view.directory"
        atomic_write_text(dst, build_view_properties(eff_style, eff_settings))
        written_files.add(dst)
        # The Explorer look, when it is built (plugins/explorer); without it Breeze and the qss stay
        if EXPLORER_PLUGIN.is_file():
            dst = cfg_profile / "qt" / "styles" / "muda-explorer.so"
            dst.parent.mkdir(parents=True, exist_ok=True)
            tmp = dst.with_name(f".{dst.name}.{os.getpid()}")
            shutil.copyfile(EXPLORER_PLUGIN, tmp)
            os.replace(tmp, dst)  # an open Dolphin keeps the file it has
            written_files.add(dst)
        shim = cfg_profile / "bin" / "dolphin"
        atomic_write_text(shim, NEW_WINDOW_SCRIPT, executable=True)
        written_files.add(shim)
        # Properties of modules/twins; plugins/explorer looks for this command
        if eff_style == "windows" and TWIN.is_file():
            shim = cfg_profile / "bin" / "muda-properties"
            atomic_write_text(shim, f'#!/usr/bin/env bash\nexec {shlex.quote(str(TWIN))} properties "$@"\n', executable=True)
            written_files.add(shim)
        if PREVIEW.is_file():
            shim = cfg_profile / "bin" / "muda-preview"
            atomic_write_text(shim, f'#!/usr/bin/env bash\nexec {shlex.quote(str(PREVIEW))}\n', executable=True)
            written_files.add(shim)

        # 5. Overlay kdeglobals + qtengine + monochrome fallback icons (nothing)
        qt_style = choose_qt_style()
        write_overlay_kdeglobals_and_qtengine(
            style=eff_style,
            mode=mode,
            icon_theme=icon_theme,
            qt_style=qt_style,
            cfg_out=cfg_out,
            written_files=written_files,
        )

        # 6. Launcher wrapper at fixed user path ($XDG_CONFIG_HOME/muda/files/launch)
        launch_path = cfg_root / "launch"
        atomic_write_text(launch_path, build_launch_script(), executable=True)
        written_files.add(launch_path)

        # 7. Desktop entry using name & icon from @apps-
        app_name, app_icon = resolve_apps_identity(eff_style, cdir, apps_styles_dir=apps_styles_dir)
        de_path = data_profile / "applications" / DESKTOP_ID
        atomic_write_text(de_path, build_desktop_entry(eff_style, app_name, app_icon, launch_path))
        written_files.add(de_path)

        # 8. Update atomic current symlinks
        cfg_cur = cfg_root / "current"
        data_cur = data_root / "current"
        atomic_symlink(f"profiles/{eff_style}", cfg_cur)
        atomic_symlink(f"profiles/{eff_style}", data_cur)
        written_links.add(cfg_cur)
        written_links.add(data_cur)

        # 9. Remove only stale managed files from previous styles/modes (NEVER rmtree foreign files!)
        remove_managed_files_only(
            config_dir=cdir,
            data_dir=ddir,
            state_dir=sdir,
            keep_files=written_files,
            keep_links=written_links,
        )
        _save_manifest(sdir, written_files, written_links)

        # 10. Optional default folder handler (inode/directory) ONLY with explicit consent
        mime_applied, warnings = apply_mime_default(
            cdir,
            sdir,
            consent_granted=consent_granted,
            enable_default=bool(eff_settings["set_default_for_folders"]),
        )

        # 11. The two files Dolphin reads only from the user's data folder, with consent
        warnings += apply_user_data(
            ddir,
            sdir,
            {
                PLACES_REL: build_user_places_xbel(cdir, home),
                VIEW_REL: build_view_properties(eff_style, eff_settings),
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
        atomic_write_json(sdir / "muda" / STATE_FILENAME, state_payload)
        return state_payload


def undo_style(
    *,
    config_dir: Path | None = None,
    data_dir: Path | None = None,
    state_dir: Path | None = None,
) -> dict[str, Any]:
    cdir = config_dir or default_config_dir()
    ddir = data_dir or default_data_dir()
    sdir = state_dir or default_state_dir()
    warnings: list[str] = []

    with state_lock(sdir):
        mime_restored = revert_mime_default(cdir, sdir, warnings)
        revert_user_data(ddir, sdir, warnings)
        removed = remove_managed_files_only(config_dir=cdir, data_dir=ddir, state_dir=sdir)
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
        atomic_write_text(service, wanted)
    else:
        service.unlink()
    with contextlib.suppress(OSError, subprocess.SubprocessError):
        subprocess.run(["busctl", "--user", "call", "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "ReloadConfig"],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=5)


def check_module() -> tuple[bool, str]:
    missing = [cmd for cmd in ("dolphin", "python3") if shutil.which(cmd) is None]
    if missing:
        return False, f"missing required commands: {', '.join(missing)}"
    for st in SUPPORTED_STYLES:
        ui = MODULE_ROOT / "styles" / st / "dolphinui.rc"
        if not ui.is_file():
            return False, f"missing style resource: {ui}"
    return True, "ok"


def format_env(config_dir: Path | None = None, data_dir: Path | None = None) -> str:
    ddir = data_dir or default_data_dir()
    cur_data = str(ddir / "muda" / "files" / "current")
    existing = [p for p in os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":") if p and p != cur_data]
    return ":".join([cur_data] + existing)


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


def handle_module_hook(action: str) -> int:
    raw = "" if sys.stdin.isatty() else sys.stdin.read().strip()
    payload: dict[str, Any] = {}
    if raw:
        try:
            parsed = json.loads(raw)
            if isinstance(parsed, dict):
                payload = parsed
        except json.JSONDecodeError as exc:
            print(f"invalid hook JSON on stdin: {exc}", file=sys.stderr)
            return 1

    if payload.get("configDir"):
        p_cfg = Path(payload["configDir"])
        cdir = p_cfg.parent if p_cfg.name == "muda" else p_cfg
    else:
        cdir = default_config_dir()

    if payload.get("stateDir"):
        p_st = Path(payload["stateDir"])
        sdir = p_st.parent if p_st.name == "muda" else p_st
    else:
        sdir = default_state_dir()

    ddir = default_data_dir()

    if action == "hook-check":
        ok, msg = check_module()
        if not ok:
            print(msg, file=sys.stderr)
            return 1
        print(msg)
        return 0

    if action == "hook-undo":
        res = undo_style(config_dir=cdir, data_dir=ddir, state_dir=sdir)
        show_in_folder_with(None)
        print(json.dumps(res))
        return 0

    if action == "hook-apply":
        profile = str(payload.get("profile") or "default").strip() or "default"
        mode = str(payload.get("mode") or "dark").strip().lower()
        if mode not in VALID_MODES:
            mode = "dark"
        fallback = str(payload.get("fallback") or "").strip() or None
        settings = payload.get("settings") if isinstance(payload.get("settings"), dict) else None
        res = apply_style(
            profile,
            mode=mode,
            fallback=fallback,
            config_dir=cdir,
            data_dir=ddir,
            state_dir=sdir,
            settings=settings,
            consent_granted=has_consent(payload, cdir / "mimeapps.list", cdir, ddir),
            user_data_consent={rel for rel in (PLACES_REL, VIEW_REL) if has_consent(payload, ddir / rel, cdir, ddir)},
        )
        show_in_folder_with(Path(res["launch"]) if res.get("launch") else None)
        print(json.dumps(res))
        return 0

    return 2


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(description="muda Dolphin file manager style module (role: files)")
    sub = p.add_subparsers(dest="cmd", required=True)

    pa = sub.add_parser("apply", help="apply Dolphin layout for a style (windows, nothing, default)")
    pa.add_argument("style")
    pa.add_argument("--mode", choices=VALID_MODES, default="dark")
    pa.add_argument("--fallback", default="")
    pa.add_argument("--config-dir", type=Path, default=None)
    pa.add_argument("--data-dir", type=Path, default=None)
    pa.add_argument("--state-dir", type=Path, default=None)
    pa.add_argument("--set-default", action="store_true", help="set inode/directory in mimeapps.list (requires --consent)")
    pa.add_argument("--consent", action="store_true", help="explicit user consent for the userFiles of module.json")
    pa.add_argument("--json", action="store_true")

    for name in ("undo", "reset"):
        pu = sub.add_parser(name, help="remove muda Dolphin overlays and restore mimeapps.list")
        pu.add_argument("--config-dir", type=Path, default=None)
        pu.add_argument("--data-dir", type=Path, default=None)
        pu.add_argument("--state-dir", type=Path, default=None)
        pu.add_argument("--json", action="store_true")

    ps = sub.add_parser("status", help="print active files module state")
    ps.add_argument("--state-dir", type=Path, default=None)
    ps.add_argument("--json", action="store_true")

    pe = sub.add_parser("env", help="print XDG_DATA_DIRS with muda files current overlay first")
    pe.add_argument("--config-dir", type=Path, default=None)
    pe.add_argument("--data-dir", type=Path, default=None)

    for hook in ("hook-apply", "hook-undo", "hook-check"):
        sub.add_parser(hook, help=f"docs/MODULES.md {hook} entrypoint")

    return p


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    try:
        if args.cmd in ("hook-apply", "hook-undo", "hook-check"):
            return handle_module_hook(args.cmd)

        if args.cmd == "apply":
            cli_settings = dict(DEFAULT_SETTINGS)
            cli_settings["set_default_for_folders"] = bool(args.set_default)
            res = apply_style(
                args.style,
                mode=args.mode,
                fallback=args.fallback or None,
                config_dir=args.config_dir,
                data_dir=args.data_dir,
                state_dir=args.state_dir,
                settings=cli_settings,
                consent_granted=bool(args.consent),
                user_data_consent={PLACES_REL, VIEW_REL} if args.consent else set(),
            )
            if args.json:
                print(json.dumps(res, indent=2, ensure_ascii=False))
            else:
                print(f"files: style={res.get('active')} applied={res.get('applied', True)}")
            return 0

        if args.cmd in ("undo", "reset"):
            res = undo_style(config_dir=args.config_dir, data_dir=args.data_dir, state_dir=args.state_dir)
            if args.json:
                print(json.dumps(res, indent=2, ensure_ascii=False))
            else:
                print("files: undo complete")
            return 0

        if args.cmd == "status":
            sdir = args.state_dir or default_state_dir()
            st = read_json(sdir / "muda" / STATE_FILENAME) or {"active": "", "applied": False}
            if args.json:
                print(json.dumps(st, indent=2, ensure_ascii=False))
            else:
                print(f"active={st.get('active') or 'none'} mode={st.get('mode') or '-'}")
            return 0

        if args.cmd == "env":
            print(format_env(args.config_dir, args.data_dir))
            return 0
    except Exception as exc:
        print(f"files: error: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
