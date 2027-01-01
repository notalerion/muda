#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""The look of GTK, Qt and KDE programs, icons, pointer and fonts, as a profile in themes/profiles names it.

Of each list of a profile the first that is installed is worn; nothing installed: the setting of the user stays. "default"
takes back what a profile set and gives Qt programs the colours the shell shows; without such colours it is a reset. What
was there before, and the way back: give_back.py.
"""
from __future__ import annotations

import sys

import unchanged

# At the start of the desktop; before the rest is loaded, which takes longer than to look
AS_USUAL = __name__ == "__main__" and sys.argv[1:2] == ["apply"] and not any(a.startswith(("--no-live", "--config-dir", "--state-dir", "--profiles-dir")) for a in sys.argv)
if AS_USUAL and unchanged.is_so(sys.argv[1:]):
    sys.exit(0)

import argparse
import json
import os
import re
import shutil
import signal
from collections.abc import Callable, Iterable, Sequence
from dataclasses import dataclass
from pathlib import Path
from typing import Any
from urllib.parse import quote

import colours
import flatpak
import give_back
from give_back import Runner, hooks, ini, run

MODES = ("dark", "light")
HERE = Path(__file__).resolve().parent
PROFILES = HERE / "profiles"
TERMINAL_THEMES = HERE.parent / "modules/terminal/kitty/themes"
TERMINAL_TINT = "muda/terminal/tint.conf"

STATE = "theme-state.json"
OWN_SCHEME = "qtengine/muda.colors"
QT6CT_PALETTE = "qt6ct/muda.conf"
SHELL_CONFIG = "caelestia/config.json"
KVANTUM_ROOT = Path("/usr/share/Kvantum")
GTK_CSS = ("gtk-3.0/gtk.css", "gtk-4.0/gtk.css", "gtk-4.0/gtk-dark.css")
MANAGED = "/* Managed by muda themes/apply.py */\n"
INTERFACE = "org.gnome.desktop.interface"
CONTRAST = "org.gnome.desktop.a11y.interface:high-contrast"
POINTER = (f"{INTERFACE}:cursor-theme", f"{INTERFACE}:cursor-size")

Look = dict[str, Any]
Wanted = dict[str, dict[str, Any]]


@dataclass
class SearchPaths:
    gtk_dirs: Sequence[Path]
    icon_dirs: Sequence[Path]
    kvantum_dirs: Sequence[Path]
    qt_style_dirs: Sequence[Path]
    color_scheme_dirs: Sequence[Path] = ()
    installed_fonts: set[str] | None = None

    @classmethod
    def system_defaults(cls, config_dir: Path, data_dir: Path | None = None) -> SearchPaths:
        data = data_dir or hooks.xdg("DATA")
        shares = (data, Path("/usr/share"), Path("/usr/local/share"))
        private = data / "muda/private/windows-icons"
        return cls(
            gtk_dirs=[share / "themes" for share in shares],
            icon_dirs=[private / "icons", private, *(share / "icons" for share in shares)],
            kvantum_dirs=[config_dir / "Kvantum", *(share / "Kvantum" for share in shares[1:])],
            qt_style_dirs=[Path("/usr", lib, qt, "plugins/styles") for qt in ("qt6", "qt") for lib in ("lib", "lib64")],
            color_scheme_dirs=[*(share / "color-schemes" for share in shares), PROFILES],
        )

    def fonts(self, run: Runner) -> set[str]:
        if self.installed_fonts is None:
            code, families = run(["fc-list", ":", "family"])
            self.installed_fonts = {name.strip() for name in re.split(r"[,\n]", families)} - {""} if code == 0 else set()
        return self.installed_fonts

    def kvantum_theme(self, name: str) -> Path | None:
        own = (path for base in self.kvantum_dirs for path in (base / name / f"{name}.kvconfig", *sorted(base.glob(f"*/{name}.kvconfig"))))
        return next((path for path in own if path.is_file()), None)

    def color_scheme(self, name: str) -> Path | None:
        return next((path for base in self.color_scheme_dirs if (path := base / f"{name}.colors").is_file()), None)

    def has_qt_style(self, name: str) -> bool:
        low = name.lower()
        plugins = (f"{low}.so", f"lib{low}.so", f"{low}6.so")
        return low in ("fusion", "windows") or any((base / plugin).is_file() for base in self.qt_style_dirs for plugin in plugins)


def theme_dir(bases: Iterable[Path], name: str, *marks: str) -> Path | None:
    return next((base / name for base in bases if any((base / name / mark).exists() for mark in marks)), None)


def known(values: dict[str, Any]) -> dict[str, Any]:
    return {key: value for key, value in values.items() if value is not None}


def is_colour(value: str | None) -> bool:
    return re.fullmatch(r"#[0-9a-fA-F]{6}", value or "") is not None


def text_of(path: Path | None) -> str | None:
    return str(path) if path else None


def load_profile_spec(name: str, fallback: str | None = None, profiles_dir: Path = PROFILES) -> tuple[dict[str, Any], Path]:
    for wanted in (name, fallback or name):
        if not hooks.is_safe_name(wanted):
            raise ValueError(f"invalid profile name: {wanted!r}")
        path = profiles_dir / f"{wanted}.json"
        if path.is_file():
            spec = hooks.read_json(path)
            if spec is None or not isinstance(spec.get("modes"), dict):
                raise ValueError(f"invalid theme profile schema in {path}")
            return spec, path
    raise FileNotFoundError(f"no theme profile found for {name!r} (fallback={fallback!r}) in {profiles_dir}")


def worn_pointer(style: str) -> tuple[str, int] | None:
    """What the user chose for this style (modules/pointer/pointers.py)"""
    try:
        mine = (hooks.read_json(hooks.xdg("STATE") / "muda/access.json") or {})["pointers"][style]
        return str(mine["theme"]), int(mine["size"])
    except (ValueError, KeyError, TypeError):
        return None


def resolve_profile(spec: dict[str, Any], mode: str, paths: SearchPaths, run: Runner = run, pointer: Sequence[str] = ()) -> Look:
    cfg = spec["modes"].get(mode) or spec["modes"].get("dark")
    if mode not in MODES or not isinstance(cfg, dict):
        raise ValueError(f"profile {spec.get('name')!r} has no configuration for mode {mode!r}")

    def first(key: str, installed: Any, names: Sequence[str] | None = None) -> str | None:
        return next((name for name in (names or cfg.get(key, ())) if installed(name)), None)

    style, *named_by_style = pointer or [str(spec.get("name") or "")]
    worn = worn_pointer(style)
    pointers = named_by_style or cfg.get("cursor_theme", ())
    gtk = first("gtk_theme", lambda name: theme_dir(paths.gtk_dirs, name, "gtk-3.0", "index.theme"))
    kvantum = first("kvantum_theme", paths.kvantum_theme)
    qt = first("qt_style", lambda name: paths.has_qt_style(name) and (name.lower() != "kvantum" or kvantum))
    scheme = first("kde_color_scheme", paths.color_scheme)
    fonts = paths.fonts(run)
    return {
        "mode": mode,
        "gtk_theme": gtk,
        "gtk_theme_dir": text_of(gtk and theme_dir(paths.gtk_dirs, gtk, "gtk-3.0", "index.theme")),
        "gtk_prefer_dark": bool(cfg.get("gtk_prefer_dark", mode == "dark")),
        "gtk_decoration_layout": str(cfg.get("gtk_decoration_layout", ":minimize,maximize,close")),
        "gtk4_css": bool(cfg.get("gtk4_css", False)),
        "gtk_extra_css": cfg.get("gtk_extra_css") or None,
        "gtk_extra_css_alone": bool(cfg.get("gtk_extra_css_alone", False)),
        "qt_style": qt,
        "kvantum_theme": kvantum if qt and qt.lower() == "kvantum" else None,
        "kvantum_file": text_of(kvantum and paths.kvantum_theme(kvantum)),
        "kde_color_scheme": scheme,
        "kde_color_scheme_file": text_of(scheme and paths.color_scheme(scheme)),
        "icon_theme": first("icon_theme", lambda name: theme_dir(paths.icon_dirs, name, "index.theme")),
        "cursor_theme": first("cursor_theme", lambda name: theme_dir(paths.icon_dirs, name, "cursors"), [worn[0], *pointers] if worn else pointers),
        "cursor_size": worn[1] if worn else int(cfg.get("cursor_size", 24)),
        "font": first("font", fonts.__contains__),
        "font_size": int(cfg.get("font_size", 10)),
        "mono_font": first("mono_font", fonts.__contains__),
        "mono_font_size": int(cfg.get("mono_font_size", 10)),
        "color_scheme": str(cfg.get("color_scheme", f"prefer-{mode}")),
    }


def in_contrast(look: Look, paths: SearchPaths | None = None) -> Look:
    """Themes with colours built in go; both names are inside GTK: gtk/theme/HighContrast of its sources"""
    qt = {"qt_style": "Breeze" if paths.has_qt_style("Breeze") else "Fusion", "kvantum_theme": None} if paths else {}
    return {**look, **qt, "contrast": True, "gtk_theme": "HighContrastInverse" if look["mode"] == "dark" else "HighContrast", "gtk_theme_dir": None}


def own_fonts(state_dir: Path, installed: set[str]) -> Look:
    """The fonts of programs the user chose in the settings go before those of the style"""
    chosen, out = hooks.read_json(state_dir / "program-fonts.json") or {}, {}
    for key in ("font", "mono_font"):
        if chosen.get(key) in installed:
            out[key] = chosen[key]
        if chosen.get(f"{key}_size"):
            out[f"{key}_size"] = hooks.clamp(chosen[f"{key}_size"], 6, 32, 10)
    return out


def shell_look(state_dir: Path) -> Look | None:
    """For "default": the colours the shell shows now, and nothing else of the programs"""
    scheme = hooks.read_json(state_dir.parent / "caelestia/scheme.json") or {}
    template, mode, shown = PROFILES / "default.colors", scheme.get("mode"), scheme.get("colours")
    if mode not in MODES or not isinstance(shown, dict):
        return None
    if not all(re.fullmatch(r"[0-9a-fA-F]{6}", str(shown.get(name))) for name in re.findall(r"(\w+)\.hex", hooks.read(template))):
        return None
    return {
        "mode": mode,
        "color_scheme": f"prefer-{mode}",
        "colours": shown,
        "kde_color_scheme": "MudaDefault",
        "kde_color_scheme_file": str(template),
    }


def users_fonts(config_dir: Path, state_dir: Path) -> Look:
    """What Qt and KDE programs have without a style, to be made larger"""
    said = give_back.before(config_dir, state_dir, "kdeglobals", {("General", "font"): "Noto Sans,10", ("General", "fixed"): "monospace,10"})
    out: Look = {}
    for key, text in zip(("font", "mono_font"), said):
        family, size, *_ = [*text.split(","), ""]
        out |= {key: family, f"{key}_size": hooks.clamp(size, 6, 32, 10)}
    return out


def qt_size(look: Look, key: str, most: int = 99) -> int:
    return hooks.larger(min(look[f"{key}_size"], most), look.get("text_scale", 1))


def font(look: Look, key: str, most: int = 99) -> str | None:
    """Regular weight. In this short form Qt 5 and 6 both use the old scale: 50 is regular, 400 the heaviest"""
    return f"{look[key]},{qt_size(look, key, most)},-1,5,50,0,0,0,0,0" if look.get(key) else None


def gtk_font(look: Look, key: str) -> str | None:
    return f"{look[key]} {look[f'{key}_size']}" if look.get(key) else None


def pointer_size(look: Look) -> str | None:
    return str(look["cursor_size"]) if look.get("cursor_theme") else None


def color_scheme(look: Look) -> tuple[str, str | None]:
    """The KDE colour scheme as text. Ours, with the colours of the user in it, is named too: it is worn as a copy, so that
    no path of a release gets into the files of the user"""
    path = Path(look["kde_color_scheme_file"])
    text = hooks.read(path)
    if path.parent != PROFILES:
        return text, None
    dark = look["mode"] == "dark"
    if look.get("colours"):
        text = colours.filled(text, look["colours"], dark)
    scheme = ini.read(text)
    if look.get("contrast"):
        scheme = colours.strong(scheme, dark)
    if look.get("tint"):
        scheme = colours.tinted(scheme, look["hue"], look["tint"])
    if look.get("accent"):
        scheme = colours.accented(scheme, look["accent"], dark)
    return ini.patched(text, ini.flat(colours.with_readable_text(scheme))), scheme.get("General", {}).get("ColorScheme", path.stem)


def qt_files(config_dir: Path, look: Look) -> Wanted:
    """What Qt and KDE programs read: kdeglobals, qt6ct, qtengine and Kvantum"""
    text, own = color_scheme(look) if look.get("kde_color_scheme_file") else ("", None)
    scheme = ini.read(text)
    palette = colours.qt6ct(scheme)
    qt, icons = look.get("qt_style"), look.get("icon_theme")
    general, fixed = font(look, "font"), font(look, "mono_font")

    kde = {section: keys for section, keys in scheme.items() if section.startswith(("Colors:", "ColorEffects:")) or section == "WM"}
    kde["WM"] = {**kde.get("WM", {}), **known({"activeFont": general})}
    kde["Icons"] = known({"Theme": icons})
    # The shades KDE derives from our colours: none, else bars get a grey of their own
    kde["KDE"] = known({"widgetStyle": qt, "contrast": "10" if look.get("contrast") else "0" if own else None})
    kde["General"] = known({
        **dict.fromkeys(("font", "menuFont", "toolBarFont"), general),
        "smallestReadableFont": font(look, "font", 8),
        "fixed": fixed,
        "ColorScheme": own or look.get("kde_color_scheme"),
    })
    qt6ct = {
        "Appearance": known({
            "color_scheme_path": str(config_dir / QT6CT_PALETTE) if palette else None,
            "custom_palette": "true" if palette else None,
            "style": qt,
            "icon_theme": icons,
        }),
        "Fonts": {key: f'"{value}"' for key, value in known({"general": general, "fixed": fixed}).items()},
    }
    qtengine = known({
        "theme.style": qt,
        "theme.iconTheme": icons,
        "theme.colorScheme": str(config_dir / OWN_SCHEME) if own else look.get("kde_color_scheme_file"),
        **{f"theme.{name}.{part}": value
           for name, key in (("font", "font"), ("fontFixed", "mono_font")) if look.get(key)
           for part, value in (("family", look[key]), ("size", qt_size(look, key)))},
    })
    files: Wanted = {
        "ini": {"kdeglobals": kde, "qt6ct/qt6ct.conf": qt6ct},
        "json": {"qtengine/config.json": qtengine},
        "css": {OWN_SCHEME: text if own else None, QT6CT_PALETTE: palette},
    }
    if look.get("kvantum_theme"):
        worn, source = look["kvantum_theme"], Path(look["kvantum_file"])
        # NAME# is the user's copy of a theme, its pictures stay those of the system:
        # https://github.com/tsujan/Kvantum/blob/master/Kvantum/style/Kvantum.cpp (setTheme)
        if own and source.is_relative_to(KVANTUM_ROOT):
            worn += "#"
            files["css"][f"Kvantum/{worn}/{worn}.kvconfig"] = colours.kvantum(hooks.read(source), scheme)
        files["ini"]["Kvantum/kvantum.kvconfig"] = {"General": {"theme": worn}}
    return files


def gtk_css(look: Look, name: str) -> str | None:
    """A file of its own, never a link into the theme: the import, our rules after it, then the colours of the user. Alone it
    keeps the colours of Caelestia out of GTK 3"""
    if not look["gtk_theme"]:
        return None
    gtk4, dark = name.startswith("gtk-4.0"), look["mode"] == "dark"
    if look.get("contrast"):
        return MANAGED + (colours.gtk_accent(look["accent"], dark, gtk4) if look.get("accent") else "")
    text = "" if gtk4 else MANAGED
    theme = Path(look["gtk_theme_dir"]) / name
    if gtk4 and look["gtk4_css"] and theme.is_file():
        text = f'{MANAGED}@import url("file://{quote(str(theme.resolve()))}");\n'  # as_uri() loads all of urllib.request
    rules = hooks.read(PROFILES / Path(look["gtk_extra_css"]).name) if look["gtk_extra_css"] else ""
    if rules and (text or look["gtk_extra_css_alone"]):
        text = (text or MANAGED) + rules
    if text and look.get("accent"):
        text += colours.gtk_accent(look["accent"], dark, gtk4)
    if text and look.get("tint"):
        text += colours.gtk_tint(look["hue"], look["tint"], dark)
    return text or None


def terminal_tint(look: Look) -> str | None:
    if look.get("contrast"):
        return colours.strong_terminal(look["mode"] == "dark")
    if not look.get("tint"):
        return None
    theme = hooks.terminal_colours([*look["styles"], "default"], look["mode"], TERMINAL_THEMES)
    return colours.terminal(hooks.read(theme), look["hue"], look["tint"]) if theme else None


def all_files(config_dir: Path, look: Look) -> Wanted:
    files = qt_files(config_dir, look)
    settings = {"Settings": known({
        "gtk-application-prefer-dark-theme": "1" if look["gtk_prefer_dark"] else "0",
        "gtk-decoration-layout": look["gtk_decoration_layout"],
        "gtk-theme-name": look["gtk_theme"],
        "gtk-icon-theme-name": look["icon_theme"],
        "gtk-cursor-theme-name": look["cursor_theme"],
        "gtk-cursor-theme-size": pointer_size(look),
        "gtk-font-name": gtk_font(look, "font"),
    })}
    files["ini"].update({"gtk-3.0/settings.ini": settings, "gtk-4.0/settings.ini": settings})
    files["css"].update({name: gtk_css(look, name) for name in GTK_CSS})
    files["css"][TERMINAL_TINT] = terminal_tint(look)
    return files


def desktop_settings(look: Look) -> dict[str, str]:
    return known({
        f"{INTERFACE}:color-scheme": look["color_scheme"],
        CONTRAST: "true" if look.get("contrast") else None,
        "org.gnome.desktop.wm.preferences:button-layout": look.get("gtk_decoration_layout") or None,
        f"{INTERFACE}:gtk-theme": look.get("gtk_theme"),
        f"{INTERFACE}:icon-theme": look.get("icon_theme"),
        POINTER[0]: look.get("cursor_theme"),
        POINTER[1]: pointer_size(look),
        f"{INTERFACE}:font-name": gtk_font(look, "font"),
        f"{INTERFACE}:monospace-font-name": gtk_font(look, "mono_font"),
    })


def offer_scheme(config_dir: Path, scheme: str | None) -> None:
    """themes/kdeglobals names it for every KDE program: https://github.com/KDE/kcolorscheme/blob/v6.33.0/src/kcolorschememanager.cpp"""
    if config_dir != hooks.xdg("CONFIG"):
        return
    offered = hooks.xdg("DATA") / "color-schemes/Muda.colors"
    if scheme:
        hooks.write(offered, scheme)
    else:
        offered.unlink(missing_ok=True)


def terminals_follow(config_dir: Path) -> bool:
    stored = hooks.read_json(config_dir / "muda/modules.json") or {}
    values = stored.get("settings", {}).get("terminal", {}).get("values", {})
    return "terminal" in stored.get("enabled", {}) and values.get("liveReload", True) is not False


def wear(files: Wanted, settings: dict[str, str], scheme: str | None, config_dir: Path, state_dir: Path, live: bool, run: Runner) -> list[str]:
    tint = config_dir / TERMINAL_TINT
    tint_before = hooks.read(tint)
    warnings, changed = give_back.set_all(config_dir, state_dir, files, settings if live else None, run)
    if live and hooks.read(tint) != tint_before and terminals_follow(config_dir):
        hooks.signal_open(("kitty",), signal.SIGUSR1)
    offer_scheme(config_dir, scheme)
    theme, size = (({**settings, **changed}).get(key) for key in POINTER)
    if live and theme and os.environ.get("HYPRLAND_INSTANCE_SIGNATURE") and shutil.which("hyprctl"):
        code, answer = run(["hyprctl", "setcursor", give_back.bare(theme), give_back.bare(size or 24)])
        if code != 0:
            warnings.append(f"hyprctl setcursor: {answer}")
    return warnings


def in_flatpak(step: Callable[[], None]) -> list[str]:
    """A program in a box without the look is no reason for all the others to go without it"""
    try:
        step()
        return []
    except (OSError, shutil.Error) as error:
        return [f"flatpak: {error}"]


def apply_profile(
    profile: str, *, mode: str = "dark", fallback: str | None = None, accent: str | None = None, tint: int = 0,
    hue: str | None = None, pointer: Sequence[str] = (), contrast: bool = False, config_dir: Path, state_dir: Path, profiles_dir: Path = PROFILES,
    search_paths: SearchPaths | None = None, live: bool = True, run: Runner = run,
) -> dict[str, Any]:
    if accent and not is_colour(accent):
        raise ValueError(f"invalid accent colour: {accent!r}; expected #rrggbb")

    larger = hooks.text_scale(run) if live else 1.0
    if profile == "default" or (fallback == "default" and not (profiles_dir / f"{profile}.json").is_file()):
        look = shell_look(state_dir)
        if look is None:
            return reset_profile(config_dir=config_dir, state_dir=state_dir, live=live, run=run)
        if larger != 1:
            look |= {**users_fonts(config_dir, state_dir), "text_scale": larger}
        profile, fallback, spec_path, warnings = "default", None, None, []
        if contrast:
            look = in_contrast(look)
        files = qt_files(config_dir, look)
        files["json"][SHELL_CONFIG] = {"theme.targets.qt": False}
        if contrast:
            files["json"][SHELL_CONFIG]["theme.targets.gtk"] = False
            files["css"].update({name: gtk_css(look, name) for name in GTK_CSS})
            files["css"][TERMINAL_TINT] = terminal_tint(look)
        warnings += in_flatpak(lambda: flatpak.give(state_dir))
    else:
        spec, spec_path = load_profile_spec(profile, fallback, profiles_dir)
        paths = search_paths or SearchPaths.system_defaults(config_dir)
        look = {**resolve_profile(spec, mode, paths, run, pointer), **own_fonts(state_dir, paths.fonts(run)), "text_scale": larger}
        if accent:
            look["accent"] = accent.lower()
        if contrast:
            look = in_contrast(look, paths)
        elif tint > 0 and is_colour(hue or accent):
            look.update(tint=min(tint, 100), hue=str(hue or accent).lower(), styles=[profile, *([fallback] if fallback else [])])
        warnings = [f"{key}: no installed theme matched; leaving user setting unchanged"
                    for key in ("gtk_theme", "qt_style", "icon_theme", "cursor_theme", "font", "mono_font") if not look[key]]
        if live and config_dir == hooks.xdg("CONFIG"):
            warnings += in_flatpak(lambda: flatpak.wear(
                look, gtk_css(look, GTK_CSS[0]) or "", qt_files(config_dir, look)["ini"]["kdeglobals"], paths.gtk_dirs, paths.icon_dirs, state_dir))
        files = all_files(config_dir, look)
        files["json"][SHELL_CONFIG] = {"theme.targets.gtk": False, "theme.targets.qt": False}

    with hooks.locked(state_dir / "theme.lock"):
        named = look.get("kde_color_scheme_file")
        scheme = files["css"][OWN_SCHEME] or (hooks.read(Path(named)) if named else None)
        warnings += wear(files, desktop_settings(look), scheme, config_dir, state_dir, live, run)
        state = {
            "active": profile,
            "fallback": fallback,
            "mode": look["mode"],
            "spec_file": text_of(spec_path),
            "applied": True,
            "resolved": look,
            "warnings": warnings,
        }
        hooks.write_json(state_dir / STATE, state)
        return state


def reset_profile(*, config_dir: Path, state_dir: Path, live: bool = True, run: Runner = run) -> dict[str, Any]:
    with hooks.locked(state_dir / "theme.lock"):
        restored = (state_dir / give_back.BACKUP).exists()
        warnings = wear({}, {}, None, config_dir, state_dir, live, run) + in_flatpak(lambda: flatpak.give(state_dir))
        state = {"active": "default", "fallback": None, "mode": None, "applied": False, "restored": restored, "warnings": warnings}
        hooks.write_json(state_dir / STATE, state)
        return state


def get_status(state_dir: Path) -> dict[str, Any]:
    state = hooks.read_json(state_dir / STATE) or {"active": "default", "fallback": None, "mode": None, "applied": False}
    return {**state, "has_backup": (state_dir / give_back.BACKUP).is_file()}


def list_profiles(profiles_dir: Path = PROFILES, search_paths: SearchPaths | None = None, config_dir: Path | None = None, run: Runner = run) -> dict[str, Any]:
    paths = search_paths or SearchPaths.system_defaults(config_dir or hooks.xdg("CONFIG"))
    specs = {path.stem: load_profile_spec(path.stem, None, profiles_dir)[0] for path in sorted(profiles_dir.glob("*.json"))}
    return {
        name: {"description": spec.get("description", ""), **{mode: resolve_profile(spec, mode, paths, run) for mode in MODES}}
        for name, spec in specs.items()
    }


def parsed(argv: Sequence[str] | None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(prog="themes/apply.py", description="The look of GTK, Qt and KDE programs, icons, pointer and fonts, and the way back.")
    parser.set_defaults(config_dir=None, state_dir=None)
    commands = parser.add_subparsers(dest="command", required=True)
    wearing = commands.add_parser("apply", help="Wear a profile")
    wearing.add_argument("profile", help="windows, nothing, default ...")
    wearing.add_argument("--mode", choices=MODES, default="dark")
    wearing.add_argument("--fallback", help="Profile to wear if there is no <profile>.json")
    wearing.add_argument("--accent", help="Accent colour #rrggbb in place of the profile's own")
    wearing.add_argument("--tint", type=int, default=0, help="0-100: how far greys go towards --hue")
    wearing.add_argument("--hue", help="Accent colour the tint takes its hue from")
    wearing.add_argument("--contrast", action="store_true", help="High contrast: black, white and strong lines")
    wearing.add_argument("--pointer", default="", help="STYLE,THEME,...: pointers the profile of the shell names itself")
    resetting = commands.add_parser("reset", help="Give back what was there before")
    status = commands.add_parser("status", help="What is worn, as JSON")
    listing = commands.add_parser("list", help="The profiles, and what of them is installed")
    for command in (wearing, resetting):
        command.add_argument("--no-live", action="store_true", help="Without gsettings and hyprctl")
    for command in (wearing, listing):
        command.add_argument("--profiles-dir", type=Path, default=PROFILES)
    for command in (wearing, resetting, listing):
        command.add_argument("--config-dir", type=Path)
    for command in (wearing, resetting, status):
        command.add_argument("--state-dir", type=Path)
    return parser.parse_args(argv)


def answer(args: argparse.Namespace) -> dict[str, Any]:
    config_dir, state_dir = args.config_dir or hooks.xdg("CONFIG"), args.state_dir or hooks.xdg("STATE") / "muda"
    if args.command == "status":
        return get_status(state_dir)
    if args.command == "list":
        return list_profiles(args.profiles_dir, config_dir=config_dir)
    if args.command == "reset":
        return reset_profile(config_dir=config_dir, state_dir=state_dir, live=not args.no_live)
    return apply_profile(
        args.profile, mode=args.mode, fallback=args.fallback, accent=args.accent, tint=args.tint, hue=args.hue, contrast=args.contrast,
        pointer=args.pointer.split(",") if args.pointer else (), config_dir=config_dir, state_dir=state_dir,
        profiles_dir=args.profiles_dir, live=not args.no_live)


def main(argv: Sequence[str] | None = None) -> int:
    try:
        told = answer(parsed(argv))
    except (ValueError, OSError) as error:
        print(json.dumps({"ok": False, "error": str(error)}), file=sys.stderr)
        return 1
    if AS_USUAL and not any(warning.startswith(("gsettings", "hyprctl")) for warning in told["warnings"]):
        unchanged.remember(sys.argv[1:])
    print(json.dumps(told, indent=2, sort_keys=True, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
