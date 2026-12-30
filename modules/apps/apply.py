#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Reversible per-style application identity and XDG desktop-entry manager.

Reads format-1 style maps from modules/apps/styles/<style>.json merged per role
and per field with user overrides under ~/.config/muda/modules/apps/. Generates
desktop entries ONLY inside our owned folder ($XDG_DATA_HOME/muda/apps/profiles/
<style>/applications/) behind a single atomic symlink ($XDG_DATA_HOME/muda/apps/
current) meant to sit first in XDG_DATA_DIRS. Never writes to
~/.local/share/applications, /usr/share/applications, or user app rc files.
Undo (reset) removes all generated files and the current link cleanly.
"""

from __future__ import annotations

import argparse
import contextlib
import copy
import fcntl
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any, Iterator

SAFE_NAME_RE = re.compile(r"^[a-zA-Z0-9_-]+$")
SAFE_DESKTOP_ID_RE = re.compile(r"^[a-zA-Z0-9._-]+$")
CTRL_CHARS_RE = re.compile(r"[\x00-\x1f\x7f]")
LOCALIZED_NAME_RE = re.compile(r"^\s*Name\[[^\]]+\]\s*=")
SECTION_RE = re.compile(r"^\s*\[(.+)\]\s*$")

MODULE_ROOT = Path(__file__).resolve().parent
DEFAULT_STYLES_DIR = MODULE_ROOT / "styles"
DEFAULT_CONFIGS_DIR = MODULE_ROOT / "configs"
# The optional module beside this one; without it the role goes to the next program in the list
TASK_MANAGER = MODULE_ROOT.parent / "task-manager" / "open"
SERVICES = MODULE_ROOT.parent / "services" / "open"
STORE = MODULE_ROOT.parent / "store" / "open"
# Pictures of our own programs that no icon theme has: name -> file. The folder pixmaps is searched after the themes
OWN_ICONS = {"muda-store": MODULE_ROOT.parent / "store" / "windows" / "icons" / "store.svg"}
TWIN = MODULE_ROOT.parent / "twins" / "open"
# Our own programs: id -> (command, comment, more lines of the desktop entry)
OWN_APPS = {
    "muda-task-manager": ((TASK_MANAGER,), "Processes, performance, startup apps and services",
                          "Categories=System;Monitor;\nKeywords=task;process;monitor;cpu;memory;performance;taskmgr;\n"),
    "muda-services": ((SERVICES,), "What runs on this computer and which ports are open",
                      "Categories=System;Monitor;\nKeywords=services;ports;systemd;daemon;server;log;network;services.msc;\n"),
    "muda-store": ((STORE,), "Find, install, update and remove programs",
                   "Categories=System;PackageManager;\nKeywords=store;shop;install;uninstall;download;programs;apps;software;updates;\n"),
    "muda-calculator": ((TWIN, "calculator"), "Standard, scientific and programmer calculator, dates and units",
                        "Categories=Utility;Calculator;\nKeywords=calc;math;converter;\n"),
    "muda-notepad": ((TWIN, "notepad"), "Write and change plain text",
                     "Categories=Utility;TextEditor;\nKeywords=text;editor;notes;\nMimeType=text/plain;\n"),
}


def own_app(norm_id: str) -> bool:
    return norm_id in OWN_APPS and OWN_APPS[norm_id][0][0].is_file()

MARKER_FILENAME = ".muda-apps-managed"
STATE_FILENAME = "apps-state.json"
LOCK_FILENAME = "apps.lock"

# Settings key format used by docs/MODULES.md generated settings page:
#   canonical (NAME_RE-safe): role_<role>_<name|icon|app> (underscores in role -> hyphens)
#   legacy dotted:            role.<role>.<name|icon|app>
SETTING_KEY_RE = re.compile(r"^role[._]([a-z0-9_-]+)[._](name|icon|app)$")


def is_safe_name(name: Any) -> bool:
    return isinstance(name, str) and bool(SAFE_NAME_RE.match(name))


def is_safe_desktop_id(desktop_id: Any) -> bool:
    if not isinstance(desktop_id, str) or not desktop_id:
        return False
    if ".." in desktop_id or "/" in desktop_id or "\\" in desktop_id:
        return False
    return bool(SAFE_DESKTOP_ID_RE.match(desktop_id))


def sanitize_desktop_value(val: str) -> str:
    """Strip control characters so user/external text can never inject .desktop keys."""
    return CTRL_CHARS_RE.sub("", str(val or "")).strip()


def normalize_key(app_id: Any) -> str:
    s = str(app_id or "").strip().lower()
    if s.endswith(".desktop"):
        s = s[:-8]
    return s


def default_data_dir() -> Path:
    xdg = os.environ.get("XDG_DATA_HOME", "").strip()
    if xdg:
        return Path(xdg)
    return Path.home() / ".local" / "share"


def default_config_dir() -> Path:
    xdg = os.environ.get("XDG_CONFIG_HOME", "").strip()
    if xdg:
        return Path(xdg)
    return Path.home() / ".config"


def default_state_dir() -> Path:
    xdg = os.environ.get("XDG_STATE_HOME", "").strip()
    if xdg:
        return Path(xdg)
    return Path.home() / ".local" / "state"


def default_muda_config_dir(xdg_config_dir: Path | None = None) -> Path:
    if xdg_config_dir is not None:
        return xdg_config_dir / "muda"
    user_dir = os.environ.get("MUDA_USER_DIR", "").strip()
    if user_dir:
        return Path(user_dir)
    return default_config_dir() / "muda"


def default_muda_state_dir(xdg_state_dir: Path | None = None) -> Path:
    if xdg_state_dir is not None:
        return xdg_state_dir / "muda"
    return default_state_dir() / "muda"


def default_user_modules_dir(muda_config_dir: Path) -> Path:
    return muda_config_dir / "modules"


def system_data_dirs_list(raw: str | None, exclude_root: Path) -> list[Path]:
    raw_str = raw if raw is not None else os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share")
    out: list[Path] = []
    seen: set[str] = set()
    try:
        excl_resolved = exclude_root.resolve()
    except OSError:
        excl_resolved = exclude_root
    for part in raw_str.split(":"):
        part = part.strip()
        if not part:
            continue
        p = Path(part)
        try:
            pr = p.resolve()
        except OSError:
            pr = p
        # Never read back our own generated folder
        if pr == excl_resolved or excl_resolved in pr.parents:
            continue
        key = str(pr)
        if key not in seen:
            seen.add(key)
            out.append(p)
    return out


@contextlib.contextmanager
def state_lock(muda_state_dir: Path) -> Iterator[None]:
    muda_state_dir.mkdir(parents=True, exist_ok=True)
    lock_path = muda_state_dir / LOCK_FILENAME
    with open(lock_path, "a+", encoding="utf-8") as handle:
        fcntl.flock(handle.fileno(), fcntl.LOCK_EX)
        try:
            yield
        finally:
            fcntl.flock(handle.fileno(), fcntl.LOCK_UN)


def read_json(path: Path) -> dict[str, Any] | None:
    if not path.is_file():
        return None
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        return data if isinstance(data, dict) else None
    except (OSError, json.JSONDecodeError):
        return None


def atomic_write_text(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix=".muda-apps-", suffix=".tmp", dir=str(path.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write(text)
        os.replace(tmp, path)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


def atomic_symlink(target: str, link_path: Path) -> None:
    link_path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix=".muda-link-", dir=str(link_path.parent))
    os.close(fd)
    os.unlink(tmp)
    try:
        os.symlink(target, tmp)
        os.replace(tmp, link_path)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


def merge_overlay(merged: dict[str, dict[str, Any]], data: dict[str, Any] | None) -> None:
    if not data or data.get("format") != 1:
        return
    roles = data.get("roles")
    if not isinstance(roles, dict):
        return
    for role_key, src in roles.items():
        if not isinstance(role_key, str) or not isinstance(src, dict):
            continue
        cur = merged.setdefault(
            role_key,
            {"name": "", "icon": "", "desktopIds": [], "wmClasses": [], "preserveOriginal": False},
        )
        if isinstance(src.get("name"), str):
            cur["name"] = src["name"]
        if isinstance(src.get("icon"), str):
            cur["icon"] = src["icon"]
        if isinstance(src.get("desktopIds"), list):
            cur["desktopIds"] = [str(x) for x in src["desktopIds"] if isinstance(x, str) and x.strip()]
        if isinstance(src.get("wmClasses"), list):
            cur["wmClasses"] = [str(x) for x in src["wmClasses"] if isinstance(x, str) and x.strip()]
        if isinstance(src.get("preserveOriginal"), bool):
            cur["preserveOriginal"] = src["preserveOriginal"]


def merge_flat_settings(merged: dict[str, dict[str, Any]], settings: dict[str, Any] | None) -> None:
    """Apply flat key/value overrides from docs/MODULES.md settings."""
    if not isinstance(settings, dict):
        return
    for key, raw_val in settings.items():
        m = SETTING_KEY_RE.match(str(key))
        if not m or not isinstance(raw_val, str):
            continue
        role_key = m.group(1).replace("_", "-")
        field = m.group(2)
        val = raw_val.strip()
        if not val:
            continue
        cur = merged.setdefault(
            role_key,
            {"name": "", "icon": "", "desktopIds": [], "wmClasses": [], "preserveOriginal": False},
        )
        if field == "name":
            cur["name"] = val
            cur["preserveOriginal"] = False
        elif field == "icon":
            cur["icon"] = val
            cur["preserveOriginal"] = False
        elif field == "app":
            clean_id = normalize_key(val)
            if clean_id and is_safe_desktop_id(clean_id):
                existing = [d for d in cur["desktopIds"] if normalize_key(d) != clean_id]
                cur["desktopIds"] = [clean_id] + existing
                wm_existing = [w for w in cur["wmClasses"] if normalize_key(w) != clean_id]
                cur["wmClasses"] = [clean_id] + wm_existing


def put_chosen_first(merged: dict[str, dict[str, Any]], choice: dict[str, Any] | None) -> None:
    """The program picked in Settings > Default apps (choice.json, written by nexus/apps.py)
    is the one that gets the role's name and icon."""
    if not choice or choice.get("format") != 1 or not isinstance(choice.get("roles"), dict):
        return
    for role_key, picked in choice["roles"].items():
        app = picked.get("app") if isinstance(picked, dict) else None
        if role_key in merged and is_safe_desktop_id(app):
            ids = merged[role_key]["desktopIds"]
            merged[role_key]["desktopIds"] = [app] + [d for d in ids if normalize_key(d) != normalize_key(app)]


def load_effective_roles(
    style: str,
    fallback: str | None = None,
    *,
    styles_dir: Path = DEFAULT_STYLES_DIR,
    config_dir: Path | None = None,
    muda_config_dir: Path | None = None,
    extra_settings: dict[str, Any] | None = None,
) -> tuple[dict[str, dict[str, Any]], bool]:
    """Load merged roles for style (+ fallback) + user overrides.

    Returns (roles_dict, found_any_map).
    """
    styles: list[str] = []
    if fallback and is_safe_name(fallback):
        styles.append(fallback)
    if is_safe_name(style) and style not in styles:
        styles.append(style)

    merged: dict[str, dict[str, Any]] = {}
    found_any = False

    for st in styles:
        data = read_json(styles_dir / f"{st}.json")
        if data is not None:
            found_any = True
            merge_overlay(merged, data)

    mcfg_dir = muda_config_dir if muda_config_dir is not None else default_muda_config_dir(config_dir)
    user_apps_dir = default_user_modules_dir(mcfg_dir) / "apps"
    for st in styles:
        udata = read_json(user_apps_dir / "styles" / f"{st}.json")
        if udata is not None:
            found_any = True
            merge_overlay(merged, udata)

    put_chosen_first(merged, read_json(user_apps_dir / "choice.json"))

    # Optional user settings.json for direct CLI runs outside ModuleManager
    usettings = read_json(user_apps_dir / "settings.json")
    if usettings:
        merge_flat_settings(merged, usettings)
    if extra_settings:
        merge_flat_settings(merged, extra_settings)

    return merged, found_any


def short_stem(app_id: str) -> str:
    n = normalize_key(app_id)
    return n.rsplit(".", 1)[-1] if "." in n else n


def primary_desktop_id(role_key: str, spec: dict[str, Any], search_dirs: list[Path]) -> str:
    """Return the first installed desktopId for a role (or muda-settings for settings)."""
    dids = spec.get("desktopIds", [])
    for did in dids:
        norm_id = normalize_key(did)
        if not norm_id:
            continue
        if role_key == "settings" and norm_id == "muda-settings":
            return norm_id
        if own_app(norm_id):
            return norm_id
        if find_source_desktop_file(norm_id, search_dirs) is not None:
            return norm_id
    return normalize_key(dids[0]) if dids else ""


def is_primary_match(role_key: str, spec: dict[str, Any], norm: str, search_dirs: list[Path]) -> bool:
    winner = primary_desktop_id(role_key, spec, search_dirs)
    if not winner or norm == normalize_key(role_key) or norm == winner or norm == short_stem(winner):
        return True
    for did in spec.get("desktopIds", []):
        d = normalize_key(did)
        if not d or d == winner:
            continue
        if norm == d or norm == short_stem(d):
            return False
    return True


def find_source_desktop_file(desktop_id: str, search_dirs: list[Path]) -> Path | None:
    norm = normalize_key(desktop_id)
    if not is_safe_desktop_id(norm):
        return None
    filename = f"{norm}.desktop"
    for base in search_dirs:
        candidate = base / "applications" / filename
        if candidate.is_file():
            return candidate
    return None


def parse_desktop_entry_summary(path: Path) -> tuple[str, str]:
    """Return (Name, Icon) from [Desktop Entry] section only."""
    name = ""
    icon = ""
    in_main = False
    try:
        text = path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return "", ""
    for line in text.splitlines():
        sec = SECTION_RE.match(line)
        if sec:
            in_main = sec.group(1).strip() == "Desktop Entry"
            continue
        if not in_main:
            continue
        if line.startswith("Name=") and not name:
            name = line[5:].strip()
        elif line.startswith("Icon=") and not icon:
            icon = line[5:].strip()
    return name, icon


def rewrite_desktop_entry(
    source_text: str,
    *,
    role: str,
    style: str,
    override_name: str,
    override_icon: str,
) -> str:
    """Rewrite Name/Icon inside [Desktop Entry] only, leaving [Desktop Action *] intact.

    Strips localized Name[...]= in [Desktop Entry] when override_name is set so
    non-English locales still display the active style's name. Preserves the
    original name inside Keywords= so launchers still match the original app name.
    """
    safe_name = sanitize_desktop_value(override_name)
    safe_icon = sanitize_desktop_value(override_icon)
    safe_role = sanitize_desktop_value(role)
    safe_style = sanitize_desktop_value(style)

    lines = source_text.splitlines()
    out: list[str] = []
    in_main = False
    seen_name = False
    seen_icon = False
    seen_keywords = False
    orig_name = ""

    def flush_main_additions() -> None:
        nonlocal seen_name, seen_icon, seen_keywords
        if safe_name and not seen_name:
            out.append(f"Name={safe_name}")
            seen_name = True
        if safe_icon and not seen_icon:
            out.append(f"Icon={safe_icon}")
            seen_icon = True
        if safe_name and orig_name and orig_name.lower() != safe_name.lower() and not seen_keywords:
            out.append(f"Keywords={sanitize_desktop_value(orig_name)};{safe_role};")
            seen_keywords = True
        out.append("X-Muda-Managed=true")
        out.append(f"X-Muda-Role={safe_role}")
        out.append(f"X-Muda-Style={safe_style}")

    for line in lines:
        sec = SECTION_RE.match(line)
        if sec:
            if in_main:
                flush_main_additions()
            in_main = sec.group(1).strip() == "Desktop Entry"
            out.append(line)
            continue

        if not in_main:
            out.append(line)
            continue

        # Drop previous muda markers if any
        if line.startswith(("X-Muda-Managed=", "X-Muda-Role=", "X-Muda-Style=")):
            continue

        if line.startswith("Name="):
            if not orig_name:
                orig_name = line[5:].strip()
            if safe_name:
                if not seen_name:
                    out.append(f"Name={safe_name}")
                    seen_name = True
                continue
            out.append(line)
            continue

        if safe_name and LOCALIZED_NAME_RE.match(line):
            continue

        if line.startswith("Icon="):
            if safe_icon:
                if not seen_icon:
                    out.append(f"Icon={safe_icon}")
                    seen_icon = True
                continue
            out.append(line)
            continue

        if line.startswith("Keywords="):
            seen_keywords = True
            existing = line[9:].strip()
            extra: list[str] = []
            if safe_name and orig_name and orig_name.lower() != safe_name.lower():
                extra.append(sanitize_desktop_value(orig_name))
            if safe_role:
                extra.append(safe_role)
            if extra:
                sep = "" if (not existing or existing.endswith(";")) else ";"
                out.append(f"Keywords={existing}{sep}{';'.join(extra)};")
            else:
                out.append(line)
            continue

        out.append(line)

    if in_main:
        flush_main_additions()

    return "\n".join(out) + "\n"


def generate_settings_desktop_entry(style: str, name: str, icon: str, exec_cmd: str) -> str:
    safe_name = sanitize_desktop_value(name) or "Settings"
    safe_icon = sanitize_desktop_value(icon) or "preferences-system"
    safe_style = sanitize_desktop_value(style)
    safe_exec = sanitize_desktop_value(exec_cmd) or "qs ipc call nexus open"
    return (
        "[Desktop Entry]\n"
        "Type=Application\n"
        f"Name={safe_name}\n"
        "Comment=Desktop and shell settings\n"
        f"Icon={safe_icon}\n"
        f"Exec={safe_exec}\n"
        "TryExec=qs\n"
        "Terminal=false\n"
        "Categories=Settings;System;\n"
        "StartupWMClass=muda-settings\n"
        "Keywords=settings;preferences;nexus;muda;control panel;\n"
        "X-Muda-Managed=true\n"
        "X-Muda-Role=settings\n"
        f"X-Muda-Style={safe_style}\n"
    )


def generate_own_desktop_entry(app_id: str, role: str, style: str, name: str, icon: str) -> str:
    # Written again at every start of a style, so the path follows an update of ours
    (path, *words), comment, more = OWN_APPS[app_id]
    command = re.sub(r'(["`$\\\\])', r"\\\1", str(path)).replace("%", "%%")
    files = " %F" if "MimeType=" in more else ""
    return (
        "[Desktop Entry]\n"
        "Type=Application\n"
        f"Name={sanitize_desktop_value(name) or app_id}\n"
        f"Comment={comment}\n"
        f"Icon={sanitize_desktop_value(icon)}\n"
        f'Exec={" ".join([chr(34) + command + chr(34), *words])}{files}\n'
        "TryExec=qs\n"
        "Terminal=false\n"
        f"StartupWMClass={app_id}\n"
        f"{more}"
        "X-Muda-Managed=true\n"
        f"X-Muda-Role={role}\n"
        f"X-Muda-Style={sanitize_desktop_value(style)}\n"
    )


def default_programs(app_ids: list[str]) -> str:
    """Our programs open their files while the style is on. This list is the last one asked:
    what the user chose in ~/.config/mimeapps.list or ~/.local/share/applications wins."""
    lines = [
        f"{kind}={app_id}.desktop"
        for app_id in app_ids
        if app_id in OWN_APPS
        for line in OWN_APPS[app_id][2].splitlines()
        if line.startswith("MimeType=")
        for kind in line[9:].split(";")
        if kind
    ]
    return "[Default Applications]\n" + "\n".join(lines) + "\n" if lines else ""


KITTY_THEMES = MODULE_ROOT.parent / "terminal" / "kitty" / "themes"


def write_konsole(stage_dir: Path, style: str, mode: str) -> None:
    """Colours, a profile and its place as default, all in our folder: a profile the user made
    the default in ~/.config/konsolerc wins. The colours are those of the kitty theme."""
    source = KITTY_THEMES / f"{style}-light.conf"
    if mode != "light" or not source.is_file():
        source = KITTY_THEMES / f"{style}.conf"
    if not source.is_file():
        return
    found = dict(re.findall(r"^(\w+)\s+#([0-9a-fA-F]{6})\s*$", source.read_text(encoding="utf-8"), re.M))
    if any(f"color{i}" not in found for i in range(16)) or not {"foreground", "background"} <= found.keys():
        return
    windows = style == "windows"
    parts = {"General": {"Description": "Muda", "Opacity": "1" if windows else "0.88"}}
    for name, key in (("Background", "background"), ("Foreground", "foreground"), *((f"Color{i}", f"color{i}") for i in range(8))):
        bright = f"color{int(name[5:]) + 8}" if name.startswith("Color") else key
        for part, colour in ((name, key), (f"{name}Intense", bright)):
            parts[part] = {"Color": ",".join(str(int(found[colour][i:i + 2], 16)) for i in (0, 2, 4))}
    folder = stage_dir / "konsole"
    folder.mkdir()
    atomic_write_text(folder / "Muda.colorscheme", "\n".join(
        f"[{part}]\n" + "".join(f"{k}={v}\n" for k, v in values.items()) for part, values in parts.items()))
    font = "Cascadia Mono" if windows else "JetBrainsMono Nerd Font"
    atomic_write_text(folder / "Muda.profile", (
        f"[Appearance]\nColorScheme=Muda\nFont={font},12,-1,5,400,0,0,0,0,0\n\n"
        f"[Cursor Options]\nCursorShape=1\n\n[General]\nName=Muda\nParent=FALLBACK/\nTerminalMargin={8 if windows else 10}\n"))
    config = stage_dir / "xdg-config"
    config.mkdir(exist_ok=True)
    atomic_write_text(config / "konsolerc", (
        "[Desktop Entry]\nDefaultProfile=Muda.profile\n\n[KonsoleWindow]\nShowMenuBarByDefault=false\n\n"
        "[MainWindow]\nToolBarsMovable=Disabled\n\n[TabBar]\nTabBarPosition=Top\n"))


def ensure_safe_owned_root(apps_root: Path, data_dir: Path) -> None:
    """Refuse to operate on symlinked or unsafe root paths."""
    resolved_data = data_dir.resolve()
    if resolved_data == Path("/") or resolved_data == Path("/usr"):
        raise ValueError(f"refusing unsafe data directory: {data_dir}")
    cur = data_dir
    for part in ("muda", "apps"):
        cur = cur / part
        if cur.is_symlink():
            raise ValueError(f"refusing to write through symlink: {cur}")


def apply_style(
    style: str,
    *,
    fallback: str | None = None,
    data_dir: Path | None = None,
    config_dir: Path | None = None,
    state_dir: Path | None = None,
    muda_config_dir: Path | None = None,
    muda_state_dir: Path | None = None,
    styles_dir: Path = DEFAULT_STYLES_DIR,
    configs_dir: Path = DEFAULT_CONFIGS_DIR,
    system_data_dirs_raw: str | None = None,
    extra_settings: dict[str, Any] | None = None,
    mode: str = "dark",
) -> dict[str, Any]:
    if mode not in ("dark", "light"):
        mode = "dark"
    if not is_safe_name(style):
        raise ValueError(f"invalid style name: {style!r}")
    if fallback is not None and fallback != "" and not is_safe_name(fallback):
        raise ValueError(f"invalid fallback style name: {fallback!r}")

    ddir = data_dir or default_data_dir()
    mcfg = muda_config_dir if muda_config_dir is not None else default_muda_config_dir(config_dir)
    mstate = muda_state_dir if muda_state_dir is not None else default_muda_state_dir(state_dir)
    apps_root = ddir / "muda" / "apps"
    ensure_safe_owned_root(apps_root, ddir)

    with state_lock(mstate):
        roles, found_any = load_effective_roles(
            style,
            fallback,
            styles_dir=styles_dir,
            muda_config_dir=mcfg,
            extra_settings=extra_settings,
        )

        # Style without any map -> undo cleanly, no error
        if not found_any:
            reset_unlocked(ddir, mstate)
            return {"active": "", "generated": 0, "skipped_no_map": True}

        search_dirs = system_data_dirs_list(system_data_dirs_raw, apps_root)
        profiles_dir = apps_root / "profiles"
        profiles_dir.mkdir(parents=True, exist_ok=True)
        (apps_root / MARKER_FILENAME).write_text("muda-apps\n", encoding="utf-8")

        # Build in a staging directory and swap atomically
        stage_dir = Path(tempfile.mkdtemp(prefix=f".stage-{style}-", dir=str(profiles_dir)))
        try:
            apps_out = stage_dir / "applications"
            apps_out.mkdir(parents=True, exist_ok=True)
            generated_ids: list[str] = []

            for role_key, spec in sorted(roles.items()):
                if spec.get("preserveOriginal"):
                    continue
                override_name = str(spec.get("name") or "").strip()
                override_icon = str(spec.get("icon") or "").strip()
                if not override_name and not override_icon:
                    continue

                if role_key == "settings":
                    helper_src = MODULE_ROOT / "open-settings.sh"
                    if helper_src.is_file():
                        bin_out = stage_dir / "bin"
                        bin_out.mkdir(parents=True, exist_ok=True)
                        helper_dst = bin_out / "open-settings"
                        shutil.copy2(helper_src, helper_dst)
                        os.chmod(helper_dst, 0o755)
                        exec_cmd = f'"{apps_root / "current" / "bin" / "open-settings"}"'
                    else:
                        exec_cmd = "qs ipc call nexus open"
                    settings_path = apps_out / "muda-settings.desktop"
                    atomic_write_text(
                        settings_path,
                        generate_settings_desktop_entry(style, override_name, override_icon, exec_cmd),
                    )
                    generated_ids.append("muda-settings")
                    # muda-settings owns the settings role; keep systemsettings under its own name
                    continue

                own_id = normalize_key(next(iter(spec.get("desktopIds", [])), ""))
                if own_app(own_id):
                    if own_id not in generated_ids:
                        atomic_write_text(
                            apps_out / f"{own_id}.desktop",
                            generate_own_desktop_entry(own_id, role_key, style, override_name, override_icon),
                        )
                        generated_ids.append(own_id)
                    continue

                # Only shadow the first installed desktopId for each role (avoid duplicate names like two Notepads)
                for did in spec.get("desktopIds", []):
                    norm_id = normalize_key(did)
                    if not norm_id or norm_id == "muda-settings" or not is_safe_desktop_id(norm_id):
                        continue
                    src_file = find_source_desktop_file(norm_id, search_dirs)
                    if src_file is None:
                        continue
                    src_text = src_file.read_text(encoding="utf-8", errors="replace")
                    rewritten = rewrite_desktop_entry(
                        src_text,
                        role=role_key,
                        style=style,
                        override_name=override_name,
                        override_icon=override_icon,
                    )
                    if norm_id == "org.kde.kcalc":
                        # Kvantum paints its own frame over KCalc's key colours; Breeze fills the whole key.
                        # Without Breeze, Qt ignores the option and takes the normal style.
                        rewritten = re.sub(r"(?m)^Exec=kcalc\b", "Exec=kcalc -style breeze", rewritten)
                    atomic_write_text(apps_out / f"{norm_id}.desktop", rewritten)
                    if norm_id not in generated_ids:
                        generated_ids.append(norm_id)
                    break

            for icon_name, picture in OWN_ICONS.items():
                if picture.is_file():
                    (stage_dir / "pixmaps").mkdir(exist_ok=True)
                    shutil.copy2(picture, stage_dir / "pixmaps" / f"{icon_name}.svg")

            # Expose private Windows icon/cursor and sound themes if present on this machine (never inside repo)
            is_windows_family = style == "windows" or fallback == "windows"
            private_icons_dir = ddir / "muda" / "private" / "windows-icons" / "icons"
            private_sounds_dir = ddir / "muda" / "private" / "windows-icons" / "sounds"
            has_private_assets = False
            if is_windows_family and private_icons_dir.is_dir():
                os.symlink(str(private_icons_dir), stage_dir / "icons")
                has_private_assets = True
            if is_windows_family and private_sounds_dir.is_dir():
                os.symlink(str(private_sounds_dir), stage_dir / "sounds")
                has_private_assets = True

            # Expose per-style app layout config overlays (read-only reference copy, never touching ~/.config/<app>rc)
            cfg_src = configs_dir / style
            if not cfg_src.is_dir() and fallback:
                cfg_src = configs_dir / fallback
            if cfg_src.is_dir():
                cfg_out = stage_dir / "xdg-config"
                cfg_out.mkdir(parents=True, exist_ok=True)
                for item in sorted(cfg_src.iterdir()):
                    if item.is_file() and not item.is_symlink():
                        shutil.copy2(item, cfg_out / item.name)
                # What differs between dark and light: more groups for the same files
                for item in sorted((configs_dir / f"{cfg_src.name}-{mode}").glob("*rc")):
                    with open(cfg_out / item.name, "a", encoding="utf-8") as out:
                        out.write("\n" + item.read_text(encoding="utf-8"))
                layouts = configs_dir.parent / "kxmlgui"
                if layouts.is_dir():
                    shutil.copytree(layouts, stage_dir / "kxmlgui5")
                editor_theme = configs_dir.parent / "editor" / f"{cfg_src.name}-{mode}.theme"
                if editor_theme.is_file():
                    themes_out = stage_dir / "org.kde.syntax-highlighting" / "themes"
                    themes_out.mkdir(parents=True)
                    shutil.copy2(editor_theme, themes_out / "muda.theme")

            # "default" changes nothing; a style of the user has the palette of its parent
            for name in (style, fallback or ""):
                if name in ("windows", "nothing"):
                    write_konsole(stage_dir, name, mode)
                    break

            if not generated_ids and not has_private_assets and not cfg_src.is_dir():
                shutil.rmtree(stage_dir, ignore_errors=True)
                reset_unlocked(ddir, mstate)
                return {"active": style, "generated": 0, "desktopIds": [], "untouched": True}

            defaults = default_programs(generated_ids)
            if defaults:
                atomic_write_text(apps_out / "mimeapps.list", defaults)

            # Update MIME/desktop cache inside our staging dir if available (optional)
            if shutil.which("update-desktop-database") and generated_ids:
                subprocess.run(
                    ["update-desktop-database", str(apps_out)],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    timeout=5,
                    check=False,
                )

            target_dir = profiles_dir / style
            backup_old = None
            if target_dir.exists() or target_dir.is_symlink():
                backup_old = profiles_dir / f".old-{style}-{os.getpid()}"
                if backup_old.exists():
                    shutil.rmtree(backup_old)
                os.replace(target_dir, backup_old)

            os.replace(stage_dir, target_dir)
            atomic_symlink(f"profiles/{style}", apps_root / "current")

            # Touch directory mtime so QFileSystemWatcher / Quickshell DesktopEntries notices live
            os.utime(apps_root, None)
            os.utime(target_dir / "applications", None)

            if backup_old and backup_old.exists():
                shutil.rmtree(backup_old, ignore_errors=True)
        except BaseException:
            shutil.rmtree(stage_dir, ignore_errors=True)
            raise

        state_payload = {
            "format": 1,
            "active": style,
            "fallback": fallback or "",
            "current": str(apps_root / "current"),
            "generated": generated_ids,
            "mode": mode,
            "settings": extra_settings or {},
        }
        atomic_write_text(
            mstate / STATE_FILENAME,
            json.dumps(state_payload, indent=2, ensure_ascii=False) + "\n",
        )
        return {
            "active": style,
            "fallback": fallback or "",
            "current": str(apps_root / "current"),
            "generated": len(generated_ids),
            "desktopIds": generated_ids,
        }


def reset_unlocked(data_dir: Path, muda_state_dir: Path) -> dict[str, Any]:
    apps_root = data_dir / "muda" / "apps"
    ensure_safe_owned_root(apps_root, data_dir)

    removed = False
    if apps_root.exists():
        # Safety check: only delete managed contents inside our owned apps_root
        current_link = apps_root / "current"
        if current_link.is_symlink() or current_link.exists():
            current_link.unlink()
            removed = True
        profiles_dir = apps_root / "profiles"
        if profiles_dir.is_dir() and not profiles_dir.is_symlink():
            shutil.rmtree(profiles_dir)
            removed = True
        marker = apps_root / MARKER_FILENAME
        if marker.is_file() and not marker.is_symlink():
            marker.unlink()
        try:
            apps_root.rmdir()
        except OSError:
            pass

    state_file = muda_state_dir / STATE_FILENAME
    if state_file.is_file() and not state_file.is_symlink():
        state_file.unlink()
        removed = True

    return {"active": "", "removed": removed}


def refresh_style() -> dict[str, Any]:
    """Once more with what was applied last, after the user picked another program."""
    state = read_json(default_muda_state_dir() / STATE_FILENAME) or {}
    if not state.get("active"):
        return {"active": "", "generated": 0}
    return apply_style(state["active"], fallback=state.get("fallback") or None, mode=str(state.get("mode") or "dark"),
                       extra_settings=state.get("settings") if isinstance(state.get("settings"), dict) else None)


def reset_style(
    data_dir: Path | None = None,
    state_dir: Path | None = None,
    muda_state_dir: Path | None = None,
) -> dict[str, Any]:
    ddir = data_dir or default_data_dir()
    mstate = muda_state_dir if muda_state_dir is not None else default_muda_state_dir(state_dir)
    with state_lock(mstate):
        return reset_unlocked(ddir, mstate)


def resolve_identity(
    app_id: str,
    *,
    style: str,
    fallback: str | None = None,
    styles_dir: Path = DEFAULT_STYLES_DIR,
    config_dir: Path | None = None,
    data_dir: Path | None = None,
    system_data_dirs_raw: str | None = None,
    extra_settings: dict[str, Any] | None = None,
) -> dict[str, Any]:
    """Resolve app identity using the exact same matching order as services.apps.identity()."""
    roles, _ = load_effective_roles(
        style,
        fallback,
        styles_dir=styles_dir,
        config_dir=config_dir,
        extra_settings=extra_settings,
    )
    ddir = data_dir or default_data_dir()
    search_dirs = system_data_dirs_list(system_data_dirs_raw, ddir / "muda" / "apps")

    raw = str(app_id or "").strip()
    norm = normalize_key(raw)

    src_desktop = find_source_desktop_file(norm, search_dirs) if norm else None
    orig_name, orig_icon = parse_desktop_entry_summary(src_desktop) if src_desktop else (raw, "")
    if not orig_name:
        orig_name = raw

    by_desktop: dict[str, str] = {}
    by_wm: dict[str, str] = {}
    by_role: dict[str, str] = {}
    for rk, spec in roles.items():
        by_role[normalize_key(rk)] = rk
        for did in spec.get("desktopIds", []):
            k = normalize_key(did)
            if k:
                by_desktop[k] = rk
        for wc in spec.get("wmClasses", []):
            k = normalize_key(wc)
            if k:
                by_wm[k] = rk

    role_key = by_desktop.get(norm) or by_wm.get(norm) or by_role.get(norm) or ""
    if role_key and role_key in roles:
        spec = roles[role_key]
        if not is_primary_match(role_key, spec, norm, search_dirs):
            return {
                "role": "",
                "name": orig_name,
                "icon": orig_icon,
                "overridden": False,
            }
        if not spec.get("preserveOriginal"):
            next_name = str(spec.get("name") or "").strip() or orig_name
            next_icon = str(spec.get("icon") or "").strip() or orig_icon
            overridden = (next_name != orig_name) or (next_icon != orig_icon)
            return {
                "role": role_key,
                "name": next_name,
                "icon": next_icon,
                "overridden": overridden,
            }
        return {
            "role": role_key,
            "name": orig_name,
            "icon": orig_icon,
            "overridden": False,
        }

    return {
        "role": "",
        "name": orig_name,
        "icon": orig_icon,
        "overridden": False,
    }


def list_roles(
    style: str,
    *,
    fallback: str | None = None,
    styles_dir: Path = DEFAULT_STYLES_DIR,
    config_dir: Path | None = None,
    data_dir: Path | None = None,
    system_data_dirs_raw: str | None = None,
) -> list[dict[str, Any]]:
    roles, _ = load_effective_roles(style, fallback, styles_dir=styles_dir, config_dir=config_dir)
    ddir = data_dir or default_data_dir()
    search_dirs = system_data_dirs_list(system_data_dirs_raw, ddir / "muda" / "apps")
    rows: list[dict[str, Any]] = []
    for rk, spec in roles.items():
        installed_id = ""
        orig_name = ""
        orig_icon = ""
        for did in spec.get("desktopIds", []):
            src = find_source_desktop_file(did, search_dirs)
            if src is not None:
                installed_id = normalize_key(did)
                orig_name, orig_icon = parse_desktop_entry_summary(src)
                break
        if rk == "settings" and not installed_id:
            installed_id = "muda-settings"
            orig_name = "Nexus"
            orig_icon = "preferences-system"
        over_name = "" if spec.get("preserveOriginal") else str(spec.get("name") or "").strip()
        over_icon = "" if spec.get("preserveOriginal") else str(spec.get("icon") or "").strip()
        rows.append(
            {
                "role": rk,
                "installedDesktopId": installed_id,
                "originalName": orig_name,
                "name": over_name or orig_name,
                "icon": over_icon or orig_icon,
                "preserveOriginal": bool(spec.get("preserveOriginal")),
                "overridden": bool((over_name and over_name != orig_name) or (over_icon and over_icon != orig_icon)),
            }
        )
    return rows


def format_env_xdg_data_dirs(data_dir: Path | None = None) -> str:
    ddir = data_dir or default_data_dir()
    current = str(ddir / "muda" / "apps" / "current")
    existing = [p for p in os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":") if p and p != current]
    return ":".join([current] + existing)


def handle_module_hook(action: str) -> int:
    """docs/MODULES.md hook protocol: reads one JSON document from stdin."""
    raw = sys.stdin.read().strip()
    payload: dict[str, Any] = {}
    if raw:
        try:
            parsed = json.loads(raw)
            if isinstance(parsed, dict):
                payload = parsed
        except json.JSONDecodeError as exc:
            print(f"invalid hook JSON on stdin: {exc}", file=sys.stderr)
            return 1

    # docs/MODULES.md engine passes configDir=~/.config/muda and stateDir=~/.local/state/muda directly
    mcfg = Path(payload["configDir"]) if payload.get("configDir") else default_muda_config_dir()
    mstate = Path(payload["stateDir"]) if payload.get("stateDir") else default_muda_state_dir()
    d_dir = default_data_dir()

    if action == "hook-check":
        for p in sorted(DEFAULT_STYLES_DIR.glob("*.json")):  # those that are there: a style can be taken away
            data = read_json(p)
            if not data or data.get("format") != 1 or not isinstance(data.get("roles"), dict):
                print(f"invalid style map: {p}", file=sys.stderr)
                return 1
        return 0

    if action == "hook-undo":
        reset_style(data_dir=d_dir, muda_state_dir=mstate)
        return 0

    if action == "hook-apply":
        profile = str(payload.get("profile") or "default").strip() or "default"
        fallback = str(payload.get("fallback") or "").strip() or None
        settings = payload.get("settings") if isinstance(payload.get("settings"), dict) else None
        apply_style(
            profile,
            fallback=fallback,
            data_dir=d_dir,
            muda_config_dir=mcfg,
            muda_state_dir=mstate,
            extra_settings=settings,
            mode=str(payload.get("mode") or "dark"),
        )
        return 0

    return 2


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(description="muda per-style app identity and desktop-entry switcher")
    sub = p.add_subparsers(dest="cmd", required=True)

    pa = sub.add_parser("apply", help="generate desktop entries for a style and switch current link")
    pa.add_argument("style", help="style name (e.g. windows, nothing, default)")
    pa.add_argument("--fallback", default="", help="parent style name for inheritance")
    pa.add_argument("--mode", default="dark", choices=("dark", "light"), help="color mode")
    pa.add_argument("--data-dir", type=Path, default=None)
    pa.add_argument("--config-dir", type=Path, default=None)
    pa.add_argument("--state-dir", type=Path, default=None)
    pa.add_argument("--system-data-dirs", default=None)
    pa.add_argument("--json", action="store_true")

    for name in ("reset", "undo"):
        pr = sub.add_parser(name, help="remove generated desktop entries and current link")
        pr.add_argument("--data-dir", type=Path, default=None)
        pr.add_argument("--state-dir", type=Path, default=None)
        pr.add_argument("--json", action="store_true")

    pres = sub.add_parser("resolve", help="resolve an appId/wmClass/role under a style")
    pres.add_argument("app_id")
    pres.add_argument("--style", required=True)
    pres.add_argument("--fallback", default="")
    pres.add_argument("--data-dir", type=Path, default=None)
    pres.add_argument("--config-dir", type=Path, default=None)
    pres.add_argument("--system-data-dirs", default=None)
    pres.add_argument("--json", action="store_true")

    pl = sub.add_parser("list", help="list all roles and their resolved names/icons")
    pl.add_argument("--style", default="windows")
    pl.add_argument("--fallback", default="")
    pl.add_argument("--data-dir", type=Path, default=None)
    pl.add_argument("--config-dir", type=Path, default=None)
    pl.add_argument("--system-data-dirs", default=None)
    pl.add_argument("--json", action="store_true")

    sub.add_parser("refresh", help="apply the active style once more")

    pe = sub.add_parser("env", help="print XDG_DATA_DIRS with muda apps current link first")
    pe.add_argument("--data-dir", type=Path, default=None)

    ps = sub.add_parser("status", help="show currently active apps style state")
    ps.add_argument("--data-dir", type=Path, default=None)
    ps.add_argument("--state-dir", type=Path, default=None)
    ps.add_argument("--json", action="store_true")

    for hook in ("hook-apply", "hook-undo", "hook-check"):
        sub.add_parser(hook, help=f"docs/MODULES.md {hook} entrypoint")

    return p


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)

    try:
        if args.cmd in ("hook-apply", "hook-undo", "hook-check"):
            return handle_module_hook(args.cmd)

        if args.cmd == "refresh":
            refresh_style()
            return 0

        if args.cmd == "apply":
            res = apply_style(
                args.style,
                fallback=args.fallback or None,
                data_dir=args.data_dir,
                config_dir=args.config_dir,
                state_dir=args.state_dir,
                system_data_dirs_raw=args.system_data_dirs,
                mode=args.mode,
            )
            if args.json:
                print(json.dumps(res, indent=2, ensure_ascii=False))
            else:
                print(f"apps: applied style={res.get('active') or 'none'} generated={res.get('generated', 0)}")
            return 0

        if args.cmd in ("reset", "undo"):
            res = reset_style(data_dir=args.data_dir, state_dir=args.state_dir)
            if args.json:
                print(json.dumps(res, indent=2, ensure_ascii=False))
            else:
                print("apps: reset complete")
            return 0

        if args.cmd == "resolve":
            res = resolve_identity(
                args.app_id,
                style=args.style,
                fallback=args.fallback or None,
                config_dir=args.config_dir,
                data_dir=args.data_dir,
                system_data_dirs_raw=args.system_data_dirs,
            )
            if args.json:
                print(json.dumps(res, indent=2, ensure_ascii=False))
            else:
                print(f"role={res['role'] or '-'} name={res['name']} icon={res['icon'] or '-'} overridden={res['overridden']}")
            return 0

        if args.cmd == "list":
            rows = list_roles(
                args.style,
                fallback=args.fallback or None,
                config_dir=args.config_dir,
                data_dir=args.data_dir,
                system_data_dirs_raw=args.system_data_dirs,
            )
            if args.json:
                print(json.dumps(rows, indent=2, ensure_ascii=False))
            else:
                for r in rows:
                    print(f"{r['role']:14s} | {r['installedDesktopId'] or '-':28s} | {r['name'] or '-':20s} | {r['icon'] or '-'}")
            return 0

        if args.cmd == "env":
            print(format_env_xdg_data_dirs(args.data_dir))
            return 0

        if args.cmd == "status":
            ddir = args.data_dir or default_data_dir()
            sdir = args.state_dir or default_state_dir()
            state = read_json(sdir / "muda" / STATE_FILENAME) or {"active": "", "generated": []}
            cur_link = ddir / "muda" / "apps" / "current"
            state["linkExists"] = cur_link.is_symlink()
            state["linkTarget"] = os.readlink(cur_link) if cur_link.is_symlink() else ""
            if args.json:
                print(json.dumps(state, indent=2, ensure_ascii=False))
            else:
                print(f"active={state.get('active') or 'none'} link={state['linkTarget'] or '-'} generated={len(state.get('generated', []))}")
            return 0
    except Exception as exc:
        print(f"apps: error: {exc}", file=sys.stderr)
        return 1

    return 0


if __name__ == "__main__":
    sys.exit(main())
