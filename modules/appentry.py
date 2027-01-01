# SPDX-License-Identifier: GPL-3.0-or-later
# From: shell/profiles/services/desktop_files.py, its readers of .desktop files, which openagain.py had a second time
"""The entries of programs: https://specifications.freedesktop.org/desktop-entry-spec/latest/"""
import os
import re
import shlex
from pathlib import Path

import hooks


def folders() -> list[Path]:
    shared = os.environ.get("XDG_DATA_DIRS", "").strip() or "/usr/local/share:/usr/share"
    return [Path(d) / "applications" for d in [hooks.xdg("DATA"), *shared.split(":")] if d]


def file_of(name: str) -> Path | None:
    """name: its id with the ending; "kde-foo.desktop" may lie in a folder kde"""
    return next((path for d in folders() for path in (d / name, d / name.replace("-", "/", 1)) if path.is_file()), None)


def keys_of(path: Path) -> dict[str, str]:
    """Of its first section; empty when it cannot be read"""
    keys: dict[str, str] = {}
    try:
        lines = path.read_text(encoding="utf-8", errors="replace").split("\n")
    except OSError:
        return {}
    for line in lines:
        if line.startswith("[") and keys:
            break
        key, sep, value = line.partition("=")
        if sep and not line.startswith(("[", "#")):
            keys.setdefault(key.strip(), value.strip())
    return keys


def start_words(keys: dict[str, str]) -> list[str]:
    """Exec without the places for files: https://specifications.freedesktop.org/desktop-entry-spec/latest/exec-variables.html"""
    fields = {"%c": keys.get("Name", ""), "%%": "%"}
    return [re.sub(r"%[%a-zA-Z]", lambda m: fields.get(m[0], ""), word) for word in shlex.split(keys.get("Exec", ""))
            if word not in ("@@", "@@u", "%f", "%F", "%u", "%U", "%i", "%k")]
