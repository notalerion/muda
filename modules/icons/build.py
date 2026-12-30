#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Build and maintain the Muda-Nothing and Muda-Nothing-Light freedesktop icon themes.

Combines free upstream sources pinned in sources.json (monotile/Papirus, dotware,
Arcticons-Linux, Lawnicons), transforms icons through data-driven recipes in
modules/icons/recipes/, caches filtered SVGs by content hash, enforces user
overrides and @apps- precedence, and converts newly installed app icons in <1 s.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from typing import Any

MODULE_DIR = Path(__file__).resolve().parent
REPO_ROOT = MODULE_DIR.parent.parent
if str(MODULE_DIR) not in sys.path:
    sys.path.insert(0, str(MODULE_DIR))


class _Later:
    """filter.py loads numpy and Pillow, which takes 300 ms: only at the first use"""

    def __getattr__(self, name: str) -> Any:
        global F
        import filter as F
        return getattr(F, name)


F = _Later()

SAFE_ICON_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._@+-]*$")
DATA_DIR = MODULE_DIR / "data"
RECIPES_DIR = MODULE_DIR / "recipes"

DARK_THEME = "Muda-Nothing"
LIGHT_THEME = "Muda-Nothing-Light"

CONTEXT_MAP = {
    "actions": "Actions",
    "animations": "Animations",
    "apps": "Applications",
    "categories": "Categories",
    "devices": "Devices",
    "emblems": "Emblems",
    "emotes": "Emotes",
    "mimetypes": "MimeTypes",
    "places": "Places",
    "status": "Status",
}

DOT_SYSTEM_CONTEXTS = {"actions", "animations", "devices", "emblems", "emotes", "status"}


def is_safe_icon_name(name: str) -> bool:
    if not name or ".." in name or "/" in name or "\\" in name:
        return False
    return bool(SAFE_ICON_RE.match(name))


def default_icons_root() -> Path:
    xdg = os.environ.get("XDG_DATA_HOME", "").strip()
    base = Path(xdg) if xdg else (Path.home() / ".local" / "share")
    return base / "muda" / "icons"


def default_cache_dir() -> Path:
    xdg = os.environ.get("XDG_CACHE_HOME", "").strip()
    base = Path(xdg) if xdg else (Path.home() / ".cache")
    return base / "muda" / "icons" / "v1"


def desktop_folder() -> Path:
    """Shortcuts that are only on the desktop have a picture too."""
    try:
        said = subprocess.run(["xdg-user-dir", "DESKTOP"], capture_output=True, text=True, timeout=5).stdout.strip()
    except (OSError, subprocess.SubprocessError):
        said = ""
    return Path(said or Path.home() / "Desktop")


def default_overrides_dir() -> Path:
    xdg = os.environ.get("XDG_CONFIG_HOME", "").strip()
    base = Path(xdg) if xdg else (Path.home() / ".config")
    return base / "muda" / "icons" / "overrides" / "nothing"


def load_json(path: Path) -> dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


# ------------------------------------------------------------------ upstream index

class SourceIndex:
    """Fast lookup index across pinned upstream sources (offline, read-only)."""

    def __init__(self, repo_root: Path = REPO_ROOT, *, prefer_upstream: bool = False) -> None:
        self.repo_root = repo_root
        self.prefer_upstream = prefer_upstream
        self.sources_cfg = load_json(MODULE_DIR / "sources.json")["sources"]
        self.aliases = load_json(DATA_DIR / "aliases.json")
        self.lawn_hints: dict[str, str] = self.aliases.get("lawnicons", {})
        self.sys_aliases: dict[str, list[str]] = self.aliases.get("systemAliases", {})

        self.monotile_dir = self._src_path("monotile")
        self.dotware_dir = self._src_path("dotware")
        self.arcticons_dir = self._src_path("arcticons")
        self.lawnicons_dir = self._src_path("lawnicons")

        self.lawn_svgs: dict[str, Path] = {}
        self.arc_by_ctx: dict[str, dict[str, Path]] = {}
        self.arc_mapping: dict[str, str] = {}
        self.dotware_by_dir: dict[str, dict[str, Path]] = {}
        self.mono_base: dict[str, dict[str, Path]] = {}
        self.mono_dark: dict[str, dict[str, Path]] = {}

        self._build_indices()

    def _src_path(self, key: str) -> Path:
        """Resolve source directory with release-safe priority:
        1. explicit env override MUDA_ICONS_SRC_<KEY>
        2. vendored minimal originals in modules/icons/vendor/<key> (shipped in release)
        3. shared offline release cache build/src/icons/<key>
        4. dev repo upstream/pieces/<key>
        """
        env_key = f"MUDA_ICONS_SRC_{key.upper()}"
        override = os.environ.get(env_key, "").strip()
        if override:
            return Path(override)
        if not self.prefer_upstream:
            vendored = MODULE_DIR / "vendor" / key
            if vendored.is_dir():
                return vendored
            cached = self.repo_root / "build" / "src" / "icons" / key
            if cached.is_dir():
                return cached
        rel = self.sources_cfg[key]["localPath"]
        return self.repo_root / rel

    def _index_svgs(self, directory: Path) -> dict[str, Path]:
        out: dict[str, Path] = {}
        if not directory.is_dir():
            return out
        try:
            for entry in os.scandir(directory):
                if entry.name.endswith(".svg") and (entry.is_file() or entry.is_symlink()):
                    p = Path(entry.path)
                    if p.exists():
                        out[entry.name[:-4]] = p
                        out.setdefault(entry.name[:-4].lower(), p)
        except OSError:
            pass
        return out

    def _build_indices(self) -> None:
        # 1. Lawnicons
        self.lawn_svgs = self._index_svgs(self.lawnicons_dir / "svgs")

        # 2. Arcticons-Linux
        arc_scale = self.arcticons_dir / "arcticons-dark" / "scalable"
        if arc_scale.is_dir():
            for sub in arc_scale.iterdir():
                if sub.is_dir():
                    self.arc_by_ctx[sub.name] = self._index_svgs(sub)
        # Parse mapping.yaml (simple key -> - ctx/name format, stdlib only)
        mp = self.arcticons_dir / "mapping.yaml"
        if mp.is_file():
            cur_glyph = ""
            for line in mp.read_text(encoding="utf-8", errors="ignore").splitlines():
                if not line or line.startswith("#"):
                    continue
                if not line.startswith(" ") and line.endswith(":"):
                    cur_glyph = line[:-1].strip()
                elif line.startswith("- ") and cur_glyph:
                    target = line[2:].strip()
                    if "/" in target:
                        _, icon_name = target.split("/", 1)
                        self.arc_mapping.setdefault(icon_name, cur_glyph)
                        self.arc_mapping.setdefault(icon_name.lower(), cur_glyph)

        # 3. Dotware
        dw_root = self.dotware_dir / "icons" / "nothing-dots"
        if dw_root.is_dir():
            for sub in ("actions", "tray", "places", "settings", "folders", "mimes", "apps"):
                self.dotware_by_dir[sub] = self._index_svgs(dw_root / sub)

        # 4. Monotile-Base (Papirus)
        mb = self.monotile_dir / "base" / "Monotile-Base"
        for rel in (
            "64x64/apps", "64x64/categories", "64x64/devices", "64x64/mimetypes", "64x64/places",
            "24x24/actions", "24x24/status", "24x24/emblems", "24x24/emotes", "24x24/animations",
            "16x16/actions", "16x16/status", "16x16/emblems", "16x16/emotes",
            "16x16/symbolic/actions", "16x16/symbolic/status", "16x16/symbolic/devices",
            "16x16/symbolic/places", "16x16/symbolic/categories", "16x16/symbolic/apps",
            "16x16/symbolic/emblems", "16x16/symbolic/emotes", "16x16/symbolic/mimetypes",
        ):
            self.mono_base[rel] = self._index_svgs(mb / rel)

        md = self.monotile_dir / "base" / "Monotile-Base-Dark"
        for rel in ("16x16/actions", "16x16/panel", "24x24/actions", "24x24/panel"):
            self.mono_dark[rel] = self._index_svgs(md / rel)

    def _candidates(self, name: str) -> list[str]:
        base = name[:-9] if name.endswith("-symbolic") else name
        out: list[str] = [name]
        if base != name:
            out.append(base)
        low = base.lower()
        if low not in out:
            out.append(low)
        # Strip reverse-DNS prefix (org.kde.kate -> kate)
        if "." in base:
            tail = base.rsplit(".", 1)[-1]
            for c in (tail, tail.lower()):
                if c not in out:
                    out.append(c)
        # Underscore & hyphen swaps
        for c in list(out):
            u = c.replace("-", "_")
            if u not in out:
                out.append(u)
            h = c.replace("_", "-")
            if h not in out:
                out.append(h)
        # Explicit alias chains
        for alias in self.sys_aliases.get(name, []) + self.sys_aliases.get(base, []):
            if alias not in out:
                out.append(alias)
        return out

    def find_app_source(self, name: str) -> tuple[Path | None, str]:
        """Return (source_path, provider_tag) for an application icon.
        Priority: lawnicons -> Arcticons-Linux -> Monotile-Base -> system themes."""
        cands = self._candidates(name)

        # 1. Lawnicons (cleanest single-stroke brand marks)
        for c in cands:
            hint = self.lawn_hints.get(c) or self.lawn_hints.get(c.lower())
            if hint and hint in self.lawn_svgs:
                return self.lawn_svgs[hint], "lawnicons"
            if c in self.lawn_svgs:
                return self.lawn_svgs[c], "lawnicons"

        # 2. Arcticons-Linux (clean outlined Linux desktop apps)
        arc_apps = self.arc_by_ctx.get("apps", {})
        arc_all = [arc_apps, self.arc_by_ctx.get("preferences", {}), self.arc_by_ctx.get("categories", {})]
        for c in cands:
            for d in arc_all:
                if c in d:
                    return d[c], "arcticons"
                if c.lower() in d:
                    return d[c.lower()], "arcticons"
            mapped = self.arc_mapping.get(c) or self.arc_mapping.get(c.lower())
            if mapped:
                for d in arc_all:
                    if mapped in d:
                        return d[mapped], "arcticons"
                if mapped in self.lawn_svgs:
                    return self.lawn_svgs[mapped], "lawnicons"

        # 3. Monotile-Base (Papirus 64x64 apps / places / categories / devices)
        for rel in ("64x64/apps", "64x64/categories", "64x64/places", "64x64/devices", "64x64/mimetypes"):
            d = self.mono_base.get(rel, {})
            for c in cands:
                if c in d:
                    return d[c], "monotile"

        # 4. Dotware apps/settings fallback
        for dw_sub in ("apps", "settings", "places", "actions"):
            d = self.dotware_by_dir.get(dw_sub, {})
            for c in cands:
                if c in d:
                    return d[c], "dotware"

        # 5. System installed icon themes (for newly installed / distro apps)
        sys_p = find_system_icon(cands)
        if sys_p is not None:
            return sys_p, "system"

        return None, "none"

    def find_system_dots_source(self, ctx: str, name: str) -> tuple[Path | None, str]:
        """Find best dot-matrix source for a system icon (dotware first, then Monotile/Arcticons)."""
        cands = self._candidates(name)
        dw_order = {
            "actions": ("actions", "settings", "tray", "places"),
            "status": ("tray", "actions", "places", "settings"),
            "categories": ("settings", "actions", "places"),
            "devices": ("places", "actions", "tray", "settings"),
            "places": ("places", "settings", "actions"),
            "emblems": ("actions", "settings", "tray"),
            "emotes": ("actions", "tray"),
            "animations": ("actions", "tray"),
        }.get(ctx, ("actions", "tray", "places", "settings"))

        # 1. Dotware hand-crafted 11x11 dot-matrix icons
        for sub in dw_order:
            d = self.dotware_by_dir.get(sub, {})
            for c in cands:
                for key in (c, f"{c}-symbolic", c.removesuffix("-symbolic")):
                    if key in d:
                        return d[key], "dotware"

        # 2. Monotile-Base-Dark / Monotile-Base symbolic & 24px icons (converted to 11x11 dots!)
        mono_order = {
            "actions": ("24x24/actions", "16x16/symbolic/actions", "16x16/actions"),
            "status": ("24x24/panel", "24x24/status", "16x16/symbolic/status", "16x16/status", "24x24/actions"),
            "devices": ("64x64/devices", "16x16/symbolic/devices", "24x24/actions"),
            "emblems": ("24x24/emblems", "16x16/symbolic/emblems", "16x16/emblems", "24x24/actions"),
            "emotes": ("24x24/emotes", "16x16/symbolic/emotes", "16x16/emotes"),
            "animations": ("24x24/animations", "24x24/actions"),
            "categories": ("64x64/categories", "16x16/symbolic/categories", "64x64/apps"),
            "places": ("16x16/symbolic/places", "64x64/places"),
        }.get(ctx, ("24x24/actions", "24x24/status", "64x64/apps"))

        for rel in mono_order:
            for pool in (self.mono_dark, self.mono_base):
                d = pool.get(rel, {})
                for c in cands:
                    for key in (c, f"{c}-symbolic", c.removesuffix("-symbolic")):
                        if key in d:
                            return d[key], "monotile"

        # 3. Arcticons-Linux
        for arc_ctx in (ctx, "status", "actions", "devices", "places", "preferences", "apps"):
            d = self.arc_by_ctx.get(arc_ctx, {})
            for c in cands:
                if c in d:
                    return d[c], "arcticons"

        # 4. System icon fallback
        sys_p = find_system_icon(cands)
        if sys_p is not None:
            return sys_p, "system"

        return None, "none"

    def find_system_line_source(self, ctx: str, name: str) -> tuple[Path | None, str]:
        """Find crisp plain-line source for 16x16 system icons (Monotile symbolic/actions first)."""
        cands = self._candidates(name)
        mono_order = {
            "actions": ("16x16/symbolic/actions", "16x16/actions", "24x24/actions"),
            "status": ("16x16/symbolic/status", "16x16/panel", "16x16/status", "24x24/status", "16x16/actions"),
            "devices": ("16x16/symbolic/devices", "64x64/devices", "16x16/actions"),
            "emblems": ("16x16/symbolic/emblems", "16x16/emblems", "24x24/emblems"),
            "emotes": ("16x16/symbolic/emotes", "16x16/emotes", "24x24/emotes"),
            "animations": ("24x24/animations", "16x16/symbolic/actions", "16x16/actions"),
            "categories": ("16x16/symbolic/categories", "64x64/categories", "16x16/actions"),
            "places": ("16x16/symbolic/places", "64x64/places"),
            "mimetypes": ("16x16/symbolic/mimetypes", "64x64/mimetypes"),
        }.get(ctx, ("16x16/symbolic/actions", "16x16/actions"))

        for rel in mono_order:
            for pool in (self.mono_dark, self.mono_base):
                d = pool.get(rel, {})
                for c in cands:
                    for key in (f"{c}-symbolic", c, c.removesuffix("-symbolic")):
                        if key in d:
                            return d[key], "monotile"

        # Arcticons
        for arc_ctx in (ctx, "actions", "status", "devices", "places", "apps"):
            d = self.arc_by_ctx.get(arc_ctx, {})
            for c in cands:
                if c in d:
                    return d[c], "arcticons"

        # Dotware fallback if nothing else has it
        return self.find_system_dots_source(ctx, name)

    def find_folder_or_mime_source(self, ctx: str, name: str) -> tuple[Path | None, str]:
        """Find Monotile-Base black folder (for places) or greyscale mimetype SVG."""
        cands = self._candidates(name)
        if ctx == "places":
            places = self.mono_base.get("64x64/places", {})
            if name in ("folder", "folder-blue", "folder-breeze", "folder-default") and "folder-black" in places:
                return places["folder-black"], "monotile-black"
            # Prefer folder-black-* variants as monotile does!
            for c in cands:
                m = re.match(r"^(folder|user)(-.*)?$", c)
                if m:
                    blk = f"{m.group(1)}-black{m.group(2) or ''}"
                    if blk in places:
                        return places[blk], "monotile-black"
                if c in places:
                    return places[c], "monotile"
            # Folder aliases fall back to folder-black
            if name.startswith("folder") and "folder-black" in places:
                return places["folder-black"], "monotile-black"
            # Non-folder places (start-here, network-server, user-bookmarks, user-trash)
            for rel in ("64x64/places", "64x64/devices", "64x64/apps"):
                d = self.mono_base.get(rel, {})
                for c in cands:
                    if c in d:
                        return d[c], "monotile"
        elif ctx == "mimetypes":
            mimes = self.mono_base.get("64x64/mimetypes", {})
            for c in cands:
                if c in mimes:
                    return mimes[c], "monotile"
            # inode-directory -> black folder
            if name == "inode-directory":
                places = self.mono_base.get("64x64/places", {})
                if "folder-black" in places:
                    return places["folder-black"], "monotile-black"
            if "text-x-generic" in mimes:
                return mimes["text-x-generic"], "monotile"
        return self.find_system_line_source(ctx, name)


def find_system_icon(candidates: list[str]) -> Path | None:
    """Locate an icon in standard system themes (hicolor, breeze, Adwaita, pixmaps)."""
    roots = [
        Path("/usr/share/icons/hicolor"),
        Path("/usr/share/icons/breeze-dark"),
        Path("/usr/share/icons/breeze"),
        Path("/usr/share/icons/Adwaita"),
        Path("/usr/share/pixmaps"),
    ]
    subdirs = [
        "scalable/apps", "64x64/apps", "128x128/apps", "48x48/apps", "256x256/apps",
        "apps/48", "apps/64", "apps/32", "scalable/status", "scalable/actions",
        "scalable/places", "scalable/devices", "scalable/mimetypes",
    ]
    for name in candidates:
        if not is_safe_icon_name(name):
            continue
        for r in roots:
            if not r.is_dir():
                continue
            if r.name == "pixmaps":
                for ext in (".svg", ".png"):
                    p = r / f"{name}{ext}"
                    if p.is_file():
                        return p
                continue
            for sd in subdirs:
                base = r / sd
                if not base.is_dir():
                    continue
                for ext in (".svg", ".png"):
                    p = base / f"{name}{ext}"
                    if p.is_file():
                        return p
    return None


# ------------------------------------------------------------------ job worker

def _fallback_svg_for_recipe(recipe: dict[str, Any], target_size: int | None) -> str:
    """Guaranteed-valid monochrome fallback SVG when an untrusted/corrupt source icon fails."""
    canvas = int(recipe.get("canvas", 48))
    sym = recipe.get("symbol", {})
    ink = sym.get("ink", "#f2f2f2")
    tile = recipe.get("tile")
    if tile:
        t_svg = F._tile_svg(tile, float(canvas))
        c = canvas / 2.0
        r = canvas * 0.22
        return (
            f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {canvas} {canvas}" '
            f'width="{canvas}" height="{canvas}">{t_svg}'
            f'<rect x="{c - r:.2f}" y="{c - r:.2f}" width="{2 * r:.2f}" height="{2 * r:.2f}" '
            f'rx="3" fill="none" stroke="{ink}" stroke-width="2.00"/></svg>\n'
        )
    sz = target_size or canvas
    if recipe.get("mode") == "system-dots" and sz >= 24:
        vb, pitch, off, rad = (32, 3, 1, 1.15) if sz >= 32 else (24, 2, 2, 0.85)
        pts = [(5, 5), (4, 5), (6, 5), (5, 4), (5, 6)]
        dots = "".join(f'<circle cx="{x * pitch + off}" cy="{y * pitch + off}" r="{rad:.2f}"/>' for x, y in pts)
        return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {vb} {vb}" width="{vb}" height="{vb}"><g fill="{ink}">{dots}</g></svg>\n'
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {sz} {sz}" width="{sz}" height="{sz}">'
        f'<circle cx="{sz / 2:.1f}" cy="{sz / 2:.1f}" r="{sz * 0.28:.2f}" fill="none" stroke="{ink}" stroke-width="1.5"/></svg>\n'
    )


def _run_filter_job(job: tuple[str, str, int | None, bool, int | None, str | None]) -> tuple[str, str, str | None]:
    src_str, recipe_name, target_size, urgent, grid_override, cache_str = job
    rec = F.load_recipe(recipe_name, recipes_dir=RECIPES_DIR)
    try:
        svg = F.filter_icon(
            Path(src_str),
            rec,
            target_size=target_size,
            urgent=urgent,
            grid_override=grid_override,
            cache_dir=Path(cache_str) if cache_str else None,
            recipes_dir=RECIPES_DIR,
        )
        return src_str, svg, None
    except Exception as exc:
        warn = f"skipped corrupt/unsafe icon {src_str}: {exc}"
        return src_str, _fallback_svg_for_recipe(rec, target_size), warn


def atomic_write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.is_symlink():
        path.unlink()
    elif path.is_file():
        try:
            if path.read_text(encoding="utf-8") == text:
                return
        except OSError:
            pass
    fd, tmp = tempfile.mkstemp(prefix=".muda-ic-", suffix=".tmp", dir=str(path.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(text)
        os.replace(tmp, path)
    except Exception:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


def atomic_symlink(link_path: Path, target_rel: str) -> None:
    link_path.parent.mkdir(parents=True, exist_ok=True)
    if link_path.is_symlink():
        if os.readlink(link_path) == target_rel:
            return
        link_path.unlink()
    elif link_path.exists():
        link_path.unlink()
    os.symlink(target_rel, link_path)


def write_index_theme(theme_dir: Path, *, name: str, comment: str, inherits: str) -> None:
    dirs: list[tuple[str, str, int, str, int | None, int | None, int | None]] = []
    for ctx, fdo_ctx in CONTEXT_MAP.items():
        dirs.append((f"16x16/{ctx}", fdo_ctx, 16, "Fixed", None, None, None))
    for ctx, fdo_ctx in CONTEXT_MAP.items():
        dirs.append((f"22x22/{ctx}", fdo_ctx, 22, "Fixed", None, None, None))
    for ctx, fdo_ctx in CONTEXT_MAP.items():
        dirs.append((f"24x24/{ctx}", fdo_ctx, 24, "Fixed", None, None, None))
    for ctx, fdo_ctx in CONTEXT_MAP.items():
        dirs.append((f"32x32/{ctx}", fdo_ctx, 32, "Fixed", None, None, None))
    for ctx, fdo_ctx in CONTEXT_MAP.items():
        dirs.append((f"scalable/{ctx}", fdo_ctx, 48, "Scalable", 36, 512, None))

    lines = [
        "[Icon Theme]",
        f"Name={name}",
        f"Comment={comment}",
        f"Inherits={inherits}",
        "Example=folder",
        f"Directories={','.join(d[0] for d in dirs)}",
        "",
    ]
    for path_rel, fdo_ctx, size, dtype, min_s, max_s, thresh in dirs:
        lines.append(f"[{path_rel}]")
        lines.append(f"Context={fdo_ctx}")
        lines.append(f"Size={size}")
        lines.append(f"Type={dtype}")
        if min_s is not None:
            lines.append(f"MinSize={min_s}")
        if max_s is not None:
            lines.append(f"MaxSize={max_s}")
        if thresh is not None:
            lines.append(f"Threshold={thresh}")
        lines.append("")

    atomic_write(theme_dir / "index.theme", "\n".join(lines))


def parse_per_app_overrides(raw: str | dict[str, str] | None) -> dict[str, str]:
    if not raw:
        return {}
    if isinstance(raw, dict):
        return {str(k).strip(): str(v).strip().lower() for k, v in raw.items() if str(k).strip()}
    s = str(raw).strip()
    if not s:
        return {}
    if s.startswith("{"):
        try:
            obj = json.loads(s)
            if isinstance(obj, dict):
                return {str(k).strip(): str(v).strip().lower() for k, v in obj.items()}
        except json.JSONDecodeError:
            return {}
    out: dict[str, str] = {}
    for item in re.split(r"[,;\n]+", s):
        if "=" in item:
            k, v = item.split("=", 1)
            k, v = k.strip(), v.strip().lower()
            if k and v in ("line", "dots", "original"):
                out[k] = v
    return out


def find_user_override(overrides_dir: Path | None, icon_name: str) -> Path | None:
    if not overrides_dir or not overrides_dir.is_dir() or not is_safe_icon_name(icon_name):
        return None
    for ext in (".svg", ".png"):
        p = overrides_dir / f"{icon_name}{ext}"
        if p.is_file():
            return p
    return None


def parse_desktop_file(path: Path) -> tuple[str, str] | None:
    """Safely extract (desktop_id, icon_name) from a .desktop file without executing anything."""
    try:
        text = path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return None
    in_entry = False
    icon = ""
    no_display = False
    for line in text.splitlines():
        s = line.strip()
        if not s or s.startswith("#"):
            continue
        if s.startswith("["):
            in_entry = (s == "[Desktop Entry]")
            continue
        if not in_entry or "=" not in s:
            continue
        k, v = s.split("=", 1)
        k = k.strip()
        v = v.strip()
        if k == "Icon":
            icon = v
        elif k == "NoDisplay" and v.lower() == "true":
            no_display = True
    if no_display or not icon:
        return None
    return path.stem, icon


def discover_desktop_icons(dirs: list[Path]) -> list[tuple[str, str]]:
    out: list[tuple[str, str]] = []
    seen: set[str] = set()
    for d in dirs:
        if not d.is_dir():
            continue
        for p in sorted(d.glob("*.desktop")):
            parsed = parse_desktop_file(p)
            if not parsed:
                continue
            did, icon = parsed
            if did not in seen:
                seen.add(did)
                out.append((did, icon))
    return out


# ------------------------------------------------------------------ theme builder

def _write_icon_file(dest: Path, src_or_svg: Path | str) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    if isinstance(src_or_svg, Path):
        if dest.is_symlink():
            dest.unlink()
        shutil.copy2(src_or_svg, dest)
    else:
        atomic_write(dest, src_or_svg)


def _apply_override_to_theme(theme_dir: Path, ctx: str, name: str, override_path: Path) -> None:
    ext = override_path.suffix.lower()
    if ext not in (".svg", ".png"):
        return
    # Remove any conflicting extension
    other = ".png" if ext == ".svg" else ".svg"
    for sz in ("16x16", "24x24", "32x32", "scalable"):
        old = theme_dir / sz / ctx / f"{name}{other}"
        if old.is_symlink() or old.exists():
            old.unlink()
        _write_icon_file(theme_dir / sz / ctx / f"{name}{ext}", override_path)


def build_themes(
    out_dir: Path,
    *,
    app_style: str = "line",
    dot_density: int = 24,
    per_app_overrides: dict[str, str] | None = None,
    overrides_dir: Path | None = None,
    cache_dir: Path | None = None,
    desktop_dirs: list[Path] | None = None,
    workers: int | None = None,
    repo_root: Path = REPO_ROOT,
) -> dict[str, Any]:
    """Build Muda-Nothing and Muda-Nothing-Light in out_dir."""
    t0 = time.perf_counter()
    out_dir.mkdir(parents=True, exist_ok=True)
    if cache_dir is not None:
        cache_dir.mkdir(parents=True, exist_ok=True)
    per_app = per_app_overrides or {}

    idx = SourceIndex(repo_root=repo_root)
    fdo = load_json(DATA_DIR / "freedesktop-standard.json")["contexts"]
    fixture_apps = load_json(DATA_DIR / "common-apps-150.json")["apps"]

    # Collect target icon names per context
    targets: dict[str, set[str]] = {c: set(names) for c, names in fdo.items()}

    # Add all 150 common fixture apps (+ desktop IDs if safe)
    app_aliases: dict[str, str] = {}  # alias_name -> canonical_icon_name
    for entry in fixture_apps:
        ic = entry["icon"]
        did = entry["id"]
        if is_safe_icon_name(ic):
            targets["apps"].add(ic)
        if is_safe_icon_name(did) and did != ic:
            app_aliases[did] = ic

    # Add @apps- nothing.json icons so role icons always resolve inside Muda-Nothing
    apps_nothing = repo_root / "modules" / "apps" / "styles" / "nothing.json"
    if apps_nothing.is_file():
        adata = load_json(apps_nothing)
        for role in (adata.get("roles") or {}).values():
            ric = (role.get("icon") or "").strip()
            if ric and is_safe_icon_name(ric):
                targets["apps"].add(ric)

    # Add all dotware tray, actions, and settings icons for complete panel/menu coverage
    for name in idx.dotware_by_dir.get("tray", {}):
        if is_safe_icon_name(name) and not name.endswith("-symbolic"):
            targets["status"].add(name)
    for name in idx.dotware_by_dir.get("actions", {}):
        if is_safe_icon_name(name) and not name.endswith("-symbolic") and name not in targets["apps"]:
            targets["actions"].add(name)
    for name in idx.dotware_by_dir.get("settings", {}):
        if is_safe_icon_name(name) and not name.endswith("-symbolic") and name.startswith("applications-"):
            targets["categories"].add(name)

    # Add all black folder variants from Monotile-Base + Dolphin folder names so Dolphin never shows blue folders
    for name in idx.mono_base.get("64x64/places", {}):
        if name.startswith("folder-black-"):
            canon = "folder-" + name[len("folder-black-"):]
            if is_safe_icon_name(canon):
                targets["places"].add(canon)
    for dolphin_folder in (
        "folder", "folder-open", "folder-blue", "folder-breeze", "folder-default",
        "folder-home", "folder-desktop", "folder-downloads", "folder-network",
        "folder-root", "folder-locked", "folder-tar", "folder-txt", "folder-html",
        "folder-image", "folder-sound", "folder-video", "folder-temp",
        "folder-important", "folder-bookmark", "folder-favorites", "folder-activities",
        "folder-cloud", "folder-git", "folder-development", "folder-games",
        "inode-directory",
    ):
        targets["places"].add(dolphin_folder)
    targets["mimetypes"].add("inode-directory")

    # Optional installed desktop entries (runtime, never committed)
    extra_abs_icons: dict[str, Path] = {}
    if desktop_dirs:
        for did, icon in discover_desktop_icons(desktop_dirs):
            if os.path.isabs(icon):
                p = Path(icon)
                if p.is_file() and is_safe_icon_name(did):
                    targets["apps"].add(did)
                    extra_abs_icons[did] = p
            elif is_safe_icon_name(icon):
                targets["apps"].add(icon)
                if is_safe_icon_name(did) and did != icon:
                    app_aliases[did] = icon

    # Prepare both theme directories
    dark_dir = out_dir / DARK_THEME
    light_dir = out_dir / LIGHT_THEME
    for tdir in (dark_dir, light_dir):
        for sz in ("16x16", "24x24", "32x32", "scalable"):
            for ctx in CONTEXT_MAP:
                (tdir / sz / ctx).mkdir(parents=True, exist_ok=True)
        # 22x22 symlinks directly to 24x24 so KDE/GTK 22px icons get crisp dot-matrix
        l22 = tdir / "22x22"
        if l22.is_dir() and not l22.is_symlink():
            shutil.rmtree(l22)
        atomic_symlink(l22, "24x24")

    # Build deduplicated filter job queue: (src_str, recipe_name, target_size, urgent, grid_override, cache_str)
    # and plan mapping: (variant, sz_dir, ctx, icon_name) -> job_key | ("copy", Path) | ("missing", "")
    JobKey = tuple[str, str, int | None, bool, int | None, str | None]
    jobs: set[JobKey] = set()
    writes: list[tuple[Path, str, str, str, JobKey]] = []  # (theme_dir, sz, ctx, name, job_key)
    copies: list[tuple[Path, str, str, str, Path]] = []
    symbolic_links: list[tuple[Path, str, str, str]] = []
    missing: list[tuple[str, str]] = []
    cache_str = str(cache_dir) if cache_dir else None

    for ctx, names in sorted(targets.items()):
        for name in sorted(names):
            # User hand-picked override ALWAYS wins verbatim!
            uov = find_user_override(overrides_dir, name)
            if uov is not None:
                for tdir in (dark_dir, light_dir):
                    _apply_override_to_theme(tdir, ctx, name, uov)
                continue

            urgent = F.is_urgent_icon_name(name)

            if ctx == "apps":
                eff_mode = per_app.get(name, app_style)
                src = extra_abs_icons.get(name)
                if src is None:
                    src, _ = idx.find_app_source(name)
                if src is None:
                    # Fallback to generic app glyph inside upstream packs (never fail)
                    src, _ = idx.find_system_line_source("categories", "applications-other")
                if src is None:
                    missing.append((ctx, name))
                    continue
                if eff_mode == "original":
                    for tdir in (dark_dir, light_dir):
                        _apply_override_to_theme(tdir, ctx, name, src)
                    continue

                for tdir, suffix in ((dark_dir, ""), (light_dir, "-light")):
                    line_rec = f"nothing-line{suffix}"
                    dots_rec = f"nothing-dots{suffix}"
                    main_rec = dots_rec if eff_mode == "dots" else line_rec
                    g_ov = dot_density if eff_mode == "dots" else None

                    # 16x16 is ALWAYS line (below 24px dots turn to mush)
                    j16: JobKey = (str(src), line_rec, 16, False, None, cache_str)
                    jmain: JobKey = (str(src), main_rec, 48, False, g_ov, cache_str)
                    jobs.add(j16)
                    jobs.add(jmain)
                    writes.append((tdir, "16x16", ctx, name, j16))
                    writes.append((tdir, "scalable", ctx, name, jmain))
                    # 24x24 & 32x32 share the scalable app tile (or 24/32 dot tile)
                    if eff_mode == "dots":
                        j24: JobKey = (str(src), dots_rec, 24, False, dot_density, cache_str)
                        jobs.add(j24)
                        writes.append((tdir, "24x24", ctx, name, j24))
                    else:
                        writes.append((tdir, "24x24", ctx, name, jmain))
                    writes.append((tdir, "32x32", ctx, name, jmain))

            elif ctx in ("places", "mimetypes"):
                src, _ = idx.find_folder_or_mime_source(ctx, name)
                if src is None:
                    missing.append((ctx, name))
                    continue
                src16, _ = idx.find_system_line_source(ctx, name)
                src16 = src16 or src
                for tdir, suffix in ((dark_dir, ""), (light_dir, "-light")):
                    gs_rec = f"nothing-greyscale{suffix}"
                    ln_rec = f"nothing-system-line{suffix}"
                    jgs: JobKey = (str(src), gs_rec, 64, False, None, cache_str)
                    j16: JobKey = (str(src16), ln_rec, 16, False, None, cache_str)
                    jobs.add(jgs)
                    jobs.add(j16)
                    writes.append((tdir, "16x16", ctx, name, j16))
                    writes.append((tdir, "24x24", ctx, name, jgs))
                    writes.append((tdir, "32x32", ctx, name, jgs))
                    writes.append((tdir, "scalable", ctx, name, jgs))
                    symbolic_links.append((tdir, "16x16", ctx, name))
                    symbolic_links.append((tdir, "24x24", ctx, name))
                    symbolic_links.append((tdir, "32x32", ctx, name))
                    symbolic_links.append((tdir, "scalable", ctx, name))

            elif ctx == "categories":
                src_dots, _ = idx.find_system_dots_source(ctx, name)
                src_line, _ = idx.find_system_line_source(ctx, name)
                src_dots = src_dots or src_line
                src_line = src_line or src_dots
                if src_dots is None:
                    missing.append((ctx, name))
                    continue
                for tdir, suffix in ((dark_dir, ""), (light_dir, "-light")):
                    j16: JobKey = (str(src_line), f"nothing-system-line{suffix}", 16, False, None, cache_str)
                    j24: JobKey = (str(src_dots), f"nothing-system-dots{suffix}", 24, False, None, cache_str)
                    j32: JobKey = (str(src_dots), f"nothing-system-dots{suffix}", 32, False, None, cache_str)
                    jtile: JobKey = (str(src_line), f"nothing-line{suffix}", 48, False, None, cache_str)
                    for j in (j16, j24, j32, jtile):
                        jobs.add(j)
                    writes.append((tdir, "16x16", ctx, name, j16))
                    writes.append((tdir, "24x24", ctx, name, j24))
                    writes.append((tdir, "32x32", ctx, name, j32))
                    writes.append((tdir, "scalable", ctx, name, jtile))
                    for sz in ("16x16", "24x24", "32x32", "scalable"):
                        symbolic_links.append((tdir, sz, ctx, name))

            else:
                # System contexts: actions, status, devices, emblems, emotes, animations
                src_dots, _ = idx.find_system_dots_source(ctx, name)
                src_line, _ = idx.find_system_line_source(ctx, name)
                src_dots = src_dots or src_line
                src_line = src_line or src_dots
                if src_dots is None:
                    missing.append((ctx, name))
                    continue
                for tdir, suffix in ((dark_dir, ""), (light_dir, "-light")):
                    j16: JobKey = (str(src_line), f"nothing-system-line{suffix}", 16, urgent, None, cache_str)
                    j24: JobKey = (str(src_dots), f"nothing-system-dots{suffix}", 24, urgent, None, cache_str)
                    j32: JobKey = (str(src_dots), f"nothing-system-dots{suffix}", 32, urgent, None, cache_str)
                    for j in (j16, j24, j32):
                        jobs.add(j)
                    writes.append((tdir, "16x16", ctx, name, j16))
                    writes.append((tdir, "24x24", ctx, name, j24))
                    writes.append((tdir, "32x32", ctx, name, j32))
                    writes.append((tdir, "scalable", ctx, name, j32))
                    for sz in ("16x16", "24x24", "32x32", "scalable"):
                        symbolic_links.append((tdir, sz, ctx, name))

    # Execute all unique filter jobs in parallel using forked processes (true multi-core parallelism
    # for Pillow/numpy/XML + subprocesses, and safe from stdin under Python 3.14).
    max_w = workers or min(8, os.cpu_count() or 4)
    results: dict[JobKey, str] = {}
    warnings: list[str] = []
    job_list = sorted(jobs)
    if max_w > 1 and len(job_list) > 8:
        import concurrent.futures as cf
        import multiprocessing as mp
        ctx = mp.get_context("fork")
        with cf.ProcessPoolExecutor(max_workers=max_w, mp_context=ctx) as ex:
            for jkey, (_, svg, warn) in zip(job_list, ex.map(_run_filter_job, job_list, chunksize=16)):
                results[jkey] = svg
                if warn:
                    warnings.append(warn)
                    print(f"WARN: {warn}", file=sys.stderr)
    else:
        for jkey in job_list:
            _, svg, warn = _run_filter_job(jkey)
            results[jkey] = svg
            if warn:
                warnings.append(warn)
                print(f"WARN: {warn}", file=sys.stderr)

    # Write files cleanly
    for tdir, sz, ctx, name, jkey in writes:
        atomic_write(tdir / sz / ctx / f"{name}.svg", results[jkey])

    for tdir, sz, ctx, name, src_p in copies:
        _write_icon_file(tdir / sz / ctx / f"{name}{src_p.suffix}", src_p)

    # Create -symbolic symlinks for system contexts
    for tdir, sz, ctx, name in symbolic_links:
        if not name.endswith("-symbolic"):
            sym_path = tdir / sz / ctx / f"{name}-symbolic.svg"
            if not sym_path.exists():
                atomic_symlink(sym_path, f"{name}.svg")

    # Create app desktop-ID symlinks
    for alias_name, target_name in sorted(app_aliases.items()):
        for tdir in (dark_dir, light_dir):
            for sz in ("16x16", "24x24", "32x32", "scalable"):
                src_svg = tdir / sz / "apps" / f"{target_name}.svg"
                src_png = tdir / sz / "apps" / f"{target_name}.png"
                if src_svg.exists():
                    atomic_symlink(tdir / sz / "apps" / f"{alias_name}.svg", f"{target_name}.svg")
                elif src_png.exists():
                    atomic_symlink(tdir / sz / "apps" / f"{alias_name}.png", f"{target_name}.png")

    # Write index.theme files (inherit a normal theme so any obscure missing icon still shows)
    write_index_theme(
        dark_dir,
        name=DARK_THEME,
        comment="Nothing-inspired monochrome and dot-matrix icon theme (dark)",
        inherits="breeze-dark,Adwaita,hicolor",
    )
    write_index_theme(
        light_dir,
        name=LIGHT_THEME,
        comment="Nothing-inspired monochrome and dot-matrix icon theme (light)",
        inherits="breeze,Adwaita,hicolor",
    )

    # Refresh GTK icon cache if installed
    if shutil.which("gtk-update-icon-cache"):
        for tdir in (dark_dir, light_dir):
            subprocess.run(
                ["gtk-update-icon-cache", "-f", "-q", "-t", str(tdir)],
                check=False,
                capture_output=True,
                timeout=10,
            )

    dt = time.perf_counter() - t0
    return {
        "dark": str(dark_dir),
        "light": str(light_dir),
        "uniqueJobs": len(job_list),
        "written": len(writes),
        "missing": missing,
        "warnings": warnings,
        "elapsedSec": round(dt, 3),
    }


def vendor_needed_sources(dest: Path, *, repo_root: Path = REPO_ROOT) -> dict[str, Any]:
    """Copy ONLY the needed upstream SVG originals into modules/icons/vendor/ so an
    installed release works 100% offline without upstream/ (tiny footprint vs 190 MB)."""
    idx = SourceIndex(repo_root=repo_root, prefer_upstream=True)
    fdo = load_json(DATA_DIR / "freedesktop-standard.json")["contexts"]
    fixture_apps = load_json(DATA_DIR / "common-apps-150.json")["apps"]

    targets: dict[str, set[str]] = {c: set(names) for c, names in fdo.items()}
    for entry in fixture_apps:
        if is_safe_icon_name(entry["icon"]):
            targets["apps"].add(entry["icon"])
    apps_nothing = repo_root / "modules" / "apps" / "styles" / "nothing.json"
    if apps_nothing.is_file():
        for role in (load_json(apps_nothing).get("roles") or {}).values():
            ric = (role.get("icon") or "").strip()
            if ric and is_safe_icon_name(ric):
                targets["apps"].add(ric)
    for name in idx.dotware_by_dir.get("tray", {}):
        if is_safe_icon_name(name) and not name.endswith("-symbolic"):
            targets["status"].add(name)
    for name in idx.dotware_by_dir.get("actions", {}):
        if is_safe_icon_name(name) and not name.endswith("-symbolic") and name not in targets["apps"]:
            targets["actions"].add(name)
    for name in idx.dotware_by_dir.get("settings", {}):
        if is_safe_icon_name(name) and not name.endswith("-symbolic") and name.startswith("applications-"):
            targets["categories"].add(name)
    for name in idx.mono_base.get("64x64/places", {}):
        if name.startswith("folder-black-"):
            canon = "folder-" + name[len("folder-black-"):]
            if is_safe_icon_name(canon):
                targets["places"].add(canon)
    for df in ("folder", "folder-open", "folder-blue", "folder-breeze", "folder-default", "inode-directory"):
        targets["places"].add(df)
    targets["mimetypes"].add("inode-directory")

    needed_paths: set[Path] = set()
    for ctx, names in targets.items():
        for name in names:
            if ctx == "apps":
                p, _ = idx.find_app_source(name)
                if p:
                    needed_paths.add(p)
            elif ctx in ("places", "mimetypes"):
                p, _ = idx.find_folder_or_mime_source(ctx, name)
                p16, _ = idx.find_system_line_source(ctx, name)
                if p:
                    needed_paths.add(p)
                if p16:
                    needed_paths.add(p16)
            else:
                pd, _ = idx.find_system_dots_source(ctx, name)
                pl, _ = idx.find_system_line_source(ctx, name)
                if pd:
                    needed_paths.add(pd)
                if pl:
                    needed_paths.add(pl)

    src_roots = {
        "monotile": (repo_root / idx.sources_cfg["monotile"]["localPath"]).resolve(),
        "dotware": (repo_root / idx.sources_cfg["dotware"]["localPath"]).resolve(),
        "arcticons": (repo_root / idx.sources_cfg["arcticons"]["localPath"]).resolve(),
        "lawnicons": (repo_root / idx.sources_cfg["lawnicons"]["localPath"]).resolve(),
    }

    copied = 0
    total_bytes = 0
    dest.mkdir(parents=True, exist_ok=True)
    for p in sorted(needed_paths):
        # Preserve symlink name if symlink inside same pack, copying real bytes
        try:
            p_abs = p.resolve()
        except OSError:
            continue
        matched_key = None
        rel_path = None
        for key, sroot in src_roots.items():
            try:
                rel_path = p.relative_to(repo_root / idx.sources_cfg[key]["localPath"])
                matched_key = key
                break
            except ValueError:
                try:
                    rel_path = p_abs.relative_to(sroot)
                    matched_key = key
                    break
                except ValueError:
                    continue
        if not matched_key or rel_path is None:
            continue
        out_p = dest / matched_key / rel_path
        out_p.parent.mkdir(parents=True, exist_ok=True)
        data = p_abs.read_bytes()
        out_p.write_bytes(data)
        copied += 1
        total_bytes += len(data)

    # Copy mapping.yaml for Arcticons if present so mapping lookup still works offline
    arc_map = src_roots["arcticons"] / "mapping.yaml"
    if arc_map.is_file():
        dst_map = dest / "arcticons" / "mapping.yaml"
        dst_map.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(arc_map, dst_map)
        total_bytes += arc_map.stat().st_size

    return {"files": copied, "bytes": total_bytes, "megabytes": round(total_bytes / (1024 * 1024), 2), "dest": str(dest)}


# ------------------------------------------------------------------ single-icon fast conversion (<1 s)

def convert_one(
    target: str,
    out_dir: Path,
    *,
    app_style: str = "line",
    dot_density: int = 24,
    per_app_overrides: dict[str, str] | None = None,
    overrides_dir: Path | None = None,
    cache_dir: Path | None = None,
    source_override: Path | None = None,
    repo_root: Path = REPO_ROOT,
) -> dict[str, Any]:
    """Convert one newly installed app icon (or .desktop file) in under 1 second."""
    t0 = time.perf_counter()
    desktop_id: str | None = None
    icon_name = target
    p = Path(target)
    if p.suffix == ".desktop" and p.is_file():
        parsed = parse_desktop_file(p)
        if not parsed:
            raise ValueError(f"No Icon= entry in {p}")
        desktop_id, icon_name = parsed

    abs_src: Path | None = source_override
    if os.path.isabs(icon_name):
        cand = Path(icon_name)
        if not cand.is_file():
            raise FileNotFoundError(f"Icon file not found: {cand}")
        abs_src = cand
        icon_name = desktop_id or cand.stem

    if not is_safe_icon_name(icon_name):
        raise ValueError(f"Unsafe icon name: {icon_name!r}")

    dark_dir = out_dir / DARK_THEME
    light_dir = out_dir / LIGHT_THEME
    for tdir in (dark_dir, light_dir):
        for sz in ("16x16", "24x24", "32x32", "scalable"):
            (tdir / sz / "apps").mkdir(parents=True, exist_ok=True)

    # Check hand-picked user override first
    uov = find_user_override(overrides_dir, icon_name)
    if uov is not None:
        for tdir in (dark_dir, light_dir):
            _apply_override_to_theme(tdir, "apps", icon_name, uov)
        return {"icon": icon_name, "source": str(uov), "mode": "user-override", "elapsedMs": round((time.perf_counter() - t0) * 1000, 1)}

    src = abs_src
    provider = "explicit"
    if src is None:
        idx = SourceIndex(repo_root=repo_root)
        src, provider = idx.find_app_source(icon_name)
        if src is None:
            src, provider = idx.find_system_line_source("categories", "applications-other")
    if src is None:
        raise FileNotFoundError(f"No icon source found for {icon_name!r}")

    per_app = per_app_overrides or {}
    eff_mode = per_app.get(icon_name, app_style)
    if eff_mode == "original":
        for tdir in (dark_dir, light_dir):
            _apply_override_to_theme(tdir, "apps", icon_name, src)
        return {"icon": icon_name, "source": str(src), "mode": "original", "elapsedMs": round((time.perf_counter() - t0) * 1000, 1)}

    for tdir, suffix in ((dark_dir, ""), (light_dir, "-light")):
        line_rec = F.load_recipe(f"nothing-line{suffix}", recipes_dir=RECIPES_DIR)
        svg16 = F.filter_icon(src, line_rec, target_size=16, cache_dir=cache_dir, recipes_dir=RECIPES_DIR)
        atomic_write(tdir / "16x16" / "apps" / f"{icon_name}.svg", svg16)

        if eff_mode == "dots":
            dots_rec = F.load_recipe(f"nothing-dots{suffix}", recipes_dir=RECIPES_DIR)
            svg_main = F.filter_icon(src, dots_rec, target_size=48, grid_override=dot_density, cache_dir=cache_dir, recipes_dir=RECIPES_DIR)
        else:
            svg_main = svg16
        for sz in ("24x24", "32x32", "scalable"):
            atomic_write(tdir / sz / "apps" / f"{icon_name}.svg", svg_main)
        if desktop_id and desktop_id != icon_name and is_safe_icon_name(desktop_id):
            for sz in ("16x16", "24x24", "32x32", "scalable"):
                atomic_symlink(tdir / sz / "apps" / f"{desktop_id}.svg", f"{icon_name}.svg")

    dt_ms = round((time.perf_counter() - t0) * 1000, 1)
    return {"icon": icon_name, "provider": provider, "source": str(src), "mode": eff_mode, "elapsedMs": dt_ms}


# ------------------------------------------------------------------ strict theme resolver (no fallback)

_INDEX_CACHE: dict[tuple[str, int], list[tuple[str, int, str, int, int, int]]] = {}


def _load_theme_dirs(theme_dir: Path) -> list[tuple[str, int, str, int, int, int]] | None:
    idx_file = theme_dir / "index.theme"
    try:
        mtime_ns = idx_file.stat().st_mtime_ns
    except OSError:
        return None
    ckey = (str(theme_dir), mtime_ns)
    cached = _INDEX_CACHE.get(ckey)
    if cached is not None:
        return cached
    import configparser
    cp = configparser.ConfigParser(interpolation=None)
    cp.optionxform = str  # preserve case
    cp.read(idx_file, encoding="utf-8")
    if "Icon Theme" not in cp:
        return None
    raw_dirs = [d.strip() for d in cp["Icon Theme"].get("Directories", "").split(",") if d.strip()]
    parsed: list[tuple[str, int, str, int, int, int]] = []
    for d in raw_dirs:
        if d not in cp:
            continue
        sec = cp[d]
        dsize = int(sec.get("Size", "48"))
        dtype = sec.get("Type", "Threshold")
        min_s = int(sec.get("MinSize", str(dsize)))
        max_s = int(sec.get("MaxSize", str(dsize)))
        thresh = int(sec.get("Threshold", "2"))
        parsed.append((d, dsize, dtype, min_s, max_s, thresh))
    _INDEX_CACHE[ckey] = parsed
    return parsed


def resolve_in_theme(theme_dir: Path, icon_name: str, size: int = 48) -> Path | None:
    """Resolve icon_name strictly inside theme_dir (NOT Inherits) per freedesktop spec."""
    if not is_safe_icon_name(icon_name):
        return None
    parsed_dirs = _load_theme_dirs(theme_dir)
    if not parsed_dirs:
        return None

    exact: list[Path] = []
    near: list[tuple[int, Path]] = []
    for d, dsize, dtype, min_s, max_s, thresh in parsed_dirs:
        found: Path | None = None
        for ext in (".svg", ".png"):
            cand = theme_dir / d / f"{icon_name}{ext}"
            if cand.exists():
                found = cand
                break
        if found is None:
            continue

        if dtype == "Fixed":
            matches = (dsize == size)
        elif dtype in ("Scaled", "Scalable"):
            matches = (min_s <= size <= max_s)
        else:
            matches = abs(dsize - size) <= thresh

        if matches:
            exact.append(found)
        else:
            dist = 0 if (min_s <= size <= max_s) else min(abs(size - min_s), abs(size - max_s))
            near.append((dist, found))

    if exact:
        return exact[0]
    if near:
        near.sort(key=lambda x: x[0])
        return near[0][1]
    return None


# ------------------------------------------------------------------ contact sheet renderer

def _render_sheet_item(arg: tuple[str, int]) -> tuple[tuple[str, int], bytes]:
    path_str, sz = arg
    im = F.safe_render_icon(Path(path_str), sz, sanitize=False)
    return arg, im.tobytes()


def render_contact_sheet(
    out_dir: Path,
    sheet_path: Path,
    *,
    cache_dir: Path | None = None,
) -> Path:
    """Render build/shots/icons-nothing.png:
      - 120 apps in one sheet (dark tiles, crisp line)
      - Line vs Dots (24 & 32) and Light mode comparison strip
      - System icons at 16, 24, and 32 px (dark & light) + black folders & greyscale files
    """
    from PIL import Image, ImageDraw

    dark_dir = out_dir / DARK_THEME
    light_dir = out_dir / LIGHT_THEME
    fixture = load_json(DATA_DIR / "common-apps-150.json")["apps"][:120]

    cols = 15
    rows = 8  # 15 * 8 = 120 apps
    cell = 64
    icon_sz = 48
    pad = 24
    width = pad * 2 + cols * cell
    app_grid_h = rows * cell

    sys_names = [
        "audio-volume-high", "audio-volume-low", "audio-volume-muted",
        "network-wireless-signal-excellent", "network-wireless-signal-ok", "network-offline",
        "battery-full", "battery-good", "battery-caution", "battery-good-charging",
        "notifications", "notification-active", "notifications-disabled",
        "brightness-high", "network-bluetooth-activated", "microphone-sensitivity-muted",
        "system-search", "system-lock-screen", "system-shutdown", "window-close",
        "edit-copy", "edit-delete", "document-save", "view-refresh",
    ]
    folder_names = [
        "folder", "folder-documents", "folder-download", "folder-music",
        "folder-pictures", "folder-videos", "user-home", "user-trash",
        "application-pdf", "text-x-generic", "image-x-generic", "audio-x-generic",
        "video-x-generic", "package-x-generic", "application-x-executable", "x-office-spreadsheet",
    ]
    light_sample = [
        "firefox", "discord", "spotify", "steam", "vlc", "blender",
        "gimp", "inkscape", "visual-studio-code", "obsidian", "system-file-manager", "utilities-terminal",
    ]

    # Collect all (path, size) render jobs and rasterize in parallel
    render_keys: set[tuple[str, int]] = set()
    app_paths: list[Path | None] = []
    for entry in fixture:
        p = resolve_in_theme(dark_dir, entry["icon"], 48)
        app_paths.append(p)
        if p:
            render_keys.add((str(p), icon_sz))
    light_paths: list[Path | None] = []
    for ic in light_sample:
        p = resolve_in_theme(light_dir, ic, 48)
        light_paths.append(p)
        if p:
            render_keys.add((str(p), 48))
    sys_paths: dict[tuple[str, int, str], Path | None] = {}
    for mode_lbl, tdir in (("dark", dark_dir), ("light", light_dir)):
        for sz in (16, 24, 32):
            for ic in sys_names:
                p = resolve_in_theme(tdir, ic, sz)
                sys_paths[(mode_lbl, sz, ic)] = p
                if p:
                    render_keys.add((str(p), sz))
    folder_paths: list[Path | None] = []
    for ic in folder_names:
        p = resolve_in_theme(dark_dir, ic, 48)
        folder_paths.append(p)
        if p:
            render_keys.add((str(p), 48))

    rendered: dict[tuple[str, int], Image.Image] = {}
    rk_list = sorted(render_keys)
    import concurrent.futures as cf
    import multiprocessing as mp
    ctx = mp.get_context("fork")
    with cf.ProcessPoolExecutor(max_workers=min(8, os.cpu_count() or 4), mp_context=ctx) as ex:
        for key, raw_bytes in ex.map(_render_sheet_item, rk_list, chunksize=8):
            rendered[key] = Image.frombytes("RGBA", (key[1], key[1]), raw_bytes)

    header_h = 40
    sys_h = 260
    light_strip_h = 120
    folders_h = 110
    total_h = header_h + app_grid_h + 24 + light_strip_h + 24 + sys_h + 24 + folders_h + pad

    canvas = Image.new("RGBA", (width, total_h), (8, 8, 8, 255))
    draw = ImageDraw.Draw(canvas)
    draw.text((pad, 12), "MUDA-NOTHING - 120 COMMON APPS (nothing-line default, 48px)", fill=(242, 242, 242, 255))

    for i, p in enumerate(app_paths):
        if not p:
            continue
        r, c = divmod(i, cols)
        x = pad + c * cell + (cell - icon_sz) // 2
        y = header_h + r * cell + (cell - icon_sz) // 2
        canvas.alpha_composite(rendered[(str(p), icon_sz)], (x, y))

    # Light mode + dots comparison strip
    y_strip = header_h + app_grid_h + 20
    draw.rectangle((pad, y_strip, width - pad, y_strip + light_strip_h), fill=(235, 235, 235, 255))
    draw.text((pad + 12, y_strip + 8), "MUDA-NOTHING-LIGHT (12 apps)  +  nothing-dots 24 & 32 option preview", fill=(11, 11, 11, 255))
    for i, p in enumerate(light_paths):
        if p:
            canvas.alpha_composite(rendered[(str(p), 48)], (pad + 16 + i * 58, y_strip + 40))

    # Render 3 dots previews on dark patch at right end of strip
    dots_box_x = pad + 16 + len(light_sample) * 58 + 16
    draw.rectangle((dots_box_x, y_strip + 26, width - pad - 10, y_strip + light_strip_h - 10), fill=(12, 12, 12, 255))
    idx = SourceIndex()
    rec_d24 = F.load_recipe("nothing-dots", recipes_dir=RECIPES_DIR)
    for j, ic in enumerate(["firefox", "discord", "spotify"]):
        src, _ = idx.find_app_source(ic)
        if src:
            svg_d = F.filter_icon(src, rec_d24, target_size=48, grid_override=24, cache_dir=cache_dir)
            im = F.safe_render_svg_bytes(svg_d.encode("utf-8"), 48, sanitize=False)
            canvas.alpha_composite(im, (dots_box_x + 12 + j * 58, y_strip + 42))

    # System icons at 16, 24, 32 px (dark top half, light bottom half)
    y_sys = y_strip + light_strip_h + 24
    draw.text((pad, y_sys), "SYSTEM ICONS AT 16px (LINE), 24px (DOTS), 32px (DOTS) - DARK & LIGHT (#D71921 URGENT ONLY)", fill=(242, 242, 242, 255))
    y_dark_sys = y_sys + 22
    draw.rectangle((pad, y_dark_sys, width - pad, y_dark_sys + 112), fill=(18, 18, 18, 255))
    y_light_sys = y_dark_sys + 120
    draw.rectangle((pad, y_light_sys, width - pad, y_light_sys + 112), fill=(235, 235, 235, 255))

    for mode_lbl, mode_y, lbl_col in (("dark", y_dark_sys, (180, 180, 180, 255)), ("light", y_light_sys, (60, 60, 60, 255))):
        for sz in (16, 24, 32):
            ry = mode_y + (8 if sz == 16 else 32 if sz == 24 else 68)
            draw.text((pad + 8, ry + (sz - 10) // 2), f"{sz}px", fill=lbl_col)
            for i, ic in enumerate(sys_names):
                p = sys_paths[(mode_lbl, sz, ic)]
                if p:
                    cx = pad + 48 + i * 38 + (32 - sz) // 2
                    canvas.alpha_composite(rendered[(str(p), sz)], (cx, ry))

    # Folders & mimetypes
    y_fl = y_light_sys + 124
    draw.text((pad, y_fl), "BLACK FOLDERS & GREYSCALE FILE TYPES (48px)", fill=(242, 242, 242, 255))
    draw.rectangle((pad, y_fl + 20, width - pad, y_fl + 96), fill=(24, 24, 24, 255))
    for i, p in enumerate(folder_paths):
        if p:
            canvas.alpha_composite(rendered[(str(p), 48)], (pad + 16 + i * 58, y_fl + 34))

    sheet_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(sheet_path)
    return sheet_path


# ------------------------------------------------------------------ CLI

def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="Build and manage Muda-Nothing icon themes.")
    sub = ap.add_subparsers(dest="cmd", required=True)

    p_build = sub.add_parser("build", help="Build Muda-Nothing and Muda-Nothing-Light themes.")
    p_build.add_argument("--out-dir", type=Path, default=default_icons_root())
    p_build.add_argument("--app-style", choices=("line", "dots", "original"), default="line")
    p_build.add_argument("--dot-density", type=int, choices=(24, 32), default=24)
    p_build.add_argument("--per-app", default="")
    p_build.add_argument("--overrides-dir", type=Path, default=default_overrides_dir())
    p_build.add_argument("--cache-dir", type=Path, default=default_cache_dir())
    p_build.add_argument("--desktop-dirs", default="")
    p_build.add_argument("--workers", type=int, default=None)

    p_one = sub.add_parser("convert-one", help="Convert a single app icon or .desktop file (<1 s).")
    p_one.add_argument("target")
    p_one.add_argument("--out-dir", type=Path, default=default_icons_root())
    p_one.add_argument("--app-style", choices=("line", "dots", "original"), default="line")
    p_one.add_argument("--dot-density", type=int, choices=(24, 32), default=24)
    p_one.add_argument("--per-app", default="")
    p_one.add_argument("--overrides-dir", type=Path, default=default_overrides_dir())
    p_one.add_argument("--cache-dir", type=Path, default=default_cache_dir())
    p_one.add_argument("--source", type=Path, default=None)

    p_sync = sub.add_parser("sync-installed", help="Convert any newly installed .desktop app icons.")
    p_sync.add_argument("--out-dir", type=Path, default=default_icons_root())
    p_sync.add_argument("--desktop-dirs", default="")
    p_sync.add_argument("--app-style", choices=("line", "dots", "original"), default="line")
    p_sync.add_argument("--dot-density", type=int, choices=(24, 32), default=24)
    p_sync.add_argument("--per-app", default="")
    p_sync.add_argument("--overrides-dir", type=Path, default=default_overrides_dir())
    p_sync.add_argument("--cache-dir", type=Path, default=default_cache_dir())
    p_sync.add_argument("--only-if-active", action="store_true", help="Exit 0 immediately unless Nothing icons are active")

    p_vendor = sub.add_parser("vendor", help="Copy only the needed upstream SVGs into modules/icons/vendor/ for offline releases.")
    p_vendor.add_argument("--dest", type=Path, default=MODULE_DIR / "vendor")

    p_res = sub.add_parser("resolve", help="Resolve an icon name strictly inside a built theme.")
    p_res.add_argument("theme_dir", type=Path)
    p_res.add_argument("icon_name")
    p_res.add_argument("--size", type=int, default=48)

    p_sheet = sub.add_parser("sheet", help="Render contact sheet build/shots/icons-nothing.png.")
    p_sheet.add_argument("--out-dir", type=Path, default=default_icons_root())
    p_sheet.add_argument("--output", type=Path, default=REPO_ROOT / "build" / "shots" / "icons-nothing.png")
    p_sheet.add_argument("--cache-dir", type=Path, default=default_cache_dir())

    ns = ap.parse_args(argv)

    if ns.cmd == "build":
        ddirs = [Path(x) for x in ns.desktop_dirs.split(":") if x.strip()] if ns.desktop_dirs else None
        res = build_themes(
            ns.out_dir,
            app_style=ns.app_style,
            dot_density=ns.dot_density,
            per_app_overrides=parse_per_app_overrides(ns.per_app),
            overrides_dir=ns.overrides_dir,
            cache_dir=ns.cache_dir,
            desktop_dirs=ddirs,
            workers=ns.workers,
        )
        print(json.dumps(res, indent=2))
        return 0

    if ns.cmd == "convert-one":
        res = convert_one(
            ns.target,
            ns.out_dir,
            app_style=ns.app_style,
            dot_density=ns.dot_density,
            per_app_overrides=parse_per_app_overrides(ns.per_app),
            overrides_dir=ns.overrides_dir,
            cache_dir=ns.cache_dir,
            source_override=ns.source,
        )
        print(json.dumps(res, indent=2))
        return 0

    if ns.cmd == "sync-installed":
        if ns.only_if_active:
            cur_link = ns.out_dir / "current"
            if not cur_link.is_symlink():
                print(json.dumps({"skipped": True, "reason": "nothing icons not active"}))
                return 0
        ddirs = [Path(x) for x in ns.desktop_dirs.split(":") if x.strip()] if ns.desktop_dirs else [
            Path.home() / ".local" / "share" / "applications",
            Path("/usr/share/applications"),
            Path("/var/lib/flatpak/exports/share/applications"),
            Path.home() / ".local" / "share" / "flatpak" / "exports" / "share" / "applications",
            desktop_folder(),
        ]
        dark_dir = ns.out_dir / DARK_THEME
        converted = []
        for did, icon in discover_desktop_icons(ddirs):
            check_name = did if os.path.isabs(icon) else icon
            if not is_safe_icon_name(check_name):
                continue
            if resolve_in_theme(dark_dir, check_name, 48) is None:
                try:
                    info = convert_one(
                        icon if not os.path.isabs(icon) else did,
                        ns.out_dir,
                        app_style=ns.app_style,
                        dot_density=ns.dot_density,
                        per_app_overrides=parse_per_app_overrides(ns.per_app),
                        overrides_dir=ns.overrides_dir,
                        cache_dir=ns.cache_dir,
                        source_override=Path(icon) if os.path.isabs(icon) and Path(icon).is_file() else None,
                    )
                    converted.append(info)
                except Exception:
                    continue
        print(json.dumps({"converted": len(converted), "items": converted}, indent=2))
        return 0

    if ns.cmd == "vendor":
        res = vendor_needed_sources(ns.dest)
        print(json.dumps(res, indent=2))
        return 0

    if ns.cmd == "resolve":
        p = resolve_in_theme(ns.theme_dir, ns.icon_name, ns.size)
        if p is None:
            return 1
        print(p)
        return 0

    if ns.cmd == "sheet":
        p = render_contact_sheet(ns.out_dir, ns.output, cache_dir=ns.cache_dir)
        print(p)
        return 0

    return 2


if __name__ == "__main__":
    raise SystemExit(main())
