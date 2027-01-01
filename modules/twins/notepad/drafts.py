#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# New: looked at the TabState files of Notepad in Windows 11 and at the swap files of Kate and Vim, which lie beside the file itself
"""Unsaved texts of Notepad, one file each, only for the user: ~/.local/state/muda/notepad/PID-NAME.json

  drafts.py keep PID-NAME      the draft as JSON on stdin, taken as it is -> { ok, kept }: not kept when its file lies in a vault, on a
                               locked drive, a share or anything else that is not plainly a disk, where the copy would lie open
  drafts.py forget PID-NAME
  drafts.py claim PID          -> { ok, drafts: [{ name, ...what was kept }] }: those whose Notepad runs no more; from now on they are PID's
"""
import json
import os
import re
import sys
import tempfile
from pathlib import Path

FOLDER = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "muda/notepad"
NAME = re.compile(r"(\d+)-([a-z0-9]+)")
FORMAT = 1
OPENED_VAULT = Path(os.path.realpath(Path.home() / "Vault"))


def place(name):
    if not NAME.fullmatch(name):
        raise ValueError("not the name of a draft")
    return FOLDER / f"{name}.json"


def mount_source(path):
    unescaped = lambda word: re.sub(r"\\([0-7]{3})", lambda m: chr(int(m[1], 8)), word)
    mounts = [line.split() for line in Path("/proc/self/mountinfo").read_text().splitlines()]
    above = [(unescaped(m[4]), unescaped(m[m.index("-") + 2])) for m in mounts if path.is_relative_to(unescaped(m[4]))]
    longest = max(len(place) for place, _ in above)
    return [source for place, source in above if len(place) == longest][-1]


def is_locked(block):
    uuid = block / "dm/uuid"
    return uuid.exists() and uuid.read_text().startswith("CRYPT-") or any(is_locked(b) for b in (block / "slaves").glob("*"))


def lies_open(path):
    folder = Path(os.path.realpath(path)).parent
    closed_it_is_an_ordinary_folder = folder.is_relative_to(OPENED_VAULT)
    if closed_it_is_an_ordinary_folder:
        return False
    if folder.stat().st_dev == FOLDER.stat().st_dev:
        return True
    block = Path("/sys/class/block") / Path(os.path.realpath(mount_source(folder))).name
    return block.exists() and not is_locked(block)


def keep(name):
    raw = sys.stdin.buffer.read()
    path = json.loads(raw)["path"]
    FOLDER.mkdir(mode=0o700, parents=True, exist_ok=True)
    if path and not lies_open(path):
        forget(name)
        return {"kept": False}
    fd, aside = tempfile.mkstemp(prefix=".draft-", dir=FOLDER)
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(raw)
            f.flush()
            os.fsync(f.fileno())
        os.replace(aside, place(name))
    except BaseException:
        os.unlink(aside)
        raise
    return {"kept": True}


def forget(name):
    place(name).unlink(missing_ok=True)
    return {}


def runs(pid):
    """Linux answers for the number of a thread too, and after a restart the old number is easily one of the new Notepad: Tgid tells"""
    process = Path("/proc") / pid
    try:
        return b"notepad.qml" in (process / "cmdline").read_bytes() and f"\nTgid:\t{pid}\n" in (process / "status").read_text(errors="replace")
    except OSError:
        return False


def claimed(path, pid):
    name = NAME.fullmatch(path.stem)
    if not name or (name[1] != pid and runs(name[1])):
        return None
    try:
        draft = json.loads(path.read_bytes())
        if draft["format"] != FORMAT or not isinstance(draft["text"], str):
            return None
        mine = f"{pid}-{name[2]}"
        path.rename(place(mine))
    except (OSError, ValueError, KeyError, TypeError):
        return None
    return draft | {"name": mine}


def claim(pid):
    kept = sorted(FOLDER.glob("*.json"), key=lambda p: p.stat().st_mtime_ns)
    return {"drafts": [d for d in (claimed(p, pid) for p in kept) if d]}


if __name__ == "__main__":
    try:
        said = {"ok": True} | {"keep": keep, "forget": forget, "claim": claim}[sys.argv[1]](sys.argv[2])
    except (OSError, ValueError, KeyError) as e:
        said = {"ok": False, "error": str(e)}
    print(json.dumps(said))
