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
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import hooks  # noqa: E402

SAFE_DESKTOP_ID_RE = re.compile(r"^[a-zA-Z0-9._-]+$")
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


def is_safe_desktop_id(desktop_id: Any) -> bool:
    if not isinstance(desktop_id, str) or not desktop_id:
        return False
    if ".." in desktop_id or "/" in desktop_id or "\\" in desktop_id:
        return False
    return bool(SAFE_DESKTOP_ID_RE.match(desktop_id))


def normalize_key(app_id: Any) -> str:
    s = str(app_id or "").strip().lower()
    if s.endswith(".desktop"):
        s = s[:-8]
    return s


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
    style: str, fallback: str | None, styles_dir: Path, muda_config: Path, extra_settings: dict[str, Any] | None
) -> tuple[dict[str, dict[str, Any]], bool]:
    """What each role is called, of the style, its parent and the user; and whether there was any list"""
    styles: list[str] = []
    if fallback and hooks.is_safe_name(fallback):
        styles.append(fallback)
    if hooks.is_safe_name(style) and style not in styles:
        styles.append(style)

    merged: dict[str, dict[str, Any]] = {}
    found_any = False

    for st in styles:
        data = hooks.read_json(styles_dir / f"{st}.json")
        if data is not None:
            found_any = True
            merge_overlay(merged, data)

    user_apps_dir = muda_config / "modules" / "apps"
    for st in styles:
        udata = hooks.read_json(user_apps_dir / "styles" / f"{st}.json")
        if udata is not None:
            found_any = True
            merge_overlay(merged, udata)

    put_chosen_first(merged, hooks.read_json(user_apps_dir / "choice.json"))

    # Optional user settings.json for direct CLI runs outside ModuleManager
    usettings = hooks.read_json(user_apps_dir / "settings.json")
    if usettings:
        merge_flat_settings(merged, usettings)
    if extra_settings:
        merge_flat_settings(merged, extra_settings)

    return merged, found_any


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
    safe_name = hooks.desktop_value(override_name)
    safe_icon = hooks.desktop_value(override_icon)
    safe_role = hooks.desktop_value(role)
    safe_style = hooks.desktop_value(style)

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
            out.append(f"Keywords={hooks.desktop_value(orig_name)};{safe_role};")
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
                extra.append(hooks.desktop_value(orig_name))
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
    safe_name = hooks.desktop_value(name) or "Settings"
    safe_icon = hooks.desktop_value(icon) or "preferences-system"
    safe_style = hooks.desktop_value(style)
    safe_exec = hooks.desktop_value(exec_cmd) or "qs ipc call nexus open"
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
        f"Name={hooks.desktop_value(name) or app_id}\n"
        f"Comment={comment}\n"
        f"Icon={hooks.desktop_value(icon)}\n"
        f'Exec={" ".join([chr(34) + command + chr(34), *words])}{files}\n'
        "TryExec=qs\n"
        "Terminal=false\n"
        f"StartupWMClass={app_id}\n"
        f"{more}"
        "X-Muda-Managed=true\n"
        f"X-Muda-Role={role}\n"
        f"X-Muda-Style={hooks.desktop_value(style)}\n"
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


def lay(path: Path, text: str) -> None:
    """Into the stage only, which takes its place as a whole"""
    path.write_text(text, encoding="utf-8")


def picture_folders(theme: Path, name: str) -> set[str]:
    """Where a theme keeps the picture of a program: each size it has, and always the one for every size."""
    found = {str(p.parent.relative_to(theme)) for kind in ("apps", "preferences") for p in theme.glob(f"{kind}/*/{name}.svg")}
    return found | {"apps/scalable"}


def lay_pictures(styles_dir: Path, style: str, icons_out: Path, search_dirs: list[Path]) -> bool:
    """The pictures of styles/STYLE.json, "pictures": they lie over the free sets it names, for every program that asks
    for an icon by its name. A picture is a file of styles/pictures or a path inside the set."""
    pictures = (hooks.read_json(styles_dir / f"{style}.json") or {}).get("pictures")
    if not pictures:
        return False
    for set_name in pictures["sets"]:
        theme = next((d / "icons" / set_name for d in search_dirs if (d / "icons" / set_name / "index.theme").is_file()), None)
        if theme is None or (icons_out / set_name).is_symlink():  # a link leads into the private pictures of the user
            continue
        for name, picture in pictures["names"].items():
            source = next((p for p in (styles_dir / "pictures" / picture, theme / picture) if p.is_file()), None)
            if source is None:
                continue
            for folder in picture_folders(theme, name):
                out = icons_out / set_name / folder / f"{name}.svg"
                out.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(source, out)
    return True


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
    lay(folder / "Muda.colorscheme", "\n".join(
        f"[{part}]\n" + "".join(f"{k}={v}\n" for k, v in values.items()) for part, values in parts.items()))
    font = "Cascadia Mono" if windows else "JetBrainsMono Nerd Font"
    lay(folder / "Muda.profile", (
        f"[Appearance]\nColorScheme=Muda\nFont={font},12,-1,5,400,0,0,0,0,0\n\n"
        f"[Cursor Options]\nCursorShape=1\n\n[General]\nName=Muda\nParent=FALLBACK/\nTerminalMargin={8 if windows else 10}\n"))
    config = stage_dir / "xdg-config"
    config.mkdir(exist_ok=True)
    lay(config / "konsolerc", (
        "[Desktop Entry]\nDefaultProfile=Muda.profile\n\n[KonsoleWindow]\nShowMenuBarByDefault=false\n\n"
        "[MainWindow]\nToolBarsMovable=Disabled\n\n[TabBar]\nTabBarPosition=Top\n"))


def apply_style(
    style: str,
    *,
    fallback: str | None = None,
    data_dir: Path | None = None,
    muda_config: Path | None = None,
    muda_state: Path | None = None,
    styles_dir: Path = DEFAULT_STYLES_DIR,
    configs_dir: Path = DEFAULT_CONFIGS_DIR,
    system_data_dirs_raw: str | None = None,
    extra_settings: dict[str, Any] | None = None,
    mode: str = "dark",
) -> dict[str, Any]:
    if mode not in ("dark", "light"):
        mode = "dark"
    if not hooks.is_safe_name(style):
        raise ValueError(f"invalid style name: {style!r}")
    if fallback is not None and fallback != "" and not hooks.is_safe_name(fallback):
        raise ValueError(f"invalid fallback style name: {fallback!r}")

    ddir = data_dir or hooks.xdg("DATA")
    mstate = muda_state or hooks.state_dir()
    apps_root = ddir / "muda" / "apps"
    hooks.owned(ddir, "muda", "apps")

    with hooks.locked(mstate / LOCK_FILENAME):
        roles, found_any = load_effective_roles(style, fallback, styles_dir, muda_config or hooks.config_dir(), extra_settings)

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
                    lay(
                        settings_path,
                        generate_settings_desktop_entry(style, override_name, override_icon, exec_cmd),
                    )
                    generated_ids.append("muda-settings")
                    # muda-settings owns the settings role; keep systemsettings under its own name
                    continue

                own_id = normalize_key(next(iter(spec.get("desktopIds", [])), ""))
                if own_app(own_id):
                    if own_id not in generated_ids:
                        lay(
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
                    lay(apps_out / f"{norm_id}.desktop", rewritten)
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
                (stage_dir / "icons").mkdir()
                for theme in sorted(private_icons_dir.iterdir()):
                    os.symlink(theme, stage_dir / "icons" / theme.name)
                has_private_assets = True
            for name in (style, fallback or ""):
                if hooks.is_safe_name(name) and lay_pictures(styles_dir, name, stage_dir / "icons", search_dirs):
                    break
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
                lay(apps_out / "mimeapps.list", defaults)

            if shutil.which("update-desktop-database") and generated_ids:
                with contextlib.suppress(OSError, subprocess.SubprocessError):
                    subprocess.run(["update-desktop-database", str(apps_out)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=5, check=False)

            target_dir = profiles_dir / style
            backup_old = None
            if target_dir.exists() or target_dir.is_symlink():
                backup_old = profiles_dir / f".old-{style}-{os.getpid()}"
                if backup_old.exists():
                    shutil.rmtree(backup_old)
                os.replace(target_dir, backup_old)

            os.replace(stage_dir, target_dir)
            hooks.link(f"profiles/{style}", apps_root / "current")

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
        hooks.write(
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


def reset_unlocked(data_dir: Path, muda_state: Path) -> dict[str, Any]:
    apps_root = data_dir / "muda" / "apps"
    hooks.owned(data_dir, "muda", "apps")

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
        with contextlib.suppress(OSError):
            apps_root.rmdir()

    state_file = muda_state / STATE_FILENAME
    if state_file.is_file() and not state_file.is_symlink():
        state_file.unlink()
        removed = True

    return {"active": "", "removed": removed}


def refresh_style() -> dict[str, Any]:
    """Once more with what was applied last, after the user picked another program."""
    state = hooks.read_json(hooks.state_dir() / STATE_FILENAME) or {}
    if not state.get("active"):
        return {"active": "", "generated": 0}
    return apply_style(state["active"], fallback=state.get("fallback") or None, mode=str(state.get("mode") or "dark"),
                       extra_settings=state.get("settings") if isinstance(state.get("settings"), dict) else None)


def reset_style(data_dir: Path | None = None, muda_state: Path | None = None) -> dict[str, Any]:
    folder = muda_state or hooks.state_dir()
    with hooks.locked(folder / LOCK_FILENAME):
        return reset_unlocked(data_dir or hooks.xdg("DATA"), folder)


def hook_check(_asked: dict[str, Any]) -> None:
    for path in DEFAULT_STYLES_DIR.glob("*.json"):
        data = hooks.read_json(path) or {}
        if data.get("format") != 1 or not isinstance(data.get("roles"), dict):
            raise ValueError(f"invalid style map: {path.name}")


def hook_undo(asked: dict[str, Any]) -> None:
    reset_style(muda_state=hooks.state_dir(asked))


def hook_apply(asked: dict[str, Any]) -> None:
    apply_style(
        str(asked.get("profile") or "default").strip() or "default",
        fallback=str(asked.get("fallback") or "").strip() or None,
        muda_config=hooks.config_dir(asked),
        muda_state=hooks.state_dir(asked),
        extra_settings=hooks.settings_of(asked),
        mode=str(asked.get("mode") or "dark"),
    )


def by_hand(words: list[str]) -> None:
    """`refresh` for Settings > Default apps; `apply STYLE` and `reset` for the tests, which print what was done"""
    parser = argparse.ArgumentParser(description="Names and pictures of programs for a style")
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("refresh")
    apply, reset = commands.add_parser("apply"), commands.add_parser("reset")
    apply.add_argument("style")
    apply.add_argument("--mode", choices=("dark", "light"), default="dark")
    apply.add_argument("--config-dir", dest="muda_config", type=lambda given: Path(given) / "muda")
    apply.add_argument("--system-data-dirs", dest="system_data_dirs_raw")
    for each in (apply, reset):
        each.add_argument("--data-dir", type=Path)
        each.add_argument("--state-dir", dest="muda_state", type=lambda given: Path(given) / "muda")
    asked = vars(parser.parse_args(words))
    try:
        print(json.dumps({"apply": apply_style, "reset": reset_style, "refresh": refresh_style}[asked.pop("command")](**asked)))
    except (OSError, ValueError) as error:
        raise SystemExit(f"apps: {error}") from None


if __name__ == "__main__":
    if sys.argv[1:2] and sys.argv[1].startswith("hook-"):
        hooks.run("apps", **{"hook-apply": hook_apply, "hook-undo": hook_undo, "hook-check": hook_check})
    else:
        by_hand(sys.argv[1:])
