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

LOCALIZED_NAME_RE = re.compile(r"^\s*Name\[[^\]]+\]\s*=")
SECTION_RE = re.compile(r"^\s*\[(.+)\]\s*$")

MODULE_ROOT = Path(__file__).resolve().parent
DEFAULT_STYLES_DIR = MODULE_ROOT / "styles"
DEFAULT_CONFIGS_DIR = MODULE_ROOT / "configs"
# The optional module beside this one; without it the role goes to the next program in the list
TASK_MANAGER = MODULE_ROOT.parent / "task-manager" / "open"
SERVICES = MODULE_ROOT.parent / "services" / "open"
TRAFFIC = MODULE_ROOT.parent / "traffic" / "open"
STORE = MODULE_ROOT.parent / "store" / "open"
# Pictures of our own programs that no icon theme has: name -> file. The folder pixmaps is searched after the themes
OWN_ICONS = {
    "muda-store": MODULE_ROOT.parent / "store" / "windows" / "icons" / "store.svg",
    "muda-traffic": MODULE_ROOT.parent / "traffic" / "windows" / "icons" / "traffic.svg",
}
TWIN = MODULE_ROOT.parent / "twins" / "open"
GRAPHICS = MODULE_ROOT.parent / "graphics" / "graphics.py"
NUMBERS = MODULE_ROOT.parent / "games" / "numbers.py"
# Our own programs: id -> (command, comment, more lines of the desktop entry)
OWN_APPS = {
    "muda-task-manager": ((TASK_MANAGER,), "Processes, performance, startup apps and services",
                          "Categories=System;Monitor;\nKeywords=task;process;monitor;cpu;memory;performance;taskmgr;\n"),
    "muda-services": ((SERVICES,), "What runs on this computer and which ports are open",
                      "Categories=System;Monitor;\nKeywords=services;ports;systemd;daemon;server;log;network;services.msc;\n"),
    "muda-traffic": ((TRAFFIC,), "Outbound network connections, background activity and telemetry",
                     "Categories=System;Monitor;Network;\nKeywords=traffic;network;telemetry;connections;privacy;outbound;monitor;\n"),
    "muda-store": ((STORE,), "Find, install, update and remove programs",
                   "Categories=System;PackageManager;\nKeywords=store;shop;install;uninstall;download;programs;apps;software;updates;\n"),
    "muda-calculator": ((TWIN, "calculator"), "Standard, scientific and programmer calculator, dates and units",
                        "Categories=Utility;Calculator;\nKeywords=calc;math;converter;\n"),
    "muda-notepad": ((TWIN, "notepad"), "Write and change plain text",
                     "Categories=Utility;TextEditor;\nKeywords=text;editor;notes;\nMimeType=text/plain;\n"),
}


SETTINGS = ("Desktop and shell settings", "Categories=Settings;System;\nKeywords=settings;preferences;nexus;muda;control panel;\n")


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
    return isinstance(desktop_id, str) and ".." not in desktop_id and re.fullmatch(r"[a-zA-Z0-9._-]+", desktop_id) is not None


def normalize_key(app_id: Any) -> str:
    return str(app_id or "").strip().lower().removesuffix(".desktop")


def system_data_dirs_list(raw: str | None, ours: Path) -> list[Path]:
    """Each folder once, never what we made ourselves"""
    given = raw if raw is not None else os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share")
    found: dict[Path, Path] = {}
    for part in filter(None, map(str.strip, given.split(":"))):
        found.setdefault(Path(part).resolve(), Path(part))
    return [folder for real, folder in found.items() if not real.is_relative_to(ours.resolve())]


NO_ROLE: dict[str, Any] = {"name": "", "icon": "", "desktopIds": [], "preserveOriginal": False}


def merge_overlay(merged: dict[str, dict[str, Any]], data: dict[str, Any]) -> None:
    if data.get("format") != 1 or not isinstance(data.get("roles"), dict):
        return
    for role_key, src in data["roles"].items():
        if isinstance(src, dict):
            said = {key: src[key] for key, usual in NO_ROLE.items() if type(src.get(key)) is type(usual)}
            if "desktopIds" in said:
                said["desktopIds"] = [x for x in said["desktopIds"] if isinstance(x, str) and x.strip()]
            merged[role_key] = merged.get(role_key, NO_ROLE) | said


def with_first(app_id: str, ids: list[str]) -> list[str]:
    return [app_id, *(each for each in ids if normalize_key(each) != normalize_key(app_id))]


def merge_flat_settings(merged: dict[str, dict[str, Any]], settings: dict[str, Any] | None) -> None:
    """Apply flat key/value overrides from docs/MODULES.md settings."""
    if not isinstance(settings, dict):
        return
    for key, raw_val in settings.items():
        m = SETTING_KEY_RE.match(str(key))
        val = raw_val.strip() if isinstance(raw_val, str) else ""
        if not m or not val:
            continue
        cur = merged.setdefault(m[1].replace("_", "-"), dict(NO_ROLE))
        if m[2] != "app":
            cur |= {m[2]: val, "preserveOriginal": False}
        elif is_safe_desktop_id(normalize_key(val)):
            cur["desktopIds"] = with_first(normalize_key(val), cur["desktopIds"])


def put_chosen_first(merged: dict[str, dict[str, Any]], choice: dict[str, Any] | None) -> None:
    """The program picked in Settings > Default apps (choice.json, written by nexus/apps.py)
    is the one that gets the role's name and icon."""
    if not choice or choice.get("format") != 1 or not isinstance(choice.get("roles"), dict):
        return
    for role_key, picked in choice["roles"].items():
        app = picked.get("app") if isinstance(picked, dict) else None
        if role_key in merged and is_safe_desktop_id(app):
            merged[role_key]["desktopIds"] = with_first(app, merged[role_key]["desktopIds"])


def load_effective_roles(
    styles: list[str], styles_dir: Path, muda_config: Path, extra_settings: dict[str, Any] | None
) -> tuple[dict[str, dict[str, Any]], bool]:
    """What each role is called, of the style, its parent and the user; and whether there was any list"""
    merged: dict[str, dict[str, Any]] = {}
    user_apps_dir = muda_config / "modules" / "apps"
    maps = [data for folder in (styles_dir, user_apps_dir / "styles") for name in reversed(styles)
            if (data := hooks.read_json(folder / f"{name}.json")) is not None]
    for data in maps:
        merge_overlay(merged, data)
    if maps:
        merged.setdefault("traffic", {"name": "Network Traffic", "icon": "preferences-system-network", "desktopIds": ["muda-traffic"], "preserveOriginal": False})
    put_chosen_first(merged, hooks.read_json(user_apps_dir / "choice.json"))
    for settings in (hooks.read_json(user_apps_dir / "settings.json"), extra_settings):
        merge_flat_settings(merged, settings)
    return merged, bool(maps)


def find_source_desktop_file(desktop_id: str, search_dirs: list[Path]) -> Path | None:
    places = (base / "applications" / f"{desktop_id}.desktop" for base in search_dirs)
    return next((path for path in places if path.is_file()), None) if is_safe_desktop_id(desktop_id) else None


def marks(role: str, style: str) -> list[str]:
    return ["X-Muda-Managed=true", f"X-Muda-Role={hooks.desktop_value(role)}", f"X-Muda-Style={hooks.desktop_value(style)}"]


def rewrite_desktop_entry(source_text: str, *, role: str, style: str, override_name: str, override_icon: str) -> str:
    """The program under the name and icon of the style, its actions as they were.

    The name in other languages goes, or they would still show the old one; the old one stays in Keywords, so that it is found by it.
    """
    lines = source_text.splitlines()
    sections = [(n, found[1].strip()) for n, line in enumerate(lines) if (found := SECTION_RE.match(line))]
    start = next((n + 1 for n, title in sections if title == "Desktop Entry"), None)
    if start is None:
        return source_text
    end = next((n for n, _ in sections if n >= start), len(lines))
    name, icon = hooks.desktop_value(override_name), hooks.desktop_value(override_icon)
    entry = [line for line in lines[start:end] if not line.startswith("X-Muda-") and not (name and LOCALIZED_NAME_RE.match(line))]

    def said(key: str) -> str | None:
        return next((line.partition("=")[2].strip() for line in entry if line.startswith(f"{key}=")), None)

    def put(key: str, value: str) -> None:
        had = [n for n, line in enumerate(entry) if line.startswith(f"{key}=")]
        for n in reversed(had[1:]):
            del entry[n]
        here = had[0] if had else len(entry)
        entry[here:here + 1] = [f"{key}={value}"]

    former, keywords = hooks.desktop_value(said("Name")), said("Keywords")
    renamed = [former] if name and former and former.lower() != name.lower() else []
    if name:
        put("Name", name)
    if icon:
        put("Icon", icon)
    if renamed or keywords is not None:
        put("Keywords", "".join(f"{word};" for word in ((keywords or "").rstrip(";"), *renamed, hooks.desktop_value(role)) if word))
    return "\n".join([*lines[:start], *entry, *marks(role, style), *lines[end:]]) + "\n"


def own_desktop_entry(app_id: str, role: str, style: str, name: str, icon: str, command: tuple[Path | str, ...], comment: str, more: str) -> str:
    # Written again at every start of a style, so the path follows an update of ours
    path, *words = command
    files = ["%F"] if "MimeType=" in more else []
    return "\n".join((
        "[Desktop Entry]",
        "Type=Application",
        f"Name={hooks.desktop_value(name) or app_id}",
        f"Comment={comment}",
        f"Icon={hooks.desktop_value(icon)}",
        " ".join((f"Exec={hooks.exec_word(path)}", *words, *files)),
        "TryExec=qs",
        "Terminal=false",
        f"StartupWMClass={app_id}",
        *more.splitlines(),
        *marks(role, style),
    )) + "\n"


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


def lay(path: Path, text: str) -> None:
    """Into the stage only, which takes its place as a whole"""
    path.write_text(text, encoding="utf-8")


def picture_folders(theme: Path, name: str) -> set[str]:
    """Where a theme keeps the picture of a program: each size it has, and always the one for every size."""
    found = {str(p.parent.relative_to(theme)) for kind in ("apps", "preferences") for p in theme.glob(f"{kind}/*/{name}.svg")}
    return found | {"apps/scalable"}


def lay_pictures(styles_dir: Path, styles: list[str], icons_out: Path, search_dirs: list[Path]) -> None:
    """The pictures of styles/STYLE.json, "pictures", of the first style that has some: they lie over the free sets
    it names, for every program that asks for an icon by its name. A picture is a file of styles/pictures or a path inside the set."""
    def pictures_of(style: str) -> Any:
        return (hooks.read_json(styles_dir / f"{style}.json") or {}).get("pictures")

    style = hooks.first_with(styles, pictures_of)
    if not style:
        return
    pictures = pictures_of(style)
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


def led_by(script: Path, word: str, system_dirs: str | None) -> tuple[str, list[str]]:
    if not script.is_file():
        return "", []
    env = os.environ | ({"XDG_DATA_DIRS": system_dirs} if system_dirs else {})
    try:
        done = subprocess.run([sys.executable, "-IB", str(script), word], capture_output=True, text=True, timeout=10, env=env, check=False)
        said = json.loads(done.stdout)
        return str(said["run"]), [i for i in said["ids"] if is_safe_desktop_id(i)]
    except (OSError, ValueError, KeyError, subprocess.SubprocessError):
        return "", []


def led_by_run(system_dirs: str | None) -> tuple[str, list[str]]:
    """The programs that need a word about the graphics card, the games that show their numbers, and the command that says it to both"""
    by_card, for_card = led_by(GRAPHICS, "entries", system_dirs)
    by_strip, for_strip = led_by(NUMBERS, "ids", system_dirs)
    return by_card or by_strip, sorted({*for_card, *for_strip})


def lay_led_by_run(apps_out: Path, search_dirs: list[Path], system_dirs: str | None) -> int:
    run, ids = led_by_run(system_dirs)
    laid = 0
    for app in ids:
        source = next((p for p in (d / f"{app}.desktop" for d in (apps_out, *(s / "applications" for s in search_dirs))) if p.is_file()), None)
        if source is None:
            continue
        entry = re.sub(r"(?m)^DBusActivatable=.*\n", "", source.read_text(encoding="utf-8", errors="replace"))
        lay(apps_out / f"{app}.desktop", re.sub(r"(?m)^Exec=(?=\S)", lambda _: f'Exec="{run}" {app} -- ', entry))
        laid += 1
    return laid


def write_konsole(stage_dir: Path, styles: list[str], mode: str) -> None:
    """Colours, a profile and its place as default, all in our folder: a profile the user made
    the default in ~/.config/konsolerc wins. The colours are those of the kitty theme."""
    source = hooks.terminal_colours(styles, mode)
    if source is None:
        return
    found = dict(re.findall(r"^(\w+)\s+#([0-9a-fA-F]{6})\s*$", source.read_text(encoding="utf-8"), re.M))
    if any(f"color{i}" not in found for i in range(16)) or not {"foreground", "background"} <= found.keys():
        return
    look = hooks.profile_says(styles, "terminal")
    parts = {"General": {"Description": "Muda", "Opacity": f"{look.get('opacity', 0.88):g}"}}
    for name, key in (("Background", "background"), ("Foreground", "foreground"), *((f"Color{i}", f"color{i}") for i in range(8))):
        bright = f"color{int(name[5:]) + 8}" if name.startswith("Color") else key
        for part, colour in ((name, key), (f"{name}Intense", bright)):
            parts[part] = {"Color": ",".join(str(int(found[colour][i:i + 2], 16)) for i in (0, 2, 4))}
    folder = stage_dir / "konsole"
    folder.mkdir()
    lay(folder / "Muda.colorscheme", "\n".join(
        f"[{part}]\n" + "".join(f"{k}={v}\n" for k, v in values.items()) for part, values in parts.items()))
    fonts = look.get("font") or ["JetBrainsMono Nerd Font"]
    font = hooks.installed_font(fonts, fonts[-1])
    lay(folder / "Muda.profile", (
        f"[Appearance]\nColorScheme=Muda\nFont={font},12,-1,5,400,0,0,0,0,0\n\n"
        f"[Cursor Options]\nCursorShape=1\n\n[General]\nName=Muda\nParent=FALLBACK/\nTerminalMargin={look.get('padding', 10)}\n"))
    config = stage_dir / "xdg-config"
    config.mkdir(exist_ok=True)
    lay(config / "konsolerc", (
        "[Desktop Entry]\nDefaultProfile=Muda.profile\n\n[KonsoleWindow]\nShowMenuBarByDefault=false\n\n"
        "[MainWindow]\nToolBarsMovable=Disabled\n\n[TabBar]\nTabBarPosition=Top\n"))


def lay_roles(roles: dict[str, dict[str, Any]], style: str, stage: Path, apps_root: Path, search_dirs: list[Path]) -> list[str]:
    """One entry for each role: ours, or the first program of it that is installed, or there would be two Notepads"""
    entries: dict[str, str] = {}
    for role, spec in sorted(roles.items()):
        name, icon = spec["name"].strip(), spec["icon"].strip()
        if spec["preserveOriginal"] or not name and not icon:
            continue
        ids = [normalize_key(each) for each in spec["desktopIds"]]
        if role == "settings":
            opener = stage / "bin" / "open-settings"
            opener.parent.mkdir()
            shutil.copyfile(MODULE_ROOT / "open-settings.sh", opener)
            opener.chmod(0o755)
            command = (apps_root / "current/bin/open-settings",)
            entries["muda-settings"] = own_desktop_entry("muda-settings", role, style, name or "Settings", icon or "preferences-system", command, *SETTINGS)
        elif ids and own_app(ids[0]):
            entries.setdefault(ids[0], own_desktop_entry(ids[0], role, style, name, icon, *OWN_APPS[ids[0]]))
        elif found := next(((each, file) for each in ids if each != "muda-settings" and (file := find_source_desktop_file(each, search_dirs))), None):
            app, file = found
            text = rewrite_desktop_entry(file.read_text(encoding="utf-8", errors="replace"), role=role, style=style, override_name=name, override_icon=icon)
            if app == "org.kde.kcalc":
                # Kvantum paints its own frame over KCalc's key colours; Breeze fills the whole key.
                # Without Breeze, Qt ignores the option and takes the normal style.
                text = re.sub(r"(?m)^Exec=kcalc\b", "Exec=kcalc -style breeze", text)
            entries[app] = text
    for app, text in entries.items():
        lay(stage / "applications" / f"{app}.desktop", text)
    return list(entries)


def link_private(private: Path, stage: Path) -> bool:
    """The Windows icons, pointers and sounds of the user, where they have some; never in the repository"""
    icons, sounds = private / "icons", private / "sounds"
    if icons.is_dir():
        (stage / "icons").mkdir()
        for theme in sorted(icons.iterdir()):
            (stage / "icons" / theme.name).symlink_to(theme)
    if sounds.is_dir():
        (stage / "sounds").symlink_to(sounds)
    return icons.is_dir() or sounds.is_dir()


def editor_theme(table: dict[str, Any], style: str, mode: str) -> dict[str, Any] | None:
    """The format of KSyntaxHighlighting, out of the short rows of editor.json"""
    own, at = table.get("styles", {}).get(style), ("dark", "light").index(mode)
    if own is None:
        return None
    plain = own["text"]["Normal"][at]

    def text_style(row: str) -> dict[str, Any]:
        colour, *words = row.split()
        said = {"text-color": colour, "selected-text-color": colour if "kept" in words else plain}
        said |= {word: True for word in ("bold", "underline") if word in words}
        return said | ({"background-color": words[words.index("on") + 1]} if "on" in words else {})

    columns = {}
    for number, pairs in own.get("columns", {}).items():
        if pairs[at]:
            colour, selected, *words = pairs[at]
            said = {"text-color": colour, "selected-text-color": selected}
            columns |= {f"Column {number}": said | {"bold": False for _ in words}, f"Column {number} Separator": said}
    return {
        "metadata": table["metadata"] | {"name": f"Muda {style.capitalize()} {mode.capitalize()}"},
        "text-styles": {role: text_style(own["text"].get(role, own["text"]["Normal"])[at]) for role in table["roles"]},
        "custom-styles": {kind: columns for kind in table["tables"]} if columns else {},
        "editor-colors": {name: pair[at] for name, pair in (table["editor"] | own["editor"]).items()},
    }


def lay_configs(configs_dir: Path, style: str, mode: str, stage: Path) -> None:
    """Settings of programs for the style, read behind those of the user, whose files are never touched"""
    out = stage / "xdg-config"
    out.mkdir()
    for item in (configs_dir / style).iterdir():
        if item.is_file() and not item.is_symlink():
            shutil.copy2(item, out / item.name)
    # What differs between dark and light: more groups for the same files
    for item in (configs_dir / f"{style}-{mode}").glob("*rc"):
        with open(out / item.name, "a", encoding="utf-8") as more:
            more.write("\n" + item.read_text(encoding="utf-8"))
    layouts = configs_dir.parent / "kxmlgui"
    if layouts.is_dir():
        shutil.copytree(layouts, stage / "kxmlgui5")
    theme = editor_theme(hooks.read_json(configs_dir.parent / "editor.json") or {}, style, mode)
    if theme:
        themes = stage / "org.kde.syntax-highlighting" / "themes"
        themes.mkdir(parents=True)
        lay(themes / "muda.theme", json.dumps(theme))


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

    worn = hooks.styles_of({"profile": style, "fallback": fallback})
    ddir = data_dir or hooks.xdg("DATA")
    mstate = muda_state or hooks.state_dir()
    apps_root = ddir / "muda" / "apps"
    hooks.owned(ddir, "muda", "apps")

    with hooks.locked(mstate / LOCK_FILENAME):
        roles, found_any = load_effective_roles(worn or ["default"], styles_dir, muda_config or hooks.config_dir(), extra_settings)

        # Style without any map -> undo cleanly, no error
        if not found_any:
            reset_unlocked(ddir, mstate)
            return {"active": "", "generated": [], "skipped_no_map": True}

        search_dirs = system_data_dirs_list(system_data_dirs_raw, apps_root)
        profiles_dir = apps_root / "profiles"
        profiles_dir.mkdir(parents=True, exist_ok=True)
        (apps_root / MARKER_FILENAME).write_text("muda-apps\n", encoding="utf-8")

        # Build in a staging directory and swap atomically
        stage_dir = Path(tempfile.mkdtemp(prefix=f".stage-{style}-", dir=str(profiles_dir)))
        try:
            apps_out = stage_dir / "applications"
            apps_out.mkdir(parents=True, exist_ok=True)
            generated_ids = lay_roles(roles, style, stage_dir, apps_root, search_dirs)
            led = lay_led_by_run(apps_out, search_dirs, system_data_dirs_raw)

            for icon_name, picture in OWN_ICONS.items():
                if picture.is_file():
                    (stage_dir / "pixmaps").mkdir(exist_ok=True)
                    shutil.copy2(picture, stage_dir / "pixmaps" / f"{icon_name}.svg")

            user_styles = (muda_config or hooks.config_dir()) / "modules" / "apps" / "styles"
            wears_private = any((hooks.read_json(folder / f"{name}.json") or {}).get("privatePictures") is True
                                for name in worn for folder in (user_styles, styles_dir))
            has_private_assets = wears_private and link_private(ddir / "muda" / "private" / "windows-icons", stage_dir)
            lay_pictures(styles_dir, worn, stage_dir / "icons", search_dirs)
            configured = hooks.first_with(worn, lambda name: (configs_dir / name).is_dir())
            if configured:
                lay_configs(configs_dir, configured, mode, stage_dir)
            write_konsole(stage_dir, worn, mode)

            if not generated_ids and not led and not has_private_assets and not configured:
                shutil.rmtree(stage_dir, ignore_errors=True)
                reset_unlocked(ddir, mstate)
                return {"active": style, "generated": [], "untouched": True}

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

        hooks.write_json(mstate / STATE_FILENAME, {"format": 1, "active": style, "fallback": fallback or "", "mode": mode, "settings": extra_settings or {}})
        return {"active": style, "generated": generated_ids}


def reset_unlocked(data_dir: Path, muda_state: Path) -> dict[str, Any]:
    ours, state = hooks.owned(data_dir, "muda", "apps"), muda_state / STATE_FILENAME
    removed = ours.exists() or state.is_file()
    for path in (ours / "current", ours / MARKER_FILENAME, state):
        path.unlink(missing_ok=True)
    profiles = ours / "profiles"
    if profiles.is_dir() and not profiles.is_symlink():
        shutil.rmtree(profiles)
    with contextlib.suppress(OSError):
        ours.rmdir()
    return {"active": "", "removed": removed}


def refresh_style() -> dict[str, Any]:
    """Once more with what was applied last, after the user picked another program."""
    state = hooks.read_json(hooks.state_dir() / STATE_FILENAME) or {}
    if not state.get("active"):
        return {"active": "", "generated": []}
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
    if sys.argv[1:] in (["apply"], ["undo"], ["check"]):
        hooks.run("apps", apply=hook_apply, undo=hook_undo, check=hook_check)
    else:
        by_hand(sys.argv[1:])
