#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Reversible per-profile GTK, Qt (qtengine/Kvantum/KDE), icon, cursor, and font switcher.

Applies a profile from themes/profiles/<name>.json using only installed free
themes from each preference list. Holds an exclusive lock for the duration of
apply/reset, uses a two-phase write-ahead key-level backup (recording [prev,
new] as valid "ours" values before mutating files and narrowing to [new] after
writes finish so a SIGKILL at any os.replace never loses user settings), adopts
out-of-band user edits as the new baseline on re-apply/switch, uses real files
(never symlinks) for GTK 3/4 CSS, skips symlinked user config paths with a
warning, and disables caelestia-lib's gtk/qt targets while a profile owns them.
Applying "default" takes back what a profile set and gives Qt programs the colours
the shell shows; without such colours it is a reset.
"""

from __future__ import annotations

import sys

import unchanged

# At the start of the desktop; before the rest is loaded, which takes longer than to look
AS_USUAL = __name__ == "__main__" and sys.argv[1:2] == ["apply"] and not any(a.startswith(("--no-live", "--config-dir", "--state-dir", "--profiles-dir")) for a in sys.argv)
if AS_USUAL and unchanged.is_so(sys.argv[1:]):
    sys.exit(0)

import argparse
import colorsys
import contextlib
import copy
import fcntl
import json
import os
import re
import shutil
import subprocess
import tempfile
from pathlib import Path
from typing import Any, Callable, Iterable, Iterator, Sequence
from urllib.parse import quote

SAFE_NAME_RE = re.compile(r"^[a-zA-Z0-9_-]+$")
VALID_MODES = ("dark", "light")

THEMES_ROOT = Path(__file__).resolve().parent
DEFAULT_PROFILES_DIR = THEMES_ROOT / "profiles"

BACKUP_FILENAME = "theme-backup.json"
STATE_FILENAME = "theme-state.json"
FONTS_FILENAME = "program-fonts.json"
LOCK_FILENAME = "theme.lock"

ABSENT = {"__muda_absent__": True}
OWN_SCHEME = "qtengine/muda.colors"
QT6CT_PALETTE = "qt6ct/muda.conf"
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
SHELL_SCHEME = "caelestia/scheme.json"
KVANTUM_ROOT = Path("/usr/share/Kvantum")
READABLE = 4.5
TERMINAL_TINT = "muda/terminal/tint.conf"
MANAGED_CSS_HEADER = "/* Managed by muda themes/apply.py */\n"

CmdRunner = Callable[[Sequence[str], float], tuple[int, str]]

# Match single or hierarchical KDE INI headers such as [General] or [General][Sub].
SECTION_RE = re.compile(r"^\s*\[(.+)\]\s*$")
KV_RE = re.compile(r"^(\s*)([^#;=\s][^=]*?)(\s*=\s*)(.*)$")


class SearchPaths:
    """Locations searched to detect installed themes, styles, color schemes, and fonts."""

    # Not a dataclass: loading that takes longer than reading all the settings
    def __init__(
        self,
        gtk_dirs: tuple[Path, ...],
        icon_dirs: tuple[Path, ...],
        kvantum_dirs: tuple[Path, ...],
        qt_style_dirs: tuple[Path, ...],
        color_scheme_dirs: tuple[Path, ...] = (),
        installed_fonts: set[str] | None = None,  # None = query fc-list on demand
    ) -> None:
        self.gtk_dirs = gtk_dirs
        self.icon_dirs = icon_dirs
        self.kvantum_dirs = kvantum_dirs
        self.qt_style_dirs = qt_style_dirs
        self.color_scheme_dirs = color_scheme_dirs
        self.installed_fonts = installed_fonts

    @classmethod
    def system_defaults(cls, config_dir: Path, data_dir: Path | None = None) -> "SearchPaths":
        xdg_data = data_dir or Path(
            os.environ.get("XDG_DATA_HOME") or (Path.home() / ".local" / "share")
        )
        return cls(
            gtk_dirs=(xdg_data / "themes", Path("/usr/share/themes"), Path("/usr/local/share/themes")),
            icon_dirs=(
                xdg_data / "muda" / "private" / "windows-icons" / "icons",
                xdg_data / "muda" / "private" / "windows-icons",
                xdg_data / "icons",
                Path("/usr/share/icons"),
                Path("/usr/local/share/icons"),
            ),
            kvantum_dirs=(
                config_dir / "Kvantum",
                Path("/usr/share/Kvantum"),
                Path("/usr/local/share/Kvantum"),
            ),
            qt_style_dirs=(
                Path("/usr/lib/qt6/plugins/styles"),
                Path("/usr/lib64/qt6/plugins/styles"),
                Path("/usr/lib/qt/plugins/styles"),
                Path("/usr/lib64/qt/plugins/styles"),
            ),
            color_scheme_dirs=(
                xdg_data / "color-schemes",
                Path("/usr/share/color-schemes"),
                Path("/usr/local/share/color-schemes"),
                DEFAULT_PROFILES_DIR,
            ),
        )


def default_run_cmd(argv: Sequence[str], timeout: float = 3.0) -> tuple[int, str]:
    try:
        proc = subprocess.run(
            list(argv),
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
        )
        return proc.returncode, (proc.stdout or "").strip()
    except (OSError, subprocess.SubprocessError) as exc:
        return 127, str(exc)


def is_safe_name(name: Any) -> bool:
    return isinstance(name, str) and bool(SAFE_NAME_RE.match(name))


@contextlib.contextmanager
def state_lock(state_dir: Path) -> Iterator[None]:
    state_dir.mkdir(parents=True, exist_ok=True)
    lock_path = state_dir / LOCK_FILENAME
    with open(lock_path, "a+", encoding="utf-8") as handle:
        fcntl.flock(handle.fileno(), fcntl.LOCK_EX)
        try:
            yield
        finally:
            fcntl.flock(handle.fileno(), fcntl.LOCK_UN)


def atomic_write_bytes(path: Path, data: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix=".muda-", suffix=".tmp", dir=str(path.parent))
    try:
        with os.fdopen(fd, "wb") as handle:
            handle.write(data)
        os.replace(tmp_name, path)
    except BaseException:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise


def atomic_write_text(path: Path, text: str) -> None:
    atomic_write_bytes(path, text.encode("utf-8"))


def atomic_write_json(path: Path, payload: dict[str, Any], *, sort_keys: bool = False) -> None:
    text = json.dumps(payload, indent=2, sort_keys=sort_keys, ensure_ascii=False) + "\n"
    atomic_write_text(path, text)


def read_json(path: Path) -> dict[str, Any] | None:
    if not path.is_file():
        return None
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        return data if isinstance(data, dict) else None
    except (OSError, json.JSONDecodeError):
        return None


def find_symlink_in_relpath(config_dir: Path, rel: str) -> Path | None:
    """Return the first symlink component inside config_dir along rel, or None."""
    cur = config_dir
    for part in Path(rel).parts:
        cur = cur / part
        if cur.is_symlink():
            return cur
    return None


def ours_list(raw: Any) -> list[Any]:
    """Normalize an 'ours' field (list or legacy scalar) to a list of accepted values."""
    if isinstance(raw, list):
        return list(raw)
    return [raw]


def merge_ours(prev: Any, new_val: Any) -> list[Any]:
    merged = ours_list(prev)
    if new_val not in merged:
        merged.append(new_val)
    return merged


def matches_ours(cur_val: Any, raw_ours: Any) -> bool:
    return cur_val in ours_list(raw_ours)


def parse_section_name(line: str) -> str | None:
    """Return the full section header content (e.g. 'General' or 'General][Sub')."""
    match = SECTION_RE.match(line)
    if not match:
        return None
    return match.group(1)


def read_ini_keys(text: str) -> dict[str, dict[str, str]]:
    """Read section -> {key: value} preserving exact section names and key case."""
    result: dict[str, dict[str, str]] = {}
    cur_section: str | None = None
    for line in text.splitlines():
        sec = parse_section_name(line)
        if sec is not None:
            cur_section = sec
            result.setdefault(cur_section, {})
            continue
        if cur_section is not None:
            kv = KV_RE.match(line)
            if kv:
                _, raw_key, _, val = kv.groups()
                result[cur_section][raw_key.strip()] = val
    return result


def patch_ini_text(text: str, changes: dict[str, dict[str, str | None]]) -> str:
    """Line-preserving INI patcher supporting set (str) and delete (None).

    Handles KDE hierarchical headers like [General][Sub] as distinct sections so
    keys added to [General] are inserted before [General][Sub], never inside it.
    """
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
    cur_section: str | None = None

    def flush_section(sec: str | None) -> None:
        if sec and sec in to_set and to_set[sec]:
            trailing_blanks: list[str] = []
            while out and out[-1].strip() == "":
                trailing_blanks.append(out.pop())
            for key, val in to_set[sec].items():
                out.append(f"{key}={val}")
            to_set[sec].clear()
            out.extend(reversed(trailing_blanks))

    for line in lines:
        sec = parse_section_name(line)
        if sec is not None:
            flush_section(cur_section)
            cur_section = sec
            out.append(line)
            continue

        if cur_section is not None:
            kv = KV_RE.match(line)
            if kv:
                indent, raw_key, sep, _ = kv.groups()
                stripped_key = raw_key.strip()
                if cur_section in to_del and stripped_key in to_del[cur_section]:
                    continue
                if cur_section in to_set and stripped_key in to_set[cur_section]:
                    val = to_set[cur_section].pop(stripped_key)
                    out.append(f"{indent}{stripped_key}{sep}{val}")
                    continue

        out.append(line)

    flush_section(cur_section)

    for sec, kvs in to_set.items():
        if not kvs:
            continue
        if out and out[-1].strip() != "":
            out.append("")
        out.append(f"[{sec}]")
        for key, val in kvs.items():
            out.append(f"{key}={val}")

    # Prune sections that became completely empty because we deleted their keys.
    pruned: list[str] = []
    i = 0
    while i < len(out):
        sec = parse_section_name(out[i])
        if sec is not None and sec in to_del:
            j = i + 1
            has_body = False
            while j < len(out) and parse_section_name(out[j]) is None:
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


def get_json_path(obj: dict[str, Any], dotted: str) -> tuple[bool, Any]:
    cur: Any = obj
    for part in dotted.split("."):
        if not isinstance(cur, dict) or part not in cur:
            return False, None
        cur = cur[part]
    return True, cur


def set_json_path(obj: dict[str, Any], dotted: str, value: Any) -> None:
    parts = dotted.split(".")
    cur = obj
    for part in parts[:-1]:
        nxt = cur.get(part)
        if not isinstance(nxt, dict):
            nxt = {}
            cur[part] = nxt
        cur = nxt
    cur[parts[-1]] = value


def delete_json_path(obj: dict[str, Any], dotted: str) -> None:
    parts = dotted.split(".")
    trail: list[tuple[dict[str, Any], str]] = []
    cur: Any = obj
    for part in parts[:-1]:
        if not isinstance(cur, dict) or part not in cur:
            return
        trail.append((cur, part))
        cur = cur[part]
    if isinstance(cur, dict) and parts[-1] in cur:
        del cur[parts[-1]]
    for parent, key in reversed(trail):
        if isinstance(parent.get(key), dict) and not parent[key]:
            del parent[key]


def find_gtk_theme_dir(name: str, paths: SearchPaths) -> Path | None:
    for base in paths.gtk_dirs:
        candidate = base / name
        if candidate.is_dir() and ((candidate / "gtk-3.0").is_dir() or (candidate / "index.theme").is_file()):
            return candidate
    return None


def find_icon_theme_dir(name: str, paths: SearchPaths) -> Path | None:
    for base in paths.icon_dirs:
        candidate = base / name
        if candidate.is_dir() and (candidate / "index.theme").is_file():
            return candidate
    return None


def find_cursor_theme_dir(name: str, paths: SearchPaths) -> Path | None:
    for base in paths.icon_dirs:
        candidate = base / name
        if candidate.is_dir() and (candidate / "cursors").is_dir():
            return candidate
    return None


def find_color_scheme_file(name: str, paths: SearchPaths) -> Path | None:
    fname = name if name.endswith(".colors") else f"{name}.colors"
    for base in paths.color_scheme_dirs:
        candidate = base / fname
        if candidate.is_file():
            return candidate
    return None


def find_kvantum_theme(name: str, paths: SearchPaths) -> Path | None:
    kv_name = f"{name}.kvconfig"
    for base in paths.kvantum_dirs:
        if not base.is_dir():
            continue
        if (base / name / kv_name).is_file():
            return base / name / kv_name
        try:
            for child in base.iterdir():
                if child.is_dir() and (child / kv_name).is_file():
                    return child / kv_name
        except OSError:
            continue
    return None


def has_qt_style(name: str, paths: SearchPaths) -> bool:
    low = name.lower()
    if low in ("fusion", "windows"):
        return True
    plugin_hints = {
        "kvantum": ("libkvantum.so",),
        "breeze": ("breeze6.so", "breeze.so"),
        "darkly": ("darkly6.so", "darkly.so"),
    }
    expected = plugin_hints.get(low, (f"{low}.so", f"lib{low}.so"))
    for base in paths.qt_style_dirs:
        if not base.is_dir():
            continue
        for fname in expected:
            if (base / fname).is_file():
                return True
    return False


def detect_installed_fonts(paths: SearchPaths, run_cmd: CmdRunner) -> set[str]:
    if paths.installed_fonts is not None:
        return paths.installed_fonts
    code, out = run_cmd(["fc-list", ":", "family"], 3.0)
    fonts: set[str] = set()
    if code == 0 and out:
        for line in out.splitlines():
            for part in line.split(","):
                cleaned = part.strip()
                if cleaned:
                    fonts.add(cleaned)
    paths.installed_fonts = fonts
    return fonts


def pick_installed(candidates: Iterable[str], predicate: Callable[[str], bool]) -> tuple[str | None, bool]:
    """Return the first installed candidate, or (None, False) if none are installed."""
    for item in candidates:
        if isinstance(item, str) and item and predicate(item):
            return item, True
    return None, False


def load_profile_spec(
    name: str,
    fallback: str | None = None,
    profiles_dir: Path = DEFAULT_PROFILES_DIR,
) -> tuple[dict[str, Any], Path]:
    if not is_safe_name(name):
        raise ValueError(f"invalid profile name: {name!r}")
    if fallback is not None and fallback != "" and not is_safe_name(fallback):
        raise ValueError(f"invalid fallback profile name: {fallback!r}")

    direct = profiles_dir / f"{name}.json"
    chosen = direct if direct.is_file() else None
    if chosen is None and fallback and fallback != name:
        fb = profiles_dir / f"{fallback}.json"
        if fb.is_file():
            chosen = fb
    if chosen is None:
        raise FileNotFoundError(f"no theme profile found for {name!r} (fallback={fallback!r}) in {profiles_dir}")

    data = json.loads(chosen.read_text(encoding="utf-8"))
    if not isinstance(data, dict) or not isinstance(data.get("modes"), dict):
        raise ValueError(f"invalid theme profile schema in {chosen}")
    return data, chosen


def worn_pointer(style: str) -> tuple[str, int] | None:
    state = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "muda/access.json"
    try:
        mine = json.loads(state.read_text(encoding="utf-8"))["pointers"][style]
        return str(mine["theme"]), int(mine["size"])
    except (OSError, ValueError, KeyError, TypeError):
        return None


def resolve_profile(
    spec: dict[str, Any],
    mode: str,
    paths: SearchPaths,
    run_cmd: CmdRunner = default_run_cmd,
    pointer: Sequence[str] = (),
) -> dict[str, Any]:
    if mode not in VALID_MODES:
        raise ValueError(f"invalid mode {mode!r}; expected one of {VALID_MODES}")

    modes = spec.get("modes") or {}
    mode_cfg = modes.get(mode) or modes.get("dark")
    if not isinstance(mode_cfg, dict):
        raise ValueError(f"profile {spec.get('name')!r} has no configuration for mode {mode!r}")

    fonts = detect_installed_fonts(paths, run_cmd)

    gtk_theme, gtk_found = pick_installed(
        mode_cfg.get("gtk_theme", ()),
        lambda n: find_gtk_theme_dir(n, paths) is not None,
    )
    gtk_theme_dir = find_gtk_theme_dir(gtk_theme, paths) if gtk_theme and gtk_found else None

    kvantum_theme, kv_found = pick_installed(
        mode_cfg.get("kvantum_theme", ()),
        lambda n: find_kvantum_theme(n, paths) is not None,
    )
    kvantum_file = find_kvantum_theme(kvantum_theme, paths) if kvantum_theme else None
    qt_style, qt_found = pick_installed(
        mode_cfg.get("qt_style", ()),
        lambda n: has_qt_style(n, paths) and (n.lower() != "kvantum" or kv_found),
    )
    icon_theme, icon_found = pick_installed(
        mode_cfg.get("icon_theme", ()),
        lambda n: find_icon_theme_dir(n, paths) is not None,
    )
    pointer_style, *named_by_style = pointer or [str(spec.get("name") or "")]
    worn = worn_pointer(pointer_style)  # Muda's own choice for this style (modules/pointer/pointers.py)
    pointers = named_by_style or mode_cfg.get("cursor_theme", ())
    cursor_theme, cursor_found = pick_installed(
        [worn[0], *pointers] if worn else pointers,
        lambda n: find_cursor_theme_dir(n, paths) is not None,
    )
    font, font_found = pick_installed(
        mode_cfg.get("font", ()),
        lambda n: n in fonts,
    )
    mono_font, mono_found = pick_installed(
        mode_cfg.get("mono_font", ()),
        lambda n: n in fonts,
    )
    kde_color_scheme, kde_cs_found = pick_installed(
        mode_cfg.get("kde_color_scheme", ()),
        lambda n: find_color_scheme_file(n, paths) is not None,
    )
    kde_cs_file = find_color_scheme_file(kde_color_scheme, paths) if kde_color_scheme and kde_cs_found else None

    return {
        "mode": mode,
        "gtk_theme": gtk_theme,
        "gtk_theme_dir": str(gtk_theme_dir) if gtk_theme_dir else None,
        "gtk_prefer_dark": bool(mode_cfg.get("gtk_prefer_dark", mode == "dark")),
        "gtk_decoration_layout": str(mode_cfg.get("gtk_decoration_layout", ":minimize,maximize,close")),
        "gtk4_css": bool(mode_cfg.get("gtk4_css", False)),
        "gtk_extra_css": str(mode_cfg.get("gtk_extra_css") or "") or None,
        # Our rules are all there is for GTK 4: no theme to import before them
        "gtk_extra_css_alone": bool(mode_cfg.get("gtk_extra_css_alone", False)),
        "qt_style": qt_style,
        "kvantum_theme": kvantum_theme if (qt_style and qt_style.lower() == "kvantum" and kv_found) else None,
        "kvantum_file": str(kvantum_file) if kvantum_file else None,
        "kde_color_scheme": kde_color_scheme,
        "kde_color_scheme_file": str(kde_cs_file) if kde_cs_file else None,
        "icon_theme": icon_theme,
        "cursor_theme": cursor_theme,
        "cursor_size": worn[1] if worn else int(mode_cfg.get("cursor_size", 24)),
        "font": font,
        "font_size": int(mode_cfg.get("font_size", 10)),
        "mono_font": mono_font,
        "mono_font_size": int(mode_cfg.get("mono_font_size", 10)),
        "color_scheme": str(mode_cfg.get("color_scheme", "prefer-dark" if mode == "dark" else "prefer-light")),
        "installed": {
            "gtk_theme": gtk_found,
            "qt_style": qt_found,
            "kvantum_theme": kv_found,
            "kde_color_scheme": kde_cs_found,
            "icon_theme": icon_found,
            "cursor_theme": cursor_found,
            "font": font_found,
            "mono_font": mono_found,
        },
    }


def own_fonts(resolved: dict[str, Any], state_dir: Path, paths: SearchPaths, run_cmd: CmdRunner) -> None:
    """The fonts of programs the user chose in the settings go before those of the style."""
    try:
        chosen = json.loads((state_dir / FONTS_FILENAME).read_text(encoding="utf-8"))
        fonts = detect_installed_fonts(paths, run_cmd)
        for key in ("font", "mono_font"):
            if chosen.get(key) in fonts:
                resolved[key] = chosen[key]
                resolved["installed"][key] = True
            if chosen.get(f"{key}_size"):
                resolved[f"{key}_size"] = max(6, min(32, int(chosen[f"{key}_size"])))
    except (OSError, ValueError, TypeError, AttributeError):
        pass


def empty_backup(config_dir: Path) -> dict[str, Any]:
    return {
        "version": 2,
        "config_dir": str(config_dir),
        "ini": {},
        "json": {},
        "css": {},
        "gsettings": {},
    }


def load_or_init_backup(backup_path: Path, config_dir: Path) -> dict[str, Any]:
    if not backup_path.exists():
        return empty_backup(config_dir)
    backup = read_json(backup_path)
    if backup is None or backup.get("version") != 2:
        raise ValueError(f"corrupt or unsupported backup file {backup_path}; refusing to overwrite")
    if backup.get("config_dir") and backup["config_dir"] != str(config_dir):
        raise ValueError(
            f"backup in {backup_path} belongs to {backup['config_dir']!r}, not {str(config_dir)!r}"
        )
    for bucket in ("ini", "json", "css", "gsettings"):
        if not isinstance(backup.get(bucket), dict):
            raise ValueError(f"corrupt backup bucket {bucket!r} in {backup_path}")
    return backup


def remove_if_empty_created(path: Path, existed: bool, parent_existed: bool) -> None:
    if not existed and path.is_file() and not path.is_symlink():
        try:
            if path.read_text(encoding="utf-8").strip() == "":
                path.unlink()
        except OSError:
            return
        if not parent_existed and path.parent.is_dir():
            try:
                path.parent.rmdir()
            except OSError:
                pass


# ---------------------------------------------------------------------------
# Two-phase write-ahead planning + execution for INI, JSON, and CSS targets
#
# During a profile switch (e.g. windows -> nothing):
# - `pending_backup` keeps BOTH [previous, new] in `ours` (and keeps entries
#   being dropped/reverted) and is written to disk BEFORE any file is touched.
# - `final_backup` narrows every `ours` list to [new] (and removes dropped
#   entries) and is written to disk AFTER all file writes finish.
# If killed at any os.replace or unlink, `pending_backup` recognizes both the
# already-written new files and the still-unwritten previous files as ours.
# ---------------------------------------------------------------------------


def plan_ini_updates(
    config_dir: Path,
    ini_targets: dict[str, dict[str, dict[str, str]]],
    pending_backup: dict[str, Any],
    final_backup: dict[str, Any],
    warnings: list[str],
) -> list[tuple[str, str | None, bool, bool]]:
    ops: list[tuple[str, str | None, bool, bool]] = []
    all_rels = list(dict.fromkeys(list(pending_backup["ini"].keys()) + list(ini_targets.keys())))

    for rel in all_rels:
        sym = find_symlink_in_relpath(config_dir, rel)
        if sym is not None:
            warnings.append(f"skipping {rel}: {sym} is a symlink")
            continue

        path = config_dir / rel
        desired = ini_targets.get(rel) or {}
        existing_text = path.read_text(encoding="utf-8") if path.is_file() else ""
        current_map = read_ini_keys(existing_text)

        pend_entry = pending_backup["ini"].get(rel)
        fin_entry = final_backup["ini"].get(rel)
        if pend_entry is None:
            if not desired:
                continue
            base_entry = {
                "existed": path.is_file(),
                "parent_existed": path.parent.exists(),
                "keys": {},
            }
            pend_entry = copy.deepcopy(base_entry)
            fin_entry = copy.deepcopy(base_entry)
            pending_backup["ini"][rel] = pend_entry
            final_backup["ini"][rel] = fin_entry

        pend_rec: dict[str, dict[str, dict[str, Any]]] = pend_entry["keys"]
        fin_rec: dict[str, dict[str, dict[str, Any]]] = fin_entry["keys"]
        patch: dict[str, dict[str, str | None]] = {}

        # Keys being dropped: revert on disk if still ours, keep in pending_backup, drop from final_backup.
        for sec in list(fin_rec.keys()):
            sec_fin = fin_rec[sec]
            for key in list(sec_fin.keys()):
                if sec in desired and key in desired[sec]:
                    continue
                info = sec_fin[key]
                cur_val = current_map.get(sec, {}).get(key)
                if matches_ours(cur_val, info["ours"]):
                    patch.setdefault(sec, {})[key] = info["old"]
                else:
                    # User changed this key out of band; drop from pending too so reset won't touch it.
                    if sec in pend_rec:
                        pend_rec[sec].pop(key, None)
                        if not pend_rec[sec]:
                            del pend_rec[sec]
                del sec_fin[key]
            if not sec_fin:
                del fin_rec[sec]

        # Keys being set: record old on first touch or adopt out-of-band edit; pending keeps [prev, new].
        for sec, kvs in desired.items():
            sec_pend = pend_rec.setdefault(sec, {})
            sec_fin = fin_rec.setdefault(sec, {})
            for key, new_val in kvs.items():
                cur_val = current_map.get(sec, {}).get(key)
                if key not in sec_fin:
                    sec_pend[key] = {"old": cur_val, "ours": [new_val]}
                    sec_fin[key] = {"old": cur_val, "ours": [new_val]}
                else:
                    prev_info = sec_fin[key]
                    if not matches_ours(cur_val, prev_info["ours"]):
                        sec_pend[key] = {"old": cur_val, "ours": [new_val]}
                        sec_fin[key] = {"old": cur_val, "ours": [new_val]}
                    else:
                        sec_pend[key] = {"old": prev_info["old"], "ours": merge_ours(prev_info["ours"], new_val)}
                        sec_fin[key] = {"old": prev_info["old"], "ours": [new_val]}
                patch.setdefault(sec, {})[key] = new_val

        existed = bool(pend_entry["existed"])
        parent_existed = bool(pend_entry["parent_existed"])

        if patch:
            updated = patch_ini_text(existing_text, patch)
            if updated.strip() == "" and not existed:
                ops.append((rel, None, existed, parent_existed))
            elif updated or path.is_file():
                ops.append((rel, updated, existed, parent_existed))
        elif not fin_rec and not existed:
            ops.append((rel, None, existed, parent_existed))

        if not pend_rec:
            pending_backup["ini"].pop(rel, None)
        if not fin_rec:
            final_backup["ini"].pop(rel, None)

    return ops


def plan_json_updates(
    config_dir: Path,
    json_targets: dict[str, dict[str, Any]],
    pending_backup: dict[str, Any],
    final_backup: dict[str, Any],
    warnings: list[str],
) -> list[tuple[str, dict[str, Any] | None, bool, bool]]:
    ops: list[tuple[str, dict[str, Any] | None, bool, bool]] = []
    all_rels = list(dict.fromkeys(list(pending_backup["json"].keys()) + list(json_targets.keys())))

    for rel in all_rels:
        sym = find_symlink_in_relpath(config_dir, rel)
        if sym is not None:
            warnings.append(f"skipping {rel}: {sym} is a symlink")
            continue

        path = config_dir / rel
        desired = json_targets.get(rel) or {}
        if path.is_file():
            data = read_json(path)
            if data is None:
                warnings.append(f"skipping {rel}: existing file is not a valid JSON object")
                continue
        else:
            data = {}

        pend_entry = pending_backup["json"].get(rel)
        fin_entry = final_backup["json"].get(rel)
        if pend_entry is None:
            if not desired:
                continue
            base_entry = {
                "existed": path.is_file(),
                "parent_existed": path.parent.exists(),
                "keys": {},
            }
            pend_entry = copy.deepcopy(base_entry)
            fin_entry = copy.deepcopy(base_entry)
            pending_backup["json"][rel] = pend_entry
            final_backup["json"][rel] = fin_entry

        pend_rec: dict[str, dict[str, Any]] = pend_entry["keys"]
        fin_rec: dict[str, dict[str, Any]] = fin_entry["keys"]
        changed = False

        for dotted in list(fin_rec.keys()):
            if dotted in desired:
                continue
            info = fin_rec[dotted]
            exists_now, cur_val = get_json_path(data, dotted)
            if exists_now and matches_ours(cur_val, info["ours"]):
                if info["old"] == ABSENT:
                    delete_json_path(data, dotted)
                else:
                    set_json_path(data, dotted, info["old"])
                changed = True
            else:
                pend_rec.pop(dotted, None)
            del fin_rec[dotted]

        for dotted, new_val in desired.items():
            exists_now, cur_val = get_json_path(data, dotted)
            cur_or_absent = cur_val if exists_now else ABSENT
            if dotted not in fin_rec:
                pend_rec[dotted] = {"old": cur_or_absent, "ours": [new_val]}
                fin_rec[dotted] = {"old": cur_or_absent, "ours": [new_val]}
            else:
                prev_info = fin_rec[dotted]
                if not exists_now or not matches_ours(cur_val, prev_info["ours"]):
                    pend_rec[dotted] = {"old": cur_or_absent, "ours": [new_val]}
                    fin_rec[dotted] = {"old": cur_or_absent, "ours": [new_val]}
                else:
                    pend_rec[dotted] = {"old": prev_info["old"], "ours": merge_ours(prev_info["ours"], new_val)}
                    fin_rec[dotted] = {"old": prev_info["old"], "ours": [new_val]}
            set_json_path(data, dotted, new_val)
            changed = True

        existed = bool(pend_entry["existed"])
        parent_existed = bool(pend_entry["parent_existed"])

        if changed:
            if not data and not existed:
                ops.append((rel, None, existed, parent_existed))
            else:
                ops.append((rel, data, existed, parent_existed))

        if not pend_rec:
            pending_backup["json"].pop(rel, None)
        if not fin_rec:
            final_backup["json"].pop(rel, None)

    return ops


def plan_css_updates(
    config_dir: Path,
    css_targets: dict[str, str | None],
    pending_backup: dict[str, Any],
    final_backup: dict[str, Any],
    warnings: list[str],
) -> list[tuple[str, str | None, bool, bool]]:
    ops: list[tuple[str, str | None, bool, bool]] = []
    all_rels = list(dict.fromkeys(list(pending_backup["css"].keys()) + list(css_targets.keys())))

    for rel in all_rels:
        sym = find_symlink_in_relpath(config_dir, rel)
        if sym is not None:
            warnings.append(f"skipping {rel}: {sym} is a symlink")
            continue

        path = config_dir / rel
        desired = css_targets.get(rel)
        pend_entry = pending_backup["css"].get(rel)
        fin_entry = final_backup["css"].get(rel)
        current_existed = path.is_file()
        current_content = path.read_text(encoding="utf-8") if current_existed else None

        if desired is None:
            if fin_entry is not None:
                if current_existed and matches_ours(current_content, fin_entry.get("ours_content")):
                    if fin_entry.get("existed"):
                        ops.append(
                            (rel, fin_entry.get("old_content") or "", True, bool(fin_entry.get("parent_existed")))
                        )
                    else:
                        ops.append((rel, None, False, bool(fin_entry.get("parent_existed"))))
                else:
                    # User modified or deleted the file out of band; drop from pending too.
                    pending_backup["css"].pop(rel, None)
                final_backup["css"].pop(rel, None)
            continue

        if fin_entry is None:
            entry = {
                "existed": current_existed,
                "parent_existed": path.parent.exists(),
                "old_content": current_content,
                "ours_content": [desired],
            }
            pending_backup["css"][rel] = copy.deepcopy(entry)
            final_backup["css"][rel] = copy.deepcopy(entry)
            existed = current_existed
            parent_existed = entry["parent_existed"]
        else:
            if not matches_ours(current_content, fin_entry.get("ours_content")):
                new_entry = {
                    "existed": current_existed,
                    "parent_existed": fin_entry.get("parent_existed", path.parent.exists()),
                    "old_content": current_content,
                    "ours_content": [desired],
                }
                pending_backup["css"][rel] = copy.deepcopy(new_entry)
                final_backup["css"][rel] = copy.deepcopy(new_entry)
            else:
                pend_entry["ours_content"] = merge_ours(fin_entry.get("ours_content"), desired)
                fin_entry["ours_content"] = [desired]
            existed = bool(final_backup["css"][rel]["existed"])
            parent_existed = bool(final_backup["css"][rel]["parent_existed"])

        ops.append((rel, desired, existed, parent_existed))

    return ops


def execute_text_op(config_dir: Path, rel: str, content: str | None, existed: bool, parent_existed: bool) -> None:
    path = config_dir / rel
    if content is None:
        if path.is_file() and not path.is_symlink():
            path.unlink()
        if not parent_existed and path.parent.is_dir():
            try:
                path.parent.rmdir()
            except OSError:
                pass
    elif not path.is_file() or path.read_text(encoding="utf-8") != content:
        atomic_write_text(path, content)


def execute_json_op(
    config_dir: Path, rel: str, data: dict[str, Any] | None, existed: bool, parent_existed: bool
) -> None:
    path = config_dir / rel
    if data is None:
        if path.is_file() and not path.is_symlink():
            path.unlink()
        if not parent_existed and path.parent.is_dir():
            try:
                path.parent.rmdir()
            except OSError:
                pass
    elif read_json(path) != data:
        # Preserve original key order and UTF-8 characters for user JSON files.
        atomic_write_json(path, data, sort_keys=False)


def revert_ini_target(config_dir: Path, rel: str, entry: dict[str, Any], warnings: list[str]) -> None:
    sym = find_symlink_in_relpath(config_dir, rel)
    if sym is not None:
        warnings.append(f"skipping restore of {rel}: {sym} is a symlink")
        return

    path = config_dir / rel
    if not path.is_file():
        return

    existing_text = path.read_text(encoding="utf-8")
    current_map = read_ini_keys(existing_text)
    recorded: dict[str, dict[str, dict[str, Any]]] = entry.get("keys") or {}

    patch: dict[str, dict[str, str | None]] = {}
    for sec, sec_rec in recorded.items():
        for key, info in sec_rec.items():
            cur_val = current_map.get(sec, {}).get(key)
            if matches_ours(cur_val, info["ours"]):
                patch.setdefault(sec, {})[key] = info["old"]

    if patch:
        updated = patch_ini_text(existing_text, patch)
        if updated.strip() == "" and not entry.get("existed"):
            path.unlink(missing_ok=True)
            if not entry.get("parent_existed") and path.parent.is_dir():
                try:
                    path.parent.rmdir()
                except OSError:
                    pass
            return
        atomic_write_text(path, updated)
    else:
        remove_if_empty_created(path, bool(entry.get("existed")), bool(entry.get("parent_existed")))


def revert_json_target(config_dir: Path, rel: str, entry: dict[str, Any], warnings: list[str]) -> None:
    sym = find_symlink_in_relpath(config_dir, rel)
    if sym is not None:
        warnings.append(f"skipping restore of {rel}: {sym} is a symlink")
        return

    path = config_dir / rel
    if not path.is_file():
        return

    data = read_json(path)
    if data is None:
        warnings.append(f"skipping restore of {rel}: file is no longer valid JSON")
        return

    recorded: dict[str, dict[str, Any]] = entry.get("keys") or {}
    changed = False
    for dotted, info in recorded.items():
        exists_now, cur_val = get_json_path(data, dotted)
        if exists_now and matches_ours(cur_val, info["ours"]):
            if info["old"] == ABSENT:
                delete_json_path(data, dotted)
            else:
                set_json_path(data, dotted, info["old"])
            changed = True

    if changed:
        if not data and not entry.get("existed"):
            path.unlink(missing_ok=True)
            if not entry.get("parent_existed") and path.parent.is_dir():
                try:
                    path.parent.rmdir()
                except OSError:
                    pass
        else:
            atomic_write_json(path, data, sort_keys=False)


def revert_css_target(config_dir: Path, rel: str, entry: dict[str, Any], warnings: list[str]) -> None:
    sym = find_symlink_in_relpath(config_dir, rel)
    if sym is not None:
        warnings.append(f"skipping restore of {rel}: {sym} is a symlink")
        return

    path = config_dir / rel
    if not path.is_file():
        return

    current_content = path.read_text(encoding="utf-8")
    if not matches_ours(current_content, entry.get("ours_content")):
        return

    if entry.get("existed"):
        atomic_write_text(path, entry.get("old_content") or "")
    else:
        path.unlink(missing_ok=True)
        if not entry.get("parent_existed") and path.parent.is_dir():
            try:
                path.parent.rmdir()
            except OSError:
                pass


def qt_font(family: str, size: int) -> str:
    """Regular weight. In this short form Qt 5 and 6 both use the old scale: 50 is regular, 400 the heaviest."""
    return f"{family},{size},-1,5,50,0,0,0,0,0"


def shade(accent: str, dark: bool) -> tuple[int, int, int]:
    """The accent as text or outline: lighter on dark, darker on light (as styles/windows/Looks.qml)."""
    red, green, blue = (int(accent[i : i + 2], 16) / 255 for i in (1, 3, 5))
    hue, light, saturation = colorsys.rgb_to_hls(red, green, blue)
    light = max(light, 0.65) if dark else min(light, 0.38)
    red, green, blue = (round(c * 255) for c in colorsys.hls_to_rgb(hue, light, saturation))
    return red, green, blue


def text_on(accent: str) -> str:
    red, green, blue = (int(accent[i : i + 2], 16) for i in (1, 3, 5))
    return "0,0,0" if 0.299 * red + 0.587 * green + 0.114 * blue > 150 else "255,255,255"


def tint_scheme(text: str, accent: str, dark: bool) -> str:
    """Our KDE colour scheme with another accent: selection, focus, hover and links."""
    line_colour = ",".join(map(str, shade(accent, dark)))
    fill = ",".join(str(int(accent[i : i + 2], 16)) for i in (1, 3, 5))
    out, section = [], ""
    for line in text.splitlines():
        section = parse_section_name(line) or section
        key = line.split("=", 1)[0].strip()
        if section.startswith("Colors:"):
            if key in ("DecorationFocus", "DecorationHover"):
                line = f"{key}={line_colour}"
            elif section == "Colors:Selection":
                if key in ("BackgroundNormal", "BackgroundAlternate"):
                    line = f"{key}={fill}"
                elif key in ("ForegroundNormal", "ForegroundActive", "ForegroundInactive", "ForegroundLink"):
                    line = f"{key}={text_on(accent)}"
            elif key in ("ForegroundActive", "ForegroundLink"):
                line = f"{key}={line_colour}"
        out.append(line)
    return "\n".join(out) + "\n"


def tint_rgb(rgb: Sequence[int], hue_of: str, amount: int) -> tuple[int, int, int]:
    """A grey towards the hue of the accent, lightness kept (as shell/pieces/Tint.js)."""
    accent_hls = colorsys.rgb_to_hls(*(int(hue_of[i : i + 2], 16) / 255 for i in (1, 3, 5)))
    hue, saturation = accent_hls[0], amount / 100 * min(1.0, accent_hls[2] * 3)
    light = colorsys.rgb_to_hls(*(c / 255 for c in rgb))[1]
    red, green, blue = (round(c * 255) for c in colorsys.hls_to_rgb(hue, light, saturation))
    return red, green, blue


def tint_greys(text: str, hue_of: str, amount: int) -> str:
    """The grey backgrounds of a KDE colour scheme, tinted. Text and the selection stay."""
    out, section = [], ""
    for line in text.splitlines():
        section = parse_section_name(line) or section
        match = re.fullmatch(r"(\w+)=(\d+),(\d+),(\d+)", line.strip())
        surface = section == "WM" or (section.startswith("Colors:") and section != "Colors:Selection")
        if match and surface and "foreground" not in match[1].lower():
            rgb = [int(v) for v in match.groups()[1:]]
            if max(rgb) - min(rgb) <= 16:
                line = f"{match[1]}={','.join(map(str, tint_rgb(rgb, hue_of, amount)))}"
        out.append(line)
    return "\n".join(out) + "\n"


def tint_css(hue_of: str, amount: int, dark: bool) -> str:
    """The surfaces GTK themes and libadwaita name."""
    greys = {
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
    values = {
        name: "#%02x%02x%02x" % tint_rgb((pair[not dark],) * 3, hue_of, amount) for name, pair in greys.items()
    }
    return (
        "".join(f"@define-color {name} {value};\n" for name, value in values.items())
        + f"window, .background {{ background-color: {values['window_bg_color']}; }}\n"
        + f"headerbar {{ background-color: {values['headerbar_bg_color']}; background-image: none; }}\n"
    )


def terminal_tint(resolved: dict[str, Any], profile: str) -> str | None:
    """A kitty include with the background of the style's theme, tinted."""
    name = profile + ("-light" if resolved["mode"] == "light" else "")
    theme = THEMES_ROOT.parent / "modules" / "terminal" / "kitty" / "themes" / f"{name}.conf"
    try:
        found = re.search(r"^background\s+#([0-9a-fA-F]{6})", theme.read_text(encoding="utf-8"), re.M)
    except OSError:
        return None
    if not found:
        return None
    rgb = [int(found[1][i : i + 2], 16) for i in (0, 2, 4)]
    return "background #%02x%02x%02x\n" % tint_rgb(rgb, resolved["hue"], resolved["tint"])


def luminance(rgb: Sequence[float]) -> float:
    red, green, blue = (c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in (v / 255 for v in rgb))
    return 0.2126 * red + 0.7152 * green + 0.0722 * blue


def contrast(one: Sequence[float], other: Sequence[float]) -> float:
    dark, light = sorted((luminance(one), luminance(other)))
    return (light + 0.05) / (dark + 0.05)


def readable(rgb: Sequence[int], grounds: Sequence[Sequence[int]]) -> tuple[int, ...]:
    """The nearest lightness of a colour that can be read on all these grounds, else the best there is."""
    hue, light, saturation = colorsys.rgb_to_hls(*(c / 255 for c in rgb))
    best, best_contrast = tuple(rgb), 0.0
    for step in range(101):
        for near in (light + step / 100, light - step / 100):
            tried = colorsys.hls_to_rgb(hue, max(0.0, min(1.0, near)), saturation)
            colour = tuple(round(c * 255) for c in tried) if step else tuple(rgb)
            least = min(contrast(colour, ground) for ground in grounds)
            if least >= READABLE:
                return colour
            if least > best_contrast:
                best, best_contrast = colour, least
    return best


def rgb_of(value: str) -> tuple[int, ...]:
    return tuple(int(v) for v in value.split(",")[:3])


def readable_scheme(text: str) -> str:
    """Links, visited links and grey text of a KDE colour scheme, readable where programs put them."""
    sections = read_ini_keys(text)
    changes: dict[str, dict[str, str | None]] = {}
    for section, keys in sections.items():
        if not section.startswith("Colors:"):
            continue
        shared_grounds = () if section == "Colors:Selection" else ("Colors:View", "Colors:Window")
        grounds = [rgb_of(keys[key]) for key in ("BackgroundNormal", "BackgroundAlternate")]
        grounds += [rgb_of(sections[other]["BackgroundNormal"]) for other in shared_grounds]
        for key in ("ForegroundLink", "ForegroundVisited", "ForegroundInactive"):
            changes.setdefault(section, {})[key] = ",".join(map(str, readable(rgb_of(keys[key]), grounds)))
    return patch_ini_text(text, changes)


def filled_scheme(text: str, colours: dict[str, str], dark: bool) -> str:
    """Caelestia's own template for Qt, with the colours the shell has now."""

    def value(match: re.Match[str]) -> str:
        wanted = match[1].strip()
        if wanted.startswith("mode ?"):
            for_dark, for_light = wanted.removeprefix("mode ? dark=").split(" | ")
            wanted = for_dark if dark else for_light
        if not wanted.endswith(".hex"):
            return wanted
        colour = colours[wanted.removesuffix(".hex")]
        return ",".join(str(int(colour[i : i + 2], 16)) for i in (0, 2, 4))

    return re.sub(r"#?\{\{(.*?)\}\}", value, text)


def kvantum_copy(text: str, scheme: dict[str, dict[str, str]]) -> str:
    """A Kvantum theme with the links of our colour scheme: it has its own, and they win over the palette."""
    general = read_ini_keys(text).get("GeneralColors", {})
    grounds = [
        tuple(int(general[key][i : i + 2], 16) for i in (1, 3, 5))
        for key in ("window.color", "base.color", "alt.base.color")
        if re.match(r"#[0-9a-fA-F]{6}", general.get(key, ""))
    ] or [rgb_of(scheme["Colors:Window"]["BackgroundNormal"])]
    links = {"link.color": "ForegroundLink", "link.visited.color": "ForegroundVisited"}
    return patch_ini_text(text, {"GeneralColors": {
        key: "#%02x%02x%02x" % readable(rgb_of(scheme["Colors:View"][role]), grounds) for key, role in links.items()
    }})


def qt6ct_palette(scheme: dict[str, dict[str, str]]) -> str | None:
    """A KDE colour scheme as the palette file of qt6ct; None when a colour is missing."""

    def colour(section: str, key: str) -> str:
        red, green, blue = (int(v) for v in scheme[f"Colors:{section}"][key].split(",")[:3])
        return f"#ff{red:02x}{green:02x}{blue:02x}"

    try:
        normal = [colour(*role) if role else "#ff000000" for role in QT6CT_ROLES]
        faint = colour("View", "ForegroundInactive")
        unfocused = [colour(*QT6CT_UNFOCUSED[i]) if i in QT6CT_UNFOCUSED else c for i, c in enumerate(normal)]
    except (KeyError, ValueError):
        return None
    disabled = [faint if i in QT6CT_TEXT_ROLES else c for i, c in enumerate(normal)]
    lines = (("active", normal), ("disabled", disabled), ("inactive", unfocused))
    return "[ColorScheme]\n" + "".join(f"{name}_colors={', '.join(colours)}\n" for name, colours in lines)


def accent_css(accent: str, dark: bool, gtk4: bool) -> str:
    """Accent for GTK: the names themes and libadwaita use, and the controls that have it built in."""
    line_colour = "#%02x%02x%02x" % shade(accent, dark)
    text = f"rgb({text_on(accent)})"
    names = {
        "accent_color": line_colour,
        "accent_bg_color": accent,
        "accent_fg_color": text,
        "theme_selected_bg_color": accent,
        "theme_selected_fg_color": text,
    }
    trough = "progressbar > trough > progress, scale > trough > highlight" if gtk4 else (
        "progressbar progress, scale highlight"
    )
    return (
        "".join(f"@define-color {name} {value};\n" for name, value in names.items())
        + f"switch:checked, check:checked, radio:checked, button.suggested-action, selection, {trough}"
        + f" {{ background-color: {accent}; color: {text}; }}\n"
    )


def build_qt_targets(
    config_dir: Path,
    resolved: dict[str, Any],
) -> tuple[dict[str, dict[str, dict[str, str]]], dict[str, dict[str, Any]], dict[str, str | None]]:
    """What Qt and KDE programs read: kdeglobals, qt6ct, qtengine and Kvantum."""
    ini_targets: dict[str, dict[str, dict[str, str]]] = {}
    kde_desired: dict[str, dict[str, str]] = {}
    if resolved.get("qt_style"):
        kde_desired["KDE"] = {"widgetStyle": resolved["qt_style"]}
    if resolved.get("icon_theme"):
        kde_desired["Icons"] = {"Theme": resolved["icon_theme"]}
    kde_general: dict[str, str] = {}
    if resolved.get("font"):
        size = resolved["font_size"]
        for key in ("font", "menuFont", "toolBarFont"):
            kde_general[key] = qt_font(resolved["font"], size)
        kde_general["smallestReadableFont"] = qt_font(resolved["font"], min(size, 8))
        kde_desired["WM"] = {"activeFont": qt_font(resolved["font"], size)}
    if resolved.get("mono_font"):
        kde_general["fixed"] = qt_font(resolved["mono_font"], resolved["mono_font_size"])

    own_scheme: str | None = None
    palette: str | None = None
    cs_file_str = resolved.get("kde_color_scheme_file")
    cs_path = Path(cs_file_str) if cs_file_str else None
    if resolved.get("kde_color_scheme") and cs_path and cs_path.is_file():
        try:
            cs_text = cs_path.read_text(encoding="utf-8")
        except OSError:
            cs_text = ""
        cs_sections = read_ini_keys(cs_text)
        name = str(resolved["kde_color_scheme"]).removesuffix(".colors")
        if cs_text and cs_path.parent == DEFAULT_PROFILES_DIR:
            # Ours: a copy, so that no path of a release gets into the user's files
            if resolved.get("colours"):
                cs_text = filled_scheme(cs_text, resolved["colours"], resolved["mode"] == "dark")
            if resolved.get("tint"):
                cs_text = tint_greys(cs_text, resolved["hue"], resolved["tint"])
            if resolved.get("accent"):
                cs_text = tint_scheme(cs_text, resolved["accent"], resolved["mode"] == "dark")
            cs_text = readable_scheme(cs_text)
            cs_sections = read_ini_keys(cs_text)
            own_scheme = cs_text
            name = cs_sections.get("General", {}).get("ColorScheme", name)
        kde_general["ColorScheme"] = name
        palette = qt6ct_palette(cs_sections)
        for sec_name, kvs in cs_sections.items():
            if (sec_name.startswith("Colors:") or sec_name == "WM" or sec_name.startswith("ColorEffects:")) and kvs:
                kde_desired.setdefault(sec_name, {}).update(kvs)

    if own_scheme:
        # The shades KDE derives from our colours: none, else bars get a grey of their own
        kde_desired.setdefault("KDE", {})["contrast"] = "0"
    if kde_general:
        kde_desired["General"] = kde_general
    if kde_desired:
        ini_targets["kdeglobals"] = kde_desired

    qt6ct_look: dict[str, str] = {}
    if palette:
        qt6ct_look.update(color_scheme_path=str(config_dir / QT6CT_PALETTE), custom_palette="true")
    if resolved.get("qt_style"):
        qt6ct_look["style"] = resolved["qt_style"]
    if resolved.get("icon_theme"):
        qt6ct_look["icon_theme"] = resolved["icon_theme"]
    qt6ct_fonts: dict[str, str] = {}
    if resolved.get("font"):
        qt6ct_fonts["general"] = f'"{qt_font(resolved["font"], resolved["font_size"])}"'
    if resolved.get("mono_font"):
        qt6ct_fonts["fixed"] = f'"{qt_font(resolved["mono_font"], resolved["mono_font_size"])}"'
    qt6ct_desired = {name: keys for name, keys in (("Appearance", qt6ct_look), ("Fonts", qt6ct_fonts)) if keys}
    if qt6ct_desired:
        ini_targets["qt6ct/qt6ct.conf"] = qt6ct_desired

    json_targets: dict[str, dict[str, Any]] = {}
    qtengine_desired: dict[str, Any] = {}
    if resolved.get("qt_style"):
        qtengine_desired["theme.style"] = resolved["qt_style"]
    if resolved.get("icon_theme"):
        qtengine_desired["theme.iconTheme"] = resolved["icon_theme"]
    if cs_path and cs_path.is_file():
        qtengine_desired["theme.colorScheme"] = str(config_dir / OWN_SCHEME) if own_scheme else str(cs_path)
    if resolved.get("font"):
        qtengine_desired["theme.font.family"] = resolved["font"]
        qtengine_desired["theme.font.size"] = resolved["font_size"]
    if resolved.get("mono_font"):
        qtengine_desired["theme.fontFixed.family"] = resolved["mono_font"]
        qtengine_desired["theme.fontFixed.size"] = resolved["mono_font_size"]
    if qtengine_desired:
        json_targets["qtengine/config.json"] = qtengine_desired

    css_targets: dict[str, str | None] = {OWN_SCHEME: own_scheme, QT6CT_PALETTE: palette}
    if resolved.get("kvantum_theme"):
        worn, source = resolved["kvantum_theme"], Path(resolved["kvantum_file"])
        # NAME# is the user's copy of a theme, its pictures stay those of the system:
        # https://github.com/tsujan/Kvantum/blob/master/Kvantum/style/Kvantum.cpp (setTheme)
        if own_scheme and source.is_relative_to(KVANTUM_ROOT):
            worn += "#"
            css_targets[f"Kvantum/{worn}/{worn}.kvconfig"] = kvantum_copy(
                source.read_text(encoding="utf-8"), cs_sections
            )
        ini_targets["Kvantum/kvantum.kvconfig"] = {"General": {"theme": worn}}

    return ini_targets, json_targets, css_targets


def build_desired_targets(
    config_dir: Path,
    resolved: dict[str, Any],
    warnings: list[str],
) -> tuple[dict[str, dict[str, dict[str, str]]], dict[str, dict[str, Any]], dict[str, str | None]]:
    """Build desired INI, JSON, and CSS edits using only installed themes."""
    installed = resolved["installed"]
    for field in ("gtk_theme", "qt_style", "icon_theme", "cursor_theme", "font", "mono_font"):
        if not installed.get(field):
            warnings.append(f"{field}: no installed theme matched; leaving user setting unchanged")

    prefer_dark = "1" if resolved["gtk_prefer_dark"] else "0"
    gtk_settings: dict[str, str] = {
        "gtk-application-prefer-dark-theme": prefer_dark,
        "gtk-decoration-layout": resolved["gtk_decoration_layout"],
    }
    if resolved.get("gtk_theme"):
        gtk_settings["gtk-theme-name"] = resolved["gtk_theme"]
    if resolved.get("icon_theme"):
        gtk_settings["gtk-icon-theme-name"] = resolved["icon_theme"]
    if resolved.get("cursor_theme"):
        gtk_settings["gtk-cursor-theme-name"] = resolved["cursor_theme"]
        gtk_settings["gtk-cursor-theme-size"] = str(resolved["cursor_size"])
    if resolved.get("font"):
        gtk_settings["gtk-font-name"] = f"{resolved['font']} {resolved['font_size']}"

    ini_targets: dict[str, dict[str, dict[str, str]]] = {
        "gtk-3.0/settings.ini": {"Settings": dict(gtk_settings)},
        "gtk-4.0/settings.ini": {"Settings": dict(gtk_settings)},
    }

    qt_ini, json_targets, qt_css = build_qt_targets(config_dir, resolved)
    ini_targets.update(qt_ini)

    # Disable caelestia-lib's gtk/qt writers while a profile owns GTK/Qt themes.
    json_targets["caelestia/config.json"] = {
        "theme.targets.gtk": False,
        "theme.targets.qt": False,
    }

    # Real CSS files (never symlinks into installed themes):
    # - gtk-3.0/gtk.css: clear stale caelestia @define-color overrides when we set a GTK theme
    # - gtk-4.0/gtk*.css: @import url("file://...") when gtk4_css is enabled
    css_targets: dict[str, str | None] = {
        "gtk-3.0/gtk.css": MANAGED_CSS_HEADER if resolved.get("gtk_theme") else None,
        "gtk-4.0/gtk.css": None,
        "gtk-4.0/gtk-dark.css": None,
        **qt_css,
    }
    if resolved.get("gtk4_css") and resolved.get("gtk_theme_dir"):
        src_gtk4 = Path(resolved["gtk_theme_dir"]) / "gtk-4.0"
        if src_gtk4.is_dir():
            for fname in ("gtk.css", "gtk-dark.css"):
                src_item = src_gtk4 / fname
                if src_item.is_file():
                    uri = "file://" + quote(str(src_item.resolve()))  # as_uri() loads all of urllib.request
                    css_targets[f"gtk-4.0/{fname}"] = f'{MANAGED_CSS_HEADER}@import url("{uri}");\n'
    # Our own rules (a file beside the profiles) go after the theme's, in GTK 3 and 4
    if resolved.get("gtk_extra_css") and resolved.get("gtk_theme"):
        extra_file = DEFAULT_PROFILES_DIR / Path(resolved["gtk_extra_css"]).name
        if extra_file.is_file():
            extra = extra_file.read_text(encoding="utf-8")
            for name in ("gtk-3.0/gtk.css", "gtk-4.0/gtk.css", "gtk-4.0/gtk-dark.css"):
                if css_targets[name] or resolved["gtk_extra_css_alone"]:
                    css_targets[name] = (css_targets[name] or MANAGED_CSS_HEADER) + extra

    if resolved.get("accent") and resolved.get("gtk_theme"):
        for name in ("gtk-3.0/gtk.css", "gtk-4.0/gtk.css", "gtk-4.0/gtk-dark.css"):
            if css_targets[name]:
                css_targets[name] += accent_css(resolved["accent"], resolved["mode"] == "dark", "4.0" in name)

    css_targets[TERMINAL_TINT] = None
    if resolved.get("tint"):
        for name in ("gtk-3.0/gtk.css", "gtk-4.0/gtk.css", "gtk-4.0/gtk-dark.css"):
            if css_targets[name]:
                css_targets[name] += tint_css(resolved["hue"], resolved["tint"], resolved["mode"] == "dark")
        css_targets[TERMINAL_TINT] = terminal_tint(resolved, resolved["profile"])

    return ini_targets, json_targets, css_targets


LIGHT_OR_DARK = "org.gnome.desktop.interface:color-scheme"


def normalize_gsettings_val(val: str) -> str:
    return val.strip().strip("'\"")


def matches_gsettings_ours(cur: str, raw_ours: Any) -> bool:
    norm_cur = normalize_gsettings_val(cur)
    return any(norm_cur == normalize_gsettings_val(str(v)) for v in ours_list(raw_ours))


def gsettings_reader(run_cmd: CmdRunner) -> Callable[[str, str], tuple[int, str]]:
    """Like `gsettings get`, but asks once for all keys of a schema"""
    known: dict[str, dict[str, str]] = {}

    def get(schema: str, key: str) -> tuple[int, str]:
        if schema not in known:
            _, out = run_cmd(["gsettings", "list-recursively", schema], 3.0)
            lines = [line.split(" ", 2) for line in out.splitlines()]
            known[schema] = {line[1]: line[2] for line in lines if len(line) == 3 and line[0] == schema}
        if key in known[schema]:
            return 0, known[schema][key]
        return run_cmd(["gsettings", "get", schema, key], 3.0)

    return get


def apply_live_settings(
    resolved: dict[str, Any],
    backup: dict[str, Any],
    backup_path: Path,
    run_cmd: CmdRunner,
) -> list[str]:
    warnings: list[str] = []

    if os.environ.get("DBUS_SESSION_BUS_ADDRESS") and shutil.which("gsettings"):
        pairs: list[tuple[str, str, str]] = [
            ("org.gnome.desktop.interface", "color-scheme", resolved["color_scheme"]),
        ]
        if resolved.get("gtk_decoration_layout"):
            pairs.append(("org.gnome.desktop.wm.preferences", "button-layout", resolved["gtk_decoration_layout"]))
        if resolved.get("gtk_theme"):
            pairs.append(("org.gnome.desktop.interface", "gtk-theme", resolved["gtk_theme"]))
        if resolved.get("icon_theme"):
            pairs.append(("org.gnome.desktop.interface", "icon-theme", resolved["icon_theme"]))
        if resolved.get("cursor_theme"):
            pairs.append(("org.gnome.desktop.interface", "cursor-theme", resolved["cursor_theme"]))
            pairs.append(("org.gnome.desktop.interface", "cursor-size", str(resolved["cursor_size"])))
        if resolved.get("font"):
            pairs.append(("org.gnome.desktop.interface", "font-name", f"{resolved['font']} {resolved['font_size']}"))
        if resolved.get("mono_font"):
            pairs.append(
                (
                    "org.gnome.desktop.interface",
                    "monospace-font-name",
                    f"{resolved['mono_font']} {resolved['mono_font_size']}",
                )
            )

        desired_compounds = {f"{schema}:{key}" for schema, key, _ in pairs}
        pending_gs = copy.deepcopy(backup["gsettings"])
        final_gs = copy.deepcopy(backup["gsettings"])
        to_revert: list[tuple[str, str, str]] = []

        read = gsettings_reader(run_cmd)
        there: set[tuple[str, str]] = set()

        # Plan dropped gsettings keys (keep in pending_gs until restored, remove from final_gs).
        for compound in list(final_gs.keys()):
            if compound in desired_compounds:
                continue
            info = final_gs[compound]
            if ":" in compound and isinstance(info, dict):
                schema, key = compound.split(":", 1)
                rc, cur = read(schema, key)
                if rc == 0 and matches_gsettings_ours(cur, info.get("ours")):
                    old_val = str(info.get("old", ""))
                    if old_val != "":
                        to_revert.append((schema, key, old_val))
                else:
                    pending_gs.pop(compound, None)
            del final_gs[compound]

        # Plan updated gsettings keys (keep [prev, new] in pending_gs, [new] in final_gs).
        for schema, key, val in pairs:
            compound = f"{schema}:{key}"
            rc, cur = read(schema, key)
            if rc == 0 and normalize_gsettings_val(cur) == normalize_gsettings_val(val):
                there.add((schema, key))
            if compound not in final_gs:
                if rc == 0 and cur != "":
                    pending_gs[compound] = {"old": cur, "ours": [val]}
                    final_gs[compound] = {"old": cur, "ours": [val]}
            else:
                prev_info = final_gs[compound]
                if rc == 0 and cur != "" and not matches_gsettings_ours(cur, prev_info.get("ours")):
                    pending_gs[compound] = {"old": cur, "ours": [val]}
                    final_gs[compound] = {"old": cur, "ours": [val]}
                else:
                    pending_gs[compound] = {"old": prev_info["old"], "ours": merge_ours(prev_info.get("ours"), val)}
                    final_gs[compound] = {"old": prev_info["old"], "ours": [val]}

        # Phase 1: persist pending gsettings backup BEFORE calling gsettings set.
        backup["gsettings"] = pending_gs
        atomic_write_json(backup_path, backup, sort_keys=True)

        # Phase 2: apply live gsettings changes.
        for schema, key, old_val in to_revert:
            set_rc, out = run_cmd(["gsettings", "set", schema, key, old_val], 3.0)
            if set_rc != 0:
                warnings.append(f"gsettings restore {schema} {key}: {out}")
        for schema, key, val in pairs:
            if (schema, key) in there:
                continue
            code, out = run_cmd(["gsettings", "set", schema, key, val], 3.0)
            if code != 0:
                warnings.append(f"gsettings set {schema} {key}: {out}")

        # Phase 3: narrow backup to final gsettings values.
        backup["gsettings"] = final_gs
        atomic_write_json(backup_path, backup, sort_keys=True)

    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE") and shutil.which("hyprctl"):
        if resolved.get("cursor_theme"):
            code, out = run_cmd(
                ["hyprctl", "setcursor", resolved["cursor_theme"], str(resolved["cursor_size"])],
                3.0,
            )
            if code != 0:
                warnings.append(f"hyprctl setcursor: {out}")

    return warnings


def restore_live_settings(backup: dict[str, Any], run_cmd: CmdRunner) -> list[str]:
    warnings: list[str] = []
    saved_gs: dict[str, dict[str, Any]] = backup.get("gsettings") or {}

    if saved_gs and os.environ.get("DBUS_SESSION_BUS_ADDRESS") and shutil.which("gsettings"):
        for compound, info in saved_gs.items():
            if ":" not in compound or not isinstance(info, dict):
                continue
            schema, key = compound.split(":", 1)
            code, cur = run_cmd(["gsettings", "get", schema, key], 3.0)
            if code == 0 and not matches_gsettings_ours(cur, info.get("ours")):
                continue
            old_val = str(info.get("old", ""))
            if old_val != "":
                rc, out = run_cmd(["gsettings", "set", schema, key, old_val], 3.0)
                if rc != 0:
                    warnings.append(f"gsettings restore {schema} {key}: {out}")

    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE") and shutil.which("hyprctl"):
        cur_info = saved_gs.get("org.gnome.desktop.interface:cursor-theme")
        size_info = saved_gs.get("org.gnome.desktop.interface:cursor-size")
        if isinstance(cur_info, dict) and cur_info.get("old"):
            cursor_name = normalize_gsettings_val(str(cur_info["old"]))
            cursor_size = (
                normalize_gsettings_val(str(size_info["old"]))
                if isinstance(size_info, dict) and size_info.get("old")
                else "24"
            )
            if cursor_name:
                rc, out = run_cmd(["hyprctl", "setcursor", cursor_name, cursor_size], 3.0)
                if rc != 0:
                    warnings.append(f"hyprctl setcursor restore: {out}")

    return warnings


def shell_look(state_dir: Path) -> dict[str, Any] | None:
    """For "default": the colours the shell shows now, and nothing else of the programs."""
    scheme = read_json(state_dir.parent / SHELL_SCHEME) or {}
    colours, template = scheme.get("colours"), DEFAULT_PROFILES_DIR / "default.colors"
    if not isinstance(colours, dict) or scheme.get("mode") not in VALID_MODES or not template.is_file():
        return None
    wanted = re.findall(r"(\w+)\.hex", template.read_text(encoding="utf-8"))
    if not all(re.fullmatch(r"[0-9a-fA-F]{6}", str(colours.get(name))) for name in wanted):
        return None
    return {
        "mode": scheme["mode"],
        "color_scheme": f"prefer-{scheme['mode']}",
        "colours": colours,
        "kde_color_scheme": "MudaDefault",
        "kde_color_scheme_file": str(template),
    }


def apply_profile(
    profile: str,
    *,
    mode: str = "dark",
    fallback: str | None = None,
    accent: str | None = None,
    tint: int = 0,
    hue: str | None = None,
    pointer: Sequence[str] = (),
    config_dir: Path,
    state_dir: Path,
    profiles_dir: Path = DEFAULT_PROFILES_DIR,
    search_paths: SearchPaths | None = None,
    live: bool = True,
    run_cmd: CmdRunner = default_run_cmd,
) -> dict[str, Any]:
    if not is_safe_name(profile):
        raise ValueError(f"invalid profile name: {profile!r}")
    if fallback is not None and fallback != "" and not is_safe_name(fallback):
        raise ValueError(f"invalid fallback profile name: {fallback!r}")

    if accent and not re.fullmatch(r"#[0-9a-fA-F]{6}", accent):
        raise ValueError(f"invalid accent colour: {accent!r}; expected #rrggbb")

    plain = profile == "default" or (fallback == "default" and not (profiles_dir / f"{profile}.json").is_file())
    if plain:
        look = shell_look(state_dir)
        if look is None:
            return reset_profile(config_dir=config_dir, state_dir=state_dir, live=live, run_cmd=run_cmd)
        profile, fallback, mode, resolved, spec_path = "default", None, look["mode"], look, None
    else:
        spec, spec_path = load_profile_spec(profile, fallback=fallback, profiles_dir=profiles_dir)
        paths = search_paths or SearchPaths.system_defaults(config_dir)
        resolved = resolve_profile(spec, mode=mode, paths=paths, run_cmd=run_cmd, pointer=pointer)
        if accent:
            resolved["accent"] = accent.lower()
        hue = hue or accent
        if tint > 0 and hue and re.fullmatch(r"#[0-9a-fA-F]{6}", hue):
            resolved.update(tint=min(tint, 100), hue=hue.lower(), profile=profile)
        own_fonts(resolved, state_dir, paths, run_cmd)

    with state_lock(state_dir):
        backup_path = state_dir / BACKUP_FILENAME
        state_path = state_dir / STATE_FILENAME

        base_backup = load_or_init_backup(backup_path, config_dir)
        pending_backup = copy.deepcopy(base_backup)
        final_backup = copy.deepcopy(base_backup)
        warnings: list[str] = []

        if plain:
            ini_targets, json_targets, css_targets = build_qt_targets(config_dir, resolved)
            json_targets["caelestia/config.json"] = {"theme.targets.qt": False}
        else:
            ini_targets, json_targets, css_targets = build_desired_targets(config_dir, resolved, warnings)

        # Phase 1: plan every file mutation into pending_backup ([prev, new]) and final_backup ([new]).
        ini_ops = plan_ini_updates(config_dir, ini_targets, pending_backup, final_backup, warnings)
        json_ops = plan_json_updates(config_dir, json_targets, pending_backup, final_backup, warnings)
        css_ops = plan_css_updates(config_dir, css_targets, pending_backup, final_backup, warnings)

        # Phase 2: write-ahead persist pending_backup BEFORE mutating any user config file.
        atomic_write_json(backup_path, pending_backup, sort_keys=True)

        # Phase 3: apply planned file mutations.
        for rel, content, existed, parent_existed in ini_ops:
            execute_text_op(config_dir, rel, content, existed, parent_existed)
        for rel, data, existed, parent_existed in json_ops:
            execute_json_op(config_dir, rel, data, existed, parent_existed)
        for rel, content, existed, parent_existed in css_ops:
            execute_text_op(config_dir, rel, content, existed, parent_existed)
        offer_scheme(config_dir, css_targets.get(OWN_SCHEME) or installed_scheme(resolved))

        # Phase 4: commit final_backup (narrowing `ours` to [new] and dropping reverted entries).
        atomic_write_json(backup_path, final_backup, sort_keys=True)

        if live and plain:
            kept = {k: v for k, v in final_backup["gsettings"].items() if k == LIGHT_OR_DARK}
            others = {k: v for k, v in final_backup["gsettings"].items() if k != LIGHT_OR_DARK}
            warnings.extend(restore_live_settings({"gsettings": others}, run_cmd))
            final_backup["gsettings"] = kept
            atomic_write_json(backup_path, final_backup, sort_keys=True)
            warnings.extend(apply_live_settings(resolved, final_backup, backup_path, run_cmd))
        elif live:
            warnings.extend(apply_live_settings(resolved, final_backup, backup_path, run_cmd))

        state_payload = {
            "active": profile,
            "fallback": fallback,
            "mode": mode,
            "spec_file": str(spec_path) if spec_path else None,
            "applied": True,
            "resolved": resolved,
            "warnings": warnings,
        }
        atomic_write_json(state_path, state_payload, sort_keys=True)
        return state_payload


def reset_profile(
    *,
    config_dir: Path,
    state_dir: Path,
    live: bool = True,
    run_cmd: CmdRunner = default_run_cmd,
) -> dict[str, Any]:
    with state_lock(state_dir):
        backup_path = state_dir / BACKUP_FILENAME
        state_path = state_dir / STATE_FILENAME

        warnings: list[str] = []
        restored = False

        if backup_path.exists():
            backup = load_or_init_backup(backup_path, config_dir)

            for rel, entry in backup["ini"].items():
                revert_ini_target(config_dir, rel, entry, warnings)
            for rel, entry in backup["json"].items():
                revert_json_target(config_dir, rel, entry, warnings)
            for rel, entry in backup["css"].items():
                revert_css_target(config_dir, rel, entry, warnings)
            offer_scheme(config_dir, None)

            if live:
                warnings.extend(restore_live_settings(backup, run_cmd))

            backup_path.unlink(missing_ok=True)
            restored = True

        state_payload = {
            "active": "default",
            "fallback": None,
            "mode": None,
            "applied": False,
            "restored": restored,
            "warnings": warnings,
        }
        atomic_write_json(state_path, state_payload, sort_keys=True)
        return state_payload


def get_status(state_dir: Path) -> dict[str, Any]:
    state = read_json(state_dir / STATE_FILENAME)
    backup_exists = (state_dir / BACKUP_FILENAME).is_file()
    if state is None:
        return {
            "active": "default",
            "fallback": None,
            "mode": None,
            "applied": False,
            "has_backup": backup_exists,
        }
    state["has_backup"] = backup_exists
    return state


def list_profiles(
    profiles_dir: Path = DEFAULT_PROFILES_DIR,
    search_paths: SearchPaths | None = None,
    config_dir: Path | None = None,
    run_cmd: CmdRunner = default_run_cmd,
) -> dict[str, Any]:
    cfg = config_dir or Path(os.environ.get("XDG_CONFIG_HOME") or (Path.home() / ".config"))
    paths = search_paths or SearchPaths.system_defaults(cfg)
    result: dict[str, Any] = {}
    if not profiles_dir.is_dir():
        return result
    for path in sorted(profiles_dir.glob("*.json")):
        name = path.stem
        if not is_safe_name(name):
            continue
        spec, _ = load_profile_spec(name, profiles_dir=profiles_dir)
        result[name] = {
            "description": spec.get("description", ""),
            "dark": resolve_profile(spec, "dark", paths, run_cmd=run_cmd),
            "light": resolve_profile(spec, "light", paths, run_cmd=run_cmd),
        }
    return result


def default_config_dir() -> Path:
    return Path(os.environ.get("XDG_CONFIG_HOME") or (Path.home() / ".config"))


def default_scheme_file() -> Path:
    return Path(os.environ.get("XDG_DATA_HOME") or (Path.home() / ".local" / "share")) / "color-schemes" / "Muda.colors"


def installed_scheme(resolved: dict[str, Any]) -> str | None:
    try:
        return Path(resolved.get("kde_color_scheme_file") or "").read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError):
        return None


def offer_scheme(config_dir: Path, scheme: str | None) -> None:
    """themes/kdeglobals names it for every KDE program: https://github.com/KDE/kcolorscheme/blob/v6.33.0/src/kcolorschememanager.cpp"""
    if config_dir != default_config_dir():
        return
    if scheme:
        atomic_write_text(default_scheme_file(), scheme)
    else:
        default_scheme_file().unlink(missing_ok=True)


def default_state_dir() -> Path:
    base = Path(os.environ.get("XDG_STATE_HOME") or (Path.home() / ".local" / "state"))
    return base / "muda"


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="themes/apply.py",
        description="Apply or revert per-profile GTK, Qt, icon, cursor, and font themes.",
    )
    sub = parser.add_subparsers(dest="command", required=True)

    p_apply = sub.add_parser("apply", help="Apply a profile's theme settings (reversibly).")
    p_apply.add_argument("profile", help="Profile name (e.g. windows, nothing, default)")
    p_apply.add_argument("--mode", choices=VALID_MODES, default="dark")
    p_apply.add_argument("--fallback", default=None, help="Parent profile name if <profile>.json is absent")
    p_apply.add_argument("--accent", default=None, help="Accent colour #rrggbb in place of the profile's own")
    p_apply.add_argument("--tint", type=int, default=0, help="0-100: how far greys go towards --hue")
    p_apply.add_argument("--hue", default=None, help="Accent colour the tint takes its hue from")
    p_apply.add_argument("--pointer", default="", help="STYLE,THEME,...: pointers the profile of the shell names itself")
    p_apply.add_argument("--config-dir", type=Path, default=None)
    p_apply.add_argument("--state-dir", type=Path, default=None)
    p_apply.add_argument("--profiles-dir", type=Path, default=DEFAULT_PROFILES_DIR)
    p_apply.add_argument("--no-live", action="store_true", help="Skip live gsettings and hyprctl calls")

    p_reset = sub.add_parser("reset", help="Restore previously modified theme keys.")
    p_reset.add_argument("--config-dir", type=Path, default=None)
    p_reset.add_argument("--state-dir", type=Path, default=None)
    p_reset.add_argument("--no-live", action="store_true", help="Skip live gsettings and hyprctl calls")

    p_status = sub.add_parser("status", help="Show active theme state as JSON.")
    p_status.add_argument("--state-dir", type=Path, default=None)

    p_list = sub.add_parser("list", help="List available theme profiles and resolved themes.")
    p_list.add_argument("--profiles-dir", type=Path, default=DEFAULT_PROFILES_DIR)
    p_list.add_argument("--config-dir", type=Path, default=None)

    return parser


def main(argv: Sequence[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)

    try:
        if args.command == "apply":
            res = apply_profile(
                args.profile,
                mode=args.mode,
                fallback=args.fallback,
                accent=args.accent,
                tint=args.tint,
                hue=args.hue,
                pointer=args.pointer.split(",") if args.pointer else (),
                config_dir=args.config_dir or default_config_dir(),
                state_dir=args.state_dir or default_state_dir(),
                profiles_dir=args.profiles_dir,
                live=not args.no_live,
            )
            if AS_USUAL and not any(w.startswith(("gsettings", "hyprctl")) for w in res["warnings"]):
                unchanged.remember(sys.argv[1:])
            print(json.dumps(res, indent=2, sort_keys=True, ensure_ascii=False))
            return 0

        if args.command == "reset":
            res = reset_profile(
                config_dir=args.config_dir or default_config_dir(),
                state_dir=args.state_dir or default_state_dir(),
                live=not args.no_live,
            )
            print(json.dumps(res, indent=2, sort_keys=True, ensure_ascii=False))
            return 0

        if args.command == "status":
            res = get_status(args.state_dir or default_state_dir())
            print(json.dumps(res, indent=2, sort_keys=True, ensure_ascii=False))
            return 0

        if args.command == "list":
            res = list_profiles(
                profiles_dir=args.profiles_dir,
                config_dir=args.config_dir,
            )
            print(json.dumps(res, indent=2, sort_keys=True, ensure_ascii=False))
            return 0
    except (ValueError, FileNotFoundError, OSError) as exc:
        print(json.dumps({"ok": False, "error": str(exc)}), file=sys.stderr)
        return 1

    return 2


if __name__ == "__main__":
    raise SystemExit(main())
