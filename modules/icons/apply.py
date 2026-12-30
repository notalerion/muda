#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Module lifecycle manager for modules/icons/ (docs/MODULES.md contract).

Handles apply, undo, check, and env commands. Builds or activates Muda-Nothing
and Muda-Nothing-Light under our own XDG data folder ($XDG_DATA_HOME/muda/icons/)
when the active profile is `nothing`, and cleanly deactivates when switching to
`default` or on undo (never deleting user overrides or touching live desktop
configs outside our owned directories).

Performance: uses a build fingerprint (settings + overrides snapshot) and optional
release-prebuilt themes so `hook-apply` completes in <0.2 s when unchanged and
well inside the 10 s module hook timeout.
"""

from __future__ import annotations

import argparse
import contextlib
import fcntl
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any, Iterator

MODULE_DIR = Path(__file__).resolve().parent
REPO_ROOT = MODULE_DIR.parent.parent
if str(MODULE_DIR) not in sys.path:
    sys.path.insert(0, str(MODULE_DIR))

import build as B  # noqa: E402
from algo import ALGO_VERSION  # noqa: E402
import watch as W  # noqa: E402

LOCK_FILENAME = "icons.lock"
STATE_FILENAME = "icons-state.json"
FINGERPRINT_FILENAME = ".muda-icons-fingerprint.json"


def default_data_dir() -> Path:
    xdg = os.environ.get("XDG_DATA_HOME", "").strip()
    return Path(xdg) if xdg else (Path.home() / ".local" / "share")


def default_state_dir() -> Path:
    xdg = os.environ.get("XDG_STATE_HOME", "").strip()
    return (Path(xdg) if xdg else (Path.home() / ".local" / "state")) / "muda" / "icons"


def default_xdg_config_dir() -> Path:
    xdg = os.environ.get("XDG_CONFIG_HOME", "").strip()
    return Path(xdg) if xdg else (Path.home() / ".config")


def default_muda_config_dir() -> Path:
    user_dir = os.environ.get("MUDA_USER_DIR", "").strip()
    if user_dir:
        return Path(user_dir)
    return default_xdg_config_dir() / "muda"


@contextlib.contextmanager
def state_lock(state_dir: Path) -> Iterator[None]:
    state_dir.mkdir(parents=True, exist_ok=True)
    with open(state_dir / LOCK_FILENAME, "a+", encoding="utf-8") as fh:
        fcntl.flock(fh.fileno(), fcntl.LOCK_EX)
        try:
            yield
        finally:
            fcntl.flock(fh.fileno(), fcntl.LOCK_UN)


def atomic_write_json(path: Path, data: dict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix=".muda-st-", suffix=".tmp", dir=str(path.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            json.dump(data, fh, indent=2, sort_keys=True)
            fh.write("\n")
        os.replace(tmp, path)
    except Exception:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


def atomic_symlink(link: Path, target: str) -> None:
    link.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix=".muda-ln-", dir=str(link.parent))
    os.close(fd)
    os.unlink(tmp)
    os.symlink(target, tmp)
    os.replace(tmp, link)


def read_hook_stdin() -> dict[str, Any]:
    if sys.stdin.isatty():
        return {}
    raw = sys.stdin.read().strip()
    if not raw:
        return {}
    try:
        obj = json.loads(raw)
        return obj if isinstance(obj, dict) else {}
    except json.JSONDecodeError:
        return {}


def _overrides_digest(overrides_dir: Path) -> str:
    h = hashlib.sha256()
    if overrides_dir.is_dir():
        for p in sorted(overrides_dir.iterdir()):
            if p.is_file() and p.suffix.lower() in (".svg", ".png"):
                st = p.stat()
                h.update(f"{p.name}:{st.st_size}:{st.st_mtime_ns}\n".encode("utf-8"))
    return h.hexdigest()


def _build_fingerprint(
    app_style: str,
    dot_density: int,
    per_app: dict[str, str],
    overrides_dir: Path,
) -> dict[str, Any]:
    return {
        "algo": ALGO_VERSION,
        "appStyle": app_style,
        "dotDensity": dot_density,
        "perApp": dict(sorted(per_app.items())),
        "overridesDigest": _overrides_digest(overrides_dir),
    }


def _themes_ready(icons_root: Path, want_fp: dict[str, Any]) -> bool:
    fp_path = icons_root / FINGERPRINT_FILENAME
    dark_idx = icons_root / B.DARK_THEME / "index.theme"
    light_idx = icons_root / B.LIGHT_THEME / "index.theme"
    if not (fp_path.is_file() and dark_idx.is_file() and light_idx.is_file()):
        return False
    try:
        have = json.loads(fp_path.read_text(encoding="utf-8"))
        return have == want_fp
    except (OSError, json.JSONDecodeError):
        return False


def _seed_from_prebuilt(icons_root: Path, prebuilt_dir: Path) -> bool:
    """Copy release-prebuilt default themes into icons_root if available."""
    if not ((prebuilt_dir / B.DARK_THEME / "index.theme").is_file()
            and (prebuilt_dir / B.LIGHT_THEME / "index.theme").is_file()):
        return False
    for tname in (B.DARK_THEME, B.LIGHT_THEME):
        dst = icons_root / tname
        if dst.exists():
            shutil.rmtree(dst)
        shutil.copytree(prebuilt_dir / tname, dst, symlinks=True)
    return True


def apply_profile(
    profile: str,
    mode: str = "dark",
    settings: dict[str, Any] | None = None,
    *,
    data_dir: Path | None = None,
    state_dir: Path | None = None,
    muda_config_dir: Path | None = None,
    cache_dir: Path | None = None,
    desktop_dirs: list[Path] | None = None,
    prebuilt_dir: Path | None = None,
) -> dict[str, Any]:
    """Apply icons module for the active profile.

    Note: `muda_config_dir` is `~/.config/muda` (matching hook stdin `configDir`),
    NEVER appending `muda` twice.
    """
    settings = settings or {}
    d_dir = data_dir or default_data_dir()
    s_dir = state_dir or default_state_dir()
    mc_dir = muda_config_dir or default_muda_config_dir()
    icons_root = d_dir / "muda" / "icons"
    xdg_icons_dir = d_dir / "icons"
    current_link = icons_root / "current"
    overrides_dir = mc_dir / "icons" / "overrides" / "nothing"

    def _unlink_theme_exports() -> None:
        for tname in (B.DARK_THEME, B.LIGHT_THEME):
            link = xdg_icons_dir / tname
            if link.is_symlink():
                link.unlink()

    with state_lock(s_dir):
        if profile != "nothing":
            # default and non-nothing styles keep icons untouched; remove our active pointers
            if current_link.is_symlink() or current_link.exists():
                current_link.unlink()
            _unlink_theme_exports()
            st = {
                "format": 1,
                "active": False,
                "profile": profile,
                "mode": mode,
                "theme": "",
            }
            atomic_write_json(s_dir / STATE_FILENAME, st)
            return st

        app_style = str(settings.get("appStyle", "line")).strip().lower()
        if app_style not in ("line", "dots", "original"):
            app_style = "line"
        try:
            dot_density = int(settings.get("dotDensity", 24))
        except (TypeError, ValueError):
            dot_density = 24
        if dot_density not in (24, 32):
            dot_density = 24
        per_app = B.parse_per_app_overrides(settings.get("perAppOverrides", ""))

        theme_name = B.LIGHT_THEME if mode == "light" else B.DARK_THEME

        def activate() -> None:
            # Expose the themes to standard XDG icon discovery ($XDG_DATA_HOME/icons) via symlinks
            # without ever touching a real user-created directory of the same name.
            xdg_icons_dir.mkdir(parents=True, exist_ok=True)
            for tname in (B.DARK_THEME, B.LIGHT_THEME):
                export_link = xdg_icons_dir / tname
                if not export_link.exists() or export_link.is_symlink():
                    atomic_symlink(export_link, os.path.relpath(icons_root / tname, xdg_icons_dir))
            atomic_symlink(current_link, theme_name)

        want_fp = _build_fingerprint(app_style, dot_density, per_app, overrides_dir)
        if (icons_root / theme_name / "index.theme").is_file():
            activate()  # the ones of before, should the new build be cut short
        build_info: dict[str, Any]

        if _themes_ready(icons_root, want_fp):
            # Fast path: themes already built for exact settings + overrides (<20 ms)
            build_info = {"reused": True, "elapsedSec": 0.0}
        else:
            pb = prebuilt_dir or (REPO_ROOT / "build" / "icons")
            is_default_cfg = (
                app_style == "line"
                and dot_density == 24
                and not per_app
                and want_fp["overridesDigest"] == _overrides_digest(Path("/nonexistent"))
            )
            if is_default_cfg and _seed_from_prebuilt(icons_root, pb):
                atomic_write_json(icons_root / FINGERPRINT_FILENAME, want_fp)
                build_info = {"seededFromPrebuilt": str(pb), "elapsedSec": 0.0}
            else:
                build_info = B.build_themes(
                    icons_root,
                    app_style=app_style,
                    dot_density=dot_density,
                    per_app_overrides=per_app,
                    overrides_dir=overrides_dir,
                    cache_dir=cache_dir or B.default_cache_dir(),
                    desktop_dirs=desktop_dirs,
                )
                atomic_write_json(icons_root / FINGERPRINT_FILENAME, want_fp)

        activate()
        st = {
            "format": 1,
            "active": True,
            "profile": profile,
            "mode": mode,
            "theme": theme_name,
            "iconsDir": str(icons_root),
            "appStyle": app_style,
            "dotDensity": dot_density,
            "build": build_info,
        }
        atomic_write_json(s_dir / STATE_FILENAME, st)
        if data_dir is None and settings.get("autoConvert", True):
            # Programs installed since, and all of them the first time: up to half a minute, so not waited for
            subprocess.Popen(
                [sys.executable, str(Path(__file__).with_name("build.py")), "sync-installed", "--only-if-active",
                 "--app-style", app_style, "--dot-density", str(dot_density)],
                stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True,
            )
        return st


def undo_icons(
    *,
    data_dir: Path | None = None,
    state_dir: Path | None = None,
    xdg_config_dir: Path | None = None,
    use_systemctl: bool = True,
) -> dict[str, Any]:
    d_dir = data_dir or default_data_dir()
    s_dir = state_dir or default_state_dir()
    icons_root = d_dir / "muda" / "icons"
    xdg_icons_dir = d_dir / "icons"
    current_link = icons_root / "current"
    with state_lock(s_dir):
        if current_link.is_symlink() or current_link.exists():
            current_link.unlink()
        for tname in (B.DARK_THEME, B.LIGHT_THEME):
            link = xdg_icons_dir / tname
            if link.is_symlink():
                link.unlink()
        watcher_removed = W.remove_units(
            xdg_config_dir=xdg_config_dir or default_xdg_config_dir(),
            use_systemctl=use_systemctl,
        )
        state_file = s_dir / STATE_FILENAME
        if state_file.is_file():
            state_file.unlink()
    return {"ok": True, "active": False, "watcherRemoved": watcher_removed}


def check_icons(*, data_dir: Path | None = None, state_dir: Path | None = None) -> tuple[bool, str]:
    missing_tools = [t for t in ("python3", "rsvg-convert") if not shutil.which(t)]
    if missing_tools:
        return False, f"missing required tools: {', '.join(missing_tools)}"
    d_dir = data_dir or default_data_dir()
    icons_root = d_dir / "muda" / "icons"
    dark_idx = icons_root / B.DARK_THEME / "index.theme"
    light_idx = icons_root / B.LIGHT_THEME / "index.theme"
    built = dark_idx.is_file() and light_idx.is_file()
    return True, f"ok (themes {'built' if built else 'not yet built'})"


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="muda icons module manager")
    sub = ap.add_subparsers(dest="cmd", required=True)

    sub.add_parser("hook-apply")
    sub.add_parser("hook-undo")
    sub.add_parser("hook-check")

    p_app = sub.add_parser("apply")
    p_app.add_argument("profile")
    p_app.add_argument("--mode", choices=("dark", "light"), default="dark")
    p_app.add_argument("--app-style", default="line")
    p_app.add_argument("--dot-density", type=int, default=24)

    sub.add_parser("undo")
    sub.add_parser("env")

    ns = ap.parse_args(argv)

    if ns.cmd == "hook-apply":
        payload = read_hook_stdin()
        profile = str(payload.get("profile", "default"))
        mode = str(payload.get("mode", "dark"))
        settings = payload.get("settings") if isinstance(payload.get("settings"), dict) else {}
        s_dir = Path(payload["stateDir"]) / "icons" if payload.get("stateDir") else None
        # Per docs/MODULES.md, hook stdin configDir is already ~/.config/muda
        mc_dir = Path(payload["configDir"]) if payload.get("configDir") else None
        res = apply_profile(profile, mode, settings, state_dir=s_dir, muda_config_dir=mc_dir)
        print(json.dumps(res))
        return 0

    if ns.cmd == "hook-undo":
        payload = read_hook_stdin()
        s_dir = Path(payload["stateDir"]) / "icons" if payload.get("stateDir") else None
        mc_dir = Path(payload["configDir"]) if payload.get("configDir") else None
        xdg_cfg = mc_dir.parent if (mc_dir and mc_dir.name == "muda") else None
        res = undo_icons(state_dir=s_dir, xdg_config_dir=xdg_cfg)
        print(json.dumps(res))
        return 0

    if ns.cmd == "hook-check":
        payload = read_hook_stdin()
        s_dir = Path(payload["stateDir"]) / "icons" if payload.get("stateDir") else None
        ok, msg = check_icons(state_dir=s_dir)
        print(msg)
        return 0 if ok else 1

    if ns.cmd == "apply":
        res = apply_profile(
            ns.profile,
            ns.mode,
            {"appStyle": ns.app_style, "dotDensity": ns.dot_density},
        )
        print(json.dumps(res, indent=2))
        return 0

    if ns.cmd == "undo":
        print(json.dumps(undo_icons()))
        return 0

    if ns.cmd == "env":
        icons_parent = default_data_dir() / "muda"
        print(f"XDG_DATA_DIRS={icons_parent}:${{XDG_DATA_DIRS:-/usr/local/share:/usr/share}}")
        return 0

    return 2


if __name__ == "__main__":
    raise SystemExit(main())
