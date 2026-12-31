#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""A picture for a program as soon as it is installed: systemd watches the folders of programs, nothing of ours stays running.

  watch.py enable|disable
"""
from __future__ import annotations

import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import hooks  # noqa: E402

UNITS = Path(__file__).resolve().parent / "systemd"
WATCHER = "muda-icons-watch.path"


def _systemctl(*words: str) -> None:
    try:
        subprocess.run(["systemctl", "--user", *words], capture_output=True)
    except FileNotFoundError:
        pass


def enable(config: Path) -> None:
    for unit in UNITS.iterdir():
        hooks.write(config / "systemd" / "user" / unit.name, unit.read_bytes())
    _systemctl("daemon-reload")
    _systemctl("enable", "--now", WATCHER)


def disable(config: Path) -> None:
    ours = [path for unit in UNITS.iterdir() if (path := config / "systemd" / "user" / unit.name).is_file()]
    if not ours:
        return
    _systemctl("disable", "--now", WATCHER)
    for path in ours:
        path.unlink()
    _systemctl("daemon-reload")


if __name__ == "__main__":
    actions = {"enable": enable, "disable": disable}
    if len(sys.argv) < 2 or sys.argv[1] not in actions:
        sys.exit(__doc__)
    actions[sys.argv[1]](hooks.xdg("CONFIG"))
