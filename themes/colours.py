# SPDX-License-Identifier: GPL-3.0-or-later
"""Colours of programs: the accent and the tint of the user in a KDE colour scheme, in GTK, Kvantum, qt6ct and the terminal."""
from __future__ import annotations

import colorsys
import re
from collections.abc import Iterable, Sequence

from give_back import ini

RGB = tuple[int, ...]
Scheme = dict[str, dict[str, str]]

READABLE = 4.5
MOST_IN_A_GREY = 16
# In the order of QPalette::ColorRole, as qt6ct reads them: https://doc.qt.io/qt-6/qpalette.html#ColorRole-enum
QT6CT_ROLES = (
    ("Window", "ForegroundNormal"), ("Button", "BackgroundNormal"), ("Button", "BackgroundAlternate"),
    ("Button", "BackgroundAlternate"), ("Window", "BackgroundAlternate"), ("Window", "BackgroundAlternate"),
    ("View", "ForegroundNormal"), ("View", "ForegroundActive"), ("Button", "ForegroundNormal"),
    ("View", "BackgroundNormal"), ("Window", "BackgroundNormal"), None,
    ("Selection", "BackgroundNormal"), ("Selection", "ForegroundNormal"), ("View", "ForegroundLink"),
    ("View", "ForegroundVisited"), ("View", "BackgroundAlternate"), ("Window", "BackgroundNormal"),
    ("Tooltip", "BackgroundNormal"), ("Tooltip", "ForegroundNormal"), ("View", "ForegroundInactive"),
    ("Selection", "BackgroundNormal"),
)
QT6CT_TEXT_ROLES = (0, 6, 8, 13)
QT6CT_UNFOCUSED = {12: ("Button", "BackgroundAlternate"), 13: ("View", "ForegroundNormal")}
GTK_GREYS_ON_DARK_AND_LIGHT = {
    "window_bg_color": (32, 243),
    "theme_bg_color": (32, 243),
    "view_bg_color": (39, 252),
    "theme_base_color": (39, 252),
    "headerbar_bg_color": (32, 243),
    "sidebar_bg_color": (32, 243),
    "card_bg_color": (44, 251),
    "popover_bg_color": (44, 249),
    "dialog_bg_color": (44, 243),
}


STRONG: Sequence[RGB] = ((0, 0, 0), (38, 38, 38), (230, 230, 230), (255, 255, 255))


def of_hex(colour: str) -> RGB:
    return tuple(bytes.fromhex(colour.removeprefix("#")))


def of_kde(value: str) -> RGB:
    return tuple(int(part) for part in value.split(",")[:3])


def as_hex(rgb: Sequence[int]) -> str:
    return "#%02x%02x%02x" % tuple(rgb)


def as_kde(rgb: Sequence[int]) -> str:
    return ",".join(map(str, rgb))


def hls(rgb: Sequence[int]) -> tuple[float, float, float]:
    return colorsys.rgb_to_hls(*(part / 255 for part in rgb))


def of_hls(hue: float, light: float, saturation: float) -> RGB:
    return tuple(round(part * 255) for part in colorsys.hls_to_rgb(hue, light, saturation))


def shade(accent: str, dark: bool) -> RGB:
    """The accent as text or outline: lighter on dark, darker on light (as styles/windows/Looks.qml)"""
    hue, light, saturation = hls(of_hex(accent))
    return of_hls(hue, max(light, 0.65) if dark else min(light, 0.38), saturation)


def text_on(accent: str) -> str:
    red, green, blue = of_hex(accent)
    return "0,0,0" if 0.299 * red + 0.587 * green + 0.114 * blue > 150 else "255,255,255"


def tint(rgb: Sequence[int], accent: str, amount: int) -> RGB:
    """A grey towards the hue of the accent, lightness kept (as shell/pieces/Tint.js)"""
    hue, _, saturation = hls(of_hex(accent))
    return of_hls(hue, hls(rgb)[1], amount / 100 * min(1.0, saturation * 3))


LINEAR_LUT = tuple(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in (v / 255 for v in range(256)))


def luminance(rgb: Sequence[int]) -> float:
    return 0.2126 * LINEAR_LUT[rgb[0]] + 0.7152 * LINEAR_LUT[rgb[1]] + 0.0722 * LINEAR_LUT[rgb[2]]


def contrast(one: Sequence[int], other: Sequence[int]) -> float:
    a, b = luminance(one) + 0.05, luminance(other) + 0.05
    return a / b if a > b else b / a


def readable(rgb: RGB, grounds: Iterable[RGB]) -> RGB:
    """The nearest lightness of a colour that can be read on all these grounds, else the best there is"""
    ground_lums = tuple(luminance(g) + 0.05 for g in grounds)
    if not ground_lums:
        return rgb

    def least(colour: RGB) -> float:
        lum = luminance(colour) + 0.05
        return min(lum / g if lum > g else g / lum for g in ground_lums)

    if least(rgb) >= READABLE:
        return rgb
    hue, light, saturation = hls(rgb)
    best, best_score = rgb, least(rgb)
    for step in range(1, 101):
        for way in (1, -1):
            candidate = of_hls(hue, max(0.0, min(1.0, light + way * step / 100)), saturation)
            score = least(candidate)
            if score >= READABLE:
                return candidate
            if score > best_score:
                best, best_score = candidate, score
    return best


def tinted(scheme: Scheme, accent: str, amount: int) -> Scheme:
    """The grey grounds; text and the selection stay"""

    def value(section: str, key: str, was: str) -> str:
        surface = section == "WM" or (section.startswith("Colors:") and section != "Colors:Selection")
        if not surface or "foreground" in key.lower() or not re.fullmatch(r"\d+,\d+,\d+", was):
            return was
        rgb = of_kde(was)
        return as_kde(tint(rgb, accent, amount)) if max(rgb) - min(rgb) <= MOST_IN_A_GREY else was

    return {section: {key: value(section, key, was) for key, was in keys.items()} for section, keys in scheme.items()}


def accented(scheme: Scheme, accent: str, dark: bool) -> Scheme:
    """Selection, focus, hover and links"""
    line, fill, text = as_kde(shade(accent, dark)), as_kde(of_hex(accent)), text_on(accent)
    outlines = {"DecorationFocus": line, "DecorationHover": line}
    links = {"ForegroundActive": line, "ForegroundLink": line}
    selection = {
        **dict.fromkeys(("BackgroundNormal", "BackgroundAlternate"), fill),
        **dict.fromkeys(("ForegroundNormal", "ForegroundActive", "ForegroundInactive", "ForegroundLink"), text),
    }

    def new(section: str) -> dict[str, str]:
        return {} if not section.startswith("Colors:") else outlines | (selection if section == "Colors:Selection" else links)

    return {section: {key: new(section).get(key, was) for key, was in keys.items()} for section, keys in scheme.items()}


def strong(scheme: Scheme, dark: bool) -> Scheme:
    """High contrast: black and white with one step between (as shell/services/HighContrast.qml)"""
    ground, raised, dim, text = STRONG if dark else [tuple(255 - part for part in step) for step in STRONG]

    def value(section: str, key: str, was: str) -> str:
        if section == "WM":
            return as_kde(ground if key.endswith("Background") else text if key.endswith("Foreground") else of_kde(was)) if re.fullmatch(r"\d+,\d+,\d+", was) else was
        if not section.startswith("Colors:") or section == "Colors:Selection":
            return was
        if key.startswith("Background"):
            return as_kde(raised if key == "BackgroundAlternate" or section == "Colors:Button" else ground)
        if key in ("ForegroundNormal", "ForegroundInactive"):
            return as_kde(text if key == "ForegroundNormal" else dim)
        return as_kde(readable(of_kde(was), (ground, raised))) if key.startswith(("Foreground", "Decoration")) else was

    return {section: {key: value(section, key, was) for key, was in keys.items()} for section, keys in scheme.items()}


def with_readable_text(scheme: Scheme) -> Scheme:
    """Links, visited links and grey text, readable where programs put them"""
    out = {section: dict(keys) for section, keys in scheme.items()}
    for section, keys in scheme.items():
        if section.startswith("Colors:"):
            also = () if section == "Colors:Selection" else ("Colors:View", "Colors:Window")
            grounds = [keys["BackgroundNormal"], keys["BackgroundAlternate"], *(scheme[other]["BackgroundNormal"] for other in also)]
            for key in ("ForegroundLink", "ForegroundVisited", "ForegroundInactive"):
                out[section][key] = as_kde(readable(of_kde(keys[key]), map(of_kde, grounds)))
    return out


def filled(template: str, colours: dict[str, str], dark: bool) -> str:
    """Caelestia's own template for Qt, with the colours the shell has now"""

    def value(match: re.Match[str]) -> str:
        wanted = match[1].strip()
        if wanted.startswith("mode ?"):
            wanted = wanted.removeprefix("mode ? dark=").split(" | ")[0 if dark else 1]
        return as_kde(of_hex(colours[wanted.removesuffix(".hex")])) if wanted.endswith(".hex") else wanted

    return re.sub(r"#?\{\{(.*?)\}\}", value, template)


def kvantum(theme: str, scheme: Scheme) -> str:
    """A Kvantum theme with the links of our colour scheme: it has its own, and they win over the palette"""
    general = ini.read(theme).get("GeneralColors", {})
    named = (general.get(key, "") for key in ("window.color", "base.color", "alt.base.color"))
    grounds = [of_hex(colour[:7]) for colour in named if re.match(r"#[0-9a-fA-F]{6}", colour)] or [of_kde(scheme["Colors:Window"]["BackgroundNormal"])]
    links = {"link.color": "ForegroundLink", "link.visited.color": "ForegroundVisited"}
    return ini.patched(theme, {
        ("GeneralColors", key): as_hex(readable(of_kde(scheme["Colors:View"][role]), grounds)) for key, role in links.items()
    })


def qt6ct(scheme: Scheme) -> str | None:
    """A KDE colour scheme as the palette file of qt6ct; None when a colour is missing"""

    def colour(section: str, key: str) -> str:
        return as_hex(of_kde(scheme[f"Colors:{section}"][key])).replace("#", "#ff")

    try:
        normal = [colour(*role) if role else "#ff000000" for role in QT6CT_ROLES]
        faint = colour("View", "ForegroundInactive")
        unfocused = [colour(*QT6CT_UNFOCUSED[i]) if i in QT6CT_UNFOCUSED else c for i, c in enumerate(normal)]
    except (KeyError, ValueError, TypeError):
        return None
    disabled = [faint if i in QT6CT_TEXT_ROLES else c for i, c in enumerate(normal)]
    lines = (("active", normal), ("disabled", disabled), ("inactive", unfocused))
    return "[ColorScheme]\n" + "".join(f"{name}_colors={', '.join(colours)}\n" for name, colours in lines)


def named(colours: dict[str, str]) -> str:
    return "".join(f"@define-color {name} {value};\n" for name, value in colours.items())


def gtk_tint(accent: str, amount: int, dark: bool) -> str:
    greys = {name: as_hex(tint((pair[0 if dark else 1],) * 3, accent, amount)) for name, pair in GTK_GREYS_ON_DARK_AND_LIGHT.items()}
    return (
        named(greys)
        + f"window, .background {{ background-color: {greys['window_bg_color']}; }}\n"
        + f"headerbar {{ background-color: {greys['headerbar_bg_color']}; background-image: none; }}\n"
    )


def gtk_accent(accent: str, dark: bool, gtk4: bool) -> str:
    """The names themes and libadwaita use, and the controls that have it built in"""
    text = f"rgb({text_on(accent)})"
    trough = "progressbar > trough > progress, scale > trough > highlight" if gtk4 else "progressbar progress, scale highlight"
    return (
        named({
            "accent_color": as_hex(shade(accent, dark)),
            "accent_bg_color": accent,
            "accent_fg_color": text,
            "theme_selected_bg_color": accent,
            "theme_selected_fg_color": text,
        })
        + f"switch:checked, check:checked, radio:checked, button.suggested-action, selection, {trough}"
        + f" {{ background-color: {accent}; color: {text}; }}\n"
    )


def strong_terminal(dark: bool) -> str:
    ground, *_, text = map(as_hex, STRONG if dark else reversed(STRONG))
    return f"background {ground}\nforeground {text}\ncursor {text}\n"


def terminal(theme: str, accent: str, amount: int) -> str | None:
    """A kitty include with the background of the style's theme, tinted"""
    ground = re.search(r"^background\s+#([0-9a-fA-F]{6})", theme, re.M)
    return f"background {as_hex(tint(of_hex(ground[1]), accent, amount))}\n" if ground else None
