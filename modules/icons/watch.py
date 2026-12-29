#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Event-driven systemd user path unit helper for automatic new-app icon conversion.

Zero polling and zero resident process: systemd watches .desktop directories and
overrides via kernel inotify and runs a oneshot sync when a file changes.
Points strictly at the stable `%h/.local/share/muda/current/...` link (never a
versioned release path) and guards execution so inactive profiles do zero work.
Dry-run by default; pass --yes to write into $XDG_CONFIG_HOME/systemd/user.
"""

from __future__ import annotations

import argparse
import os
import shutil
import subprocess
from pathlib import Path

MODULE_DIR = Path(__file__).resolve().parent
SYSTEMD_SRC = MODULE_DIR / "systemd"
PATH_UNIT = "muda-icons-watch.path"
SVC_UNIT = "muda-icons-watch.service"


def user_systemd_dir(xdg_config_dir: Path | None = None) -> Path:
    if xdg_config_dir is not None:
        return xdg_config_dir / "systemd" / "user"
    xdg = os.environ.get("XDG_CONFIG_HOME", "").strip()
    base = Path(xdg) if xdg else (Path.home() / ".config")
    return base / "systemd" / "user"


def render_units() -> tuple[str, str]:
    path_txt = (SYSTEMD_SRC / PATH_UNIT).read_text(encoding="utf-8")
    svc_txt = (SYSTEMD_SRC / SVC_UNIT).read_text(encoding="utf-8")
    return path_txt, svc_txt


def remove_units(*, xdg_config_dir: Path | None = None, use_systemctl: bool = True) -> bool:
    """Remove installed user watcher units cleanly. Returns True if any file was removed."""
    dest_dir = user_systemd_dir(xdg_config_dir)
    path_dst = dest_dir / PATH_UNIT
    svc_dst = dest_dir / SVC_UNIT
    existed = path_dst.exists() or svc_dst.exists()
    if existed and use_systemctl and shutil.which("systemctl"):
        subprocess.run(["systemctl", "--user", "disable", "--now", PATH_UNIT], check=False, capture_output=True)
    for p in (path_dst, svc_dst):
        if p.exists() or p.is_symlink():
            p.unlink()
    if existed and use_systemctl and shutil.which("systemctl"):
        subprocess.run(["systemctl", "--user", "daemon-reload"], check=False, capture_output=True)
    return existed


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="Manage event-driven systemd user path unit for muda icons.")
    ap.add_argument("action", choices=("enable", "disable", "status"))
    ap.add_argument("--yes", action="store_true", help="Actually write/modify user systemd units (dry-run otherwise)")
    ap.add_argument("--no-systemctl", action="store_true", help="Write/remove files without invoking systemctl")
    ns = ap.parse_args(argv)

    dest_dir = user_systemd_dir()
    path_dst = dest_dir / PATH_UNIT
    svc_dst = dest_dir / SVC_UNIT

    if ns.action == "status":
        installed = path_dst.is_file() and svc_dst.is_file()
        print(f"units: {'installed' if installed else 'not installed'} ({dest_dir})")
        return 0

    if ns.action == "enable":
        path_txt, svc_txt = render_units()
        if not ns.yes:
            print(f"[dry-run] would write {path_dst} and {svc_dst}")
            return 0
        dest_dir.mkdir(parents=True, exist_ok=True)
        path_dst.write_text(path_txt, encoding="utf-8")
        svc_dst.write_text(svc_txt, encoding="utf-8")
        if not ns.no_systemctl and shutil.which("systemctl"):
            subprocess.run(["systemctl", "--user", "daemon-reload"], check=False)
            subprocess.run(["systemctl", "--user", "enable", "--now", PATH_UNIT], check=False)
        print(f"enabled {path_dst}")
        return 0

    if ns.action == "disable":
        if not ns.yes:
            print(f"[dry-run] would remove {path_dst} and {svc_dst}")
            return 0
        remove_units(use_systemctl=not ns.no_systemctl)
        print("disabled muda-icons-watch")
        return 0

    return 2


if __name__ == "__main__":
    raise SystemExit(main())
