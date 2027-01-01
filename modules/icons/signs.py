#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Write the finished line signs that style nothing draws for known programs.

  signs.py UPSTREAM OUT      UPSTREAM holds Arcticons-Linux/ and lawnicons/ at the commits of sources.json

From: https://github.com/Arcticons-Team/Arcticons-Linux (GPL-3.0) and https://github.com/LawnchairLauncher/lawnicons (Apache-2.0)
"""
import json
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

import yaml

HERE = Path(__file__).resolve().parent
SVG = "{http://www.w3.org/2000/svg}"
DRAWN = {"path", "circle", "rect", "ellipse", "line", "polyline", "polygon", "g"}
KEPT = {
    "d", "cx", "cy", "r", "rx", "ry", "x", "y", "x1", "y1", "x2", "y2", "width", "height", "points", "transform",
    "fill", "stroke", "stroke-width", "stroke-linecap", "stroke-linejoin", "fill-rule", "clip-rule",
}
PAINT = ("fill", "stroke", "stroke-width", "stroke-linecap", "stroke-linejoin", "fill-rule")
STROKE = 2.2 / 48
NOT_PROGRAMS = re.compile(r"^(steam_icon_|steam_|lutris_|preferences-|applications-|system-|utilities-|accessories-)")
TOO_COMMON = {"client", "desktop", "scanner", "spot"}
FROM_LAWNICONS = {
    "brave-desktop": "brave", "chatgpt": "chatgpt", "proton-pass": "proton_pass", "proton.vpn.app.gtk": "proton_vpn",
    "proton-vpn-logo": "proton_vpn", "protonvpn-app": "proton_vpn", "davinci-resolve": "davinci", "resolve": "davinci",
    "com.stremio.stremio": "stremio", "stremio": "stremio", "scrcpy": "scrcpy", "scrcpy-console": "scrcpy",
    "sober": "roblox", "vinegar": "roblox", "cloudflare-warp": "cloudflare_one_agent", "warptaskbar": "cloudflare_one_agent",
    "claude": "claude_by_anthropic", "claude-desktop": "claude_by_anthropic", "microsoft-edge": "edge",
}


def plain(name):
    return re.sub(r"^(org|com|io|net|app|dev|de)\.[^.]+\.", "", name.lower())


def shorter(svg):
    """Three places after the point are enough for a drawing 48 wide. What stands before the point may be flags of an arc: never touched"""
    def cut(number):
        whole, places = number[0].split(".")
        return f"{whole}.{min(999, round(float('.' + places) * 1000)):03d}".rstrip("0") if len(places) > 3 else number[0]
    return re.sub(r"\d*\.\d+", lambda n: cut(n) + "0" if cut(n).endswith(".") else cut(n), svg)


def painted_once(svg):
    """What every line of the drawing says alike stands once, at its top"""
    lines = re.findall(r"<(?!/|g\b|svg\b)[^>]*>", svg)
    alike = set.intersection(*[set(re.findall(rf' (?:{"|".join(PAINT)})="[^"]*"', line)) for line in lines])
    if len(lines) < 2:
        return svg
    for words in alike:
        svg = svg.replace(words, "")
    return svg.replace(">", "".join(sorted(alike)) + ">", 1)


def drawing(path):
    root = ET.fromstring(path.read_bytes())
    box = [float(v) for v in (root.get("viewBox") or f"0 0 {root.get('width')} {root.get('height')}").split()]
    rules = {
        name: dict(p.split(":", 1) for p in body.split(";") if ":" in p)
        for style in root.iter(f"{SVG}style")
        for names, body in re.findall(r"([^{}]+)\{([^}]*)\}", style.text or "")
        for name in re.findall(r"\.([\w-]+)", names)
    }

    def look(node, above):
        own = dict(above)
        own |= {k: v for k, v in node.attrib.items() if k in KEPT}
        for name in (node.get("class") or "").split():
            own |= rules.get(name, {})
        own |= dict(p.split(":", 1) for p in (node.get("style") or "").split(";") if ":" in p)
        return {k.strip(): v.strip() for k, v in own.items() if k.strip() in KEPT}

    def write(node, above):
        kind = node.tag.removeprefix(SVG)
        if kind not in DRAWN:
            return ""
        own = look(node, above)
        handed = {k: v for k, v in own.items() if k in PAINT}
        if kind == "g":
            inside = "".join(write(c, handed) for c in node)
            move = f' transform="{own["transform"]}"' if node.get("transform") else ""
            return f"<g{move}>{inside}</g>" if inside else ""
        own["fill"] = "none" if own.get("fill", "#000") == "none" else "INK"
        if own.get("stroke", "none") != "none":
            own |= {"stroke": "INK", "stroke-width": f"{STROKE * box[2]:g}", "stroke-linecap": "round", "stroke-linejoin": "round"}
        else:
            own.pop("stroke-width", None)
        if not node.get("transform"):
            own.pop("transform", None)
        return f"<{kind} " + " ".join(f'{k}="{v}"' for k, v in own.items()) + "/>"

    top = {k: v for k, v in look(root, {}).items() if k in PAINT}
    body = "".join(write(c, top) for c in root)
    return painted_once(shorter(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{" ".join(f"{v:g}" for v in box)}">{body}</svg>'))


def main(upstream, out):
    upstream = Path(upstream)
    linux = {p.stem: p for d in ("arcticons-dark", "icons_linux") for p in sorted((upstream / "Arcticons-Linux" / d).rglob("*.svg"))}
    lawn = {p.stem: p for p in (upstream / "lawnicons" / "svgs").glob("*.svg")}
    hints = json.loads((HERE / "data" / "aliases.json").read_text())["lawnicons"]
    wanted = {plain(k): lawn[v] for k, v in {**hints, **FROM_LAWNICONS}.items() if v in lawn}
    for sign, places in yaml.safe_load((upstream / "Arcticons-Linux" / "mapping.yaml").read_text()).items():
        for place in places or []:
            folder, _, name = place.partition("/")
            if folder == "apps" and str(sign) in linux and not NOT_PROGRAMS.match(name) and plain(name) not in TOO_COMMON:
                wanted.setdefault(plain(name), linux[str(sign)])
    names, signs = {}, {}
    for name, path in sorted(wanted.items()):
        key = f"{path.stem}-{'l' if path in lawn.values() else 'a'}"
        signs[key] = signs.get(key) or drawing(path)
        names[name] = key
    Path(out).write_text(json.dumps({"names": names, "signs": signs}, separators=(",", ":")) + "\n")
    print(len(names), "names,", len(signs), "signs,", Path(out).stat().st_size // 1024, "KB")


if __name__ == "__main__":
    main(*sys.argv[1:])
