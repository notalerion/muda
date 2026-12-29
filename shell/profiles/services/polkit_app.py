#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Name and picture of the program a password is asked for: polkit_app.py PATH [LANGUAGE]
# Only what root installed counts; an entry in the user's own folder could dress any program up.
# Prints only the path when there is no entry, more than one name, or the entry starts the program with arguments:
# then the file is an interpreter or a shell and the entry says nothing about this request.
import configparser
import json
import os
import shlex
import stat
import sys
from pathlib import Path

ENTRIES = Path("/usr/share/applications")


def of_root(path):
    """The file itself and every folder above it belong to root and nobody else can write there."""
    for part in (path, *path.parents):
        info = part.lstat()
        if info.st_uid != 0 or (not stat.S_ISLNK(info.st_mode) and info.st_mode & 0o022):
            return False
    return True


def program(word):
    if "/" in word:
        return os.path.realpath(word)
    return next((os.path.realpath(p) for p in (f"/usr/bin/{word}", f"/usr/sbin/{word}") if os.path.exists(p)), "")


def main(asked, language):
    real = Path(os.path.realpath(asked))
    if ".." in Path(asked).parts or not asked.startswith("/usr/") or not real.is_file() or not of_root(real):
        return {}
    found = {}
    for file in sorted(ENTRIES.glob("*.desktop")):
        try:
            if not of_root(Path(os.path.realpath(file))):
                continue
            reader = configparser.RawConfigParser(strict=False, delimiters=("=",), comment_prefixes=("#",))
            reader.optionxform = str
            reader.read_string(file.read_text(encoding="utf-8"))
            entry = reader["Desktop Entry"]
            words = shlex.split(entry.get("Exec", ""))
        except (OSError, ValueError, KeyError, configparser.Error):
            continue
        if entry.get("Type") != "Application" or entry.get("NoDisplay") == "true" or not words:
            continue
        if program(words[0]) != str(real) or any(not w.startswith("%") for w in words[1:]):
            continue
        name = entry.get(f"Name[{language}]") or entry.get(f"Name[{language.split('_')[0]}]") or entry.get("Name", "")
        icon = entry.get("Icon", "")
        found[name] = "" if "/" in icon and not icon.startswith("/usr/share/") else icon
    if len(found) != 1:
        return {}
    name, icon = found.popitem()
    return {"name": name, "icon": icon}


print(json.dumps({"path": sys.argv[1], **main(sys.argv[1], (sys.argv[2:] or ["en"])[0])}))
