#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# New: looked at spelling.py and metered.py of this tree; which languages are wanted and how they are added is Flatpak's own work
"""The languages of programs from Flathub.

  flatpak_words.py look    { ok, languages: ["es"], bytes }   wanted and not here; bytes: about, unpacked, as much as the languages here take
  flatpak_words.py load    { ok, error }   error: offline, space, or what Flatpak said last

Without a setting of its own Flatpak wants the language of the system and those of the accounts (AccountsService). An update that
names a language part adds what is wanted and keeps what is there, without a password:
https://github.com/flatpak/flatpak/blob/1.18.6/common/flatpak-transaction.c#L2745
"""
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

PLACES = {
    "--system": Path(os.environ.get("FLATPAK_SYSTEM_DIR") or "/var/lib/flatpak"),
    "--user": Path(os.environ.get("FLATPAK_USER_DIR") or Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share") / "flatpak"),
}
TROUBLE = {
    "offline": r"resolve host|could(n't| not) (resolve|connect)|timeout|timed out|network is unreachable",
    "space": r"no space left|not enough disk space|min-free-space",
}


def language():
    """ "es": of the system as it is set now, the one of this session can be older"""
    try:
        said = Path("/etc/locale.conf").read_text()
    except OSError:
        said = f"LANG={os.environ.get('LANG', '')}"
    found = re.search(r"^LANG=\"?([a-z]{2,3})(?=[_.@\"\s]|$)", said, re.M)
    return found[1] if found else "en"


def flatpak(*args):
    # Without LANGUAGE it wants every language for programs of one user: https://github.com/flatpak/flatpak/blob/1.18.6/common/flatpak-dir.c#L17909
    return subprocess.run(["flatpak", *args], capture_output=True, text=True, errors="replace", stdin=subprocess.DEVNULL,
                          env={**os.environ, "LC_ALL": "C.UTF-8", "LANGUAGE": language()}, check=False)


def wanted(config):
    """ "languages: *unset* (default: en;es)" or "languages: en;es"; nothing for every language"""
    said = re.search(r"^languages: (?:\*unset\* \(default: )?([^)\n]*)", config, re.M)
    return {one.strip("/ ") for one in said[1].split(";") if one.strip("/ ")} if said and "*" not in said[1] else set()


def parts(listed):
    """[(name, languages here)]; a part that is here whole has every language and is left out"""
    rows = re.findall(r"^(\S+\.Locale/\S+)\t.*partial \(([^)]*)\)", listed, re.M)
    return [(name, set(re.findall(r"/([\w@]+)", here))) for name, here in rows]


def weight(folder):
    return sum(f.lstat().st_size for f in folder.rglob("*") if f.is_file() and not f.is_symlink())


def missing(place):
    want = wanted(flatpak("config", place, "--list").stdout)
    if not want:
        return []
    return [(name, want - here, here) for name, here in parts(flatpak("list", place, "--all", "--columns=ref,options").stdout) if want - here]


def about(root, name, lacks, here):
    files = root / "runtime" / name / "active/files"
    return sum(weight(files / one) for one in here) // max(1, len(here)) * len(lacks)


def look():
    found = [(root, *part) for place, root in PLACES.items() if root.is_dir() for part in missing(place)]
    return {"ok": True, "languages": sorted({one for _, _, lacks, _ in found for one in lacks}), "bytes": sum(about(*part) for part in found)}


def load():
    for place, root in PLACES.items():
        names = [name for name, _, _ in missing(place)] if root.is_dir() else []
        if not names:
            continue
        done = flatpak("update", "-y", "--noninteractive", place, *names)
        if done.returncode:
            said = done.stderr.strip() or done.stdout.strip()
            return {"ok": False, "error": next((word for word, sign in TROUBLE.items() if re.search(sign, said, re.I)), said[-300:])}
    return {"ok": True}


if __name__ == "__main__":
    try:
        print(json.dumps({"look": look, "load": load}[sys.argv[1]]() if shutil.which("flatpak") else {"ok": True, "languages": [], "bytes": 0}))
    except OSError as error:
        print(json.dumps({"ok": False, "error": str(error)}))
