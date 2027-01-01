#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# From: https://github.com/qarmin/czkawka (MIT): its program does the search, fetched from its release when first used
"""Files that are there twice, for services.storage.same. Prints JSON, one object a line.

  same.py state            { ok, here, size, folders: [{ kind, path }] }: whether the program that searches is here, what it weighs
  same.py find KIND...     { fetched } while it is fetched, { looking }, then { ok, more, groups: [{ id, size, files: [{ path, name, folder, changed, id }], more }] },
                           the group that takes most first, in it the oldest file first
  same.py to-bin           stdin: [{ path, id, stays, staysId }]: { moved } or { kept, why, said } for each at once, then { ok }

`to-bin` compares each file once more, byte by byte, with the one that stays. Nothing is deleted by it: what has no bin stays.
"""
import hashlib
import http.client
import json
import os
import signal
import stat
import subprocess
import sys
import urllib.request

import storage
from storage import hooks

DATA = hooks.xdg("DATA") / "muda/czkawka"
PROGRAM = DATA / "czkawka_cli"
URL = "https://github.com/qarmin/czkawka/releases/download/12.0.2/linux_czkawka_cli_x86_64"
SUM, SIZE = "61e7e8ac3f42338957ddc0739df653b9df6ff2958cab3b4cce14663b39c40843", 32046032
SMALLEST = 100_000
MOST_GROUPS, MOST_FILES = 50, 20
PIECE = 1 << 20
OF_PROGRAMS = {"steamapps", "drive_c", "node_modules", "games"}
MARKS_OF_PROJECTS = {".git", "pyvenv.cfg"}
# https://github.com/qarmin/czkawka 12.0.2: a name that is no text ends its JSON in the middle; it compares names with this sign for such bytes
NAMES_WITHOUT_TEXT = "*\ufffd*"


NO_CONNECTION = "The search program could not be fetched. Is there a connection?"


class Stays(Exception):
    """Why a file does not go."""


def is_ours():
    try:
        with open(PROGRAM, "rb") as file:
            return hashlib.file_digest(file, "sha256").hexdigest() == SUM
    except FileNotFoundError:
        return False


def from_the_net():
    """What the network gives; a fault of the network is said in words, one of the disk stays what it is"""
    try:
        with urllib.request.urlopen(URL, timeout=30) as answer:
            while piece := answer.read(PIECE):
                yield piece
    except (OSError, http.client.HTTPException) as error:
        raise ValueError(NO_CONNECTION) from error


def fetch():
    DATA.mkdir(parents=True, exist_ok=True)
    part, found, got = DATA / "part", hashlib.sha256(), 0
    try:
        with open(part, "wb") as file:
            for piece in from_the_net():
                file.write(piece)
                found.update(piece)
                got += len(piece)
                if got > SIZE:
                    break
                hooks.say({"fetched": got / SIZE})
        if got < SIZE:
            raise ValueError(NO_CONNECTION)
        if found.hexdigest() != SUM:
            raise ValueError("What was fetched is not the file it should be")
        part.chmod(0o700)
        part.replace(PROGRAM)
    finally:
        part.unlink(missing_ok=True)


def state():
    return {"ok": True, "here": is_ours(), "size": SIZE, "folders": [{"kind": k, "path": p} for k, p in storage.people_folders().items() if os.path.isdir(p)]}


def is_of_a_program(name):
    return name.startswith(".") or name.lower() in OF_PROGRAMS


def folders_to_leave(roots):
    people, hung, leave = set(storage.people_folders().values()), set(storage.mounts()), []
    for root in roots:
        for folder, names, files in os.walk(root):
            if folder != root and not MARKS_OF_PROJECTS.isdisjoint([*names, *files]):
                leave.append(folder)
                names.clear()
                continue
            inside = []
            for name in names:
                path = os.path.join(folder, name)
                if path in people:
                    leave += [] if path in roots else [path]
                elif is_of_a_program(name) or path in hung:
                    leave.append(path)
                else:
                    inside.append(name)
            names[:] = inside
    return leave


def file_row(path):
    try:
        info = os.lstat(path)
    except OSError:
        return None
    if not stat.S_ISREG(info.st_mode) or os.path.basename(path).startswith("."):
        return None
    return {"path": path, "name": os.path.basename(path), "folder": os.path.dirname(path), "changed": int(info.st_mtime), "id": f"{info.st_dev}:{info.st_ino}"}


def group_of(found):
    rows = sorted(filter(None, (file_row(f["path"]) for f in found)), key=lambda r: (r["changed"], len(r["name"]), r["path"]))
    return {"id": found[0]["hash"], "size": found[0]["size"], "files": rows}


def find(*kinds):
    folders = storage.people_folders()
    roots = [folders[kind] for kind in kinds if os.path.isdir(folders[kind])]
    if not roots:
        raise ValueError("Choose a folder first")
    if not is_ours():
        fetch()
    hooks.say({"looking": True})
    asked = [*(a for p in roots for a in ("-d", p)), *(a for p in folders_to_leave(roots) for a in ("-e", p))]
    done = subprocess.run([*storage.GENTLY, PROGRAM, "dup", *asked, "-E", NAMES_WITHOUT_TEXT, "-m", str(SMALLEST), "-N", "-M", "-W", "-H", "-C", "/dev/stdout"],
                          stdin=subprocess.DEVNULL, capture_output=True, text=True, errors="replace",
                          env={**os.environ, "XDG_CACHE_HOME": str(storage.CACHE / "muda"), "XDG_CONFIG_HOME": str(storage.CACHE / "muda")})
    if done.returncode:
        raise OSError(done.stderr.strip()[-300:] or "The search ended early")
    groups = [group_of(found) for same_size in json.loads(done.stdout).values() for found in same_size]
    groups = sorted((g for g in groups if len(g["files"]) > 1), key=lambda g: -g["size"] * (len(g["files"]) - 1))
    shown = [{**g, "files": g["files"][:MOST_FILES], "more": max(0, len(g["files"]) - MOST_FILES)} for g in groups[:MOST_GROUPS]]
    return {"ok": True, "groups": shown, "more": len(groups) - len(shown)}


def why_not_mine(path, known):
    if why := storage.why_not_to_bin(path, known):
        return why
    around = max((f for f in storage.people_folders().values() if storage.lies_in(path, f)), key=len)
    folder = os.path.dirname(path)
    while folder != around:
        if is_of_a_program(os.path.basename(folder)) or any(os.path.lexists(os.path.join(folder, mark)) for mark in MARKS_OF_PROJECTS):
            return "belongs to a program"
        folder = os.path.dirname(folder)
    return ""


def print_of(info):
    return info.st_dev, info.st_ino, info.st_size, info.st_mtime_ns, info.st_ctime_ns


def open_known(path, known):
    if why := why_not_mine(path, known):
        raise Stays("changed", why)
    file = open(os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK), "rb", buffering=0)
    info = os.fstat(file.fileno())
    if not stat.S_ISREG(info.st_mode) or f"{info.st_dev}:{info.st_ino}" != known:
        file.close()
        raise Stays("changed", "something else is there now")
    return file


def pieces(file):
    with open(file.fileno(), "rb", buffering=PIECE, closefd=False) as whole:
        while piece := whole.read(PIECE):
            yield piece
    yield b""


def make_sure_they_are_equal(row):
    with open_known(row["path"], row["id"]) as goes, open_known(row["stays"], row["staysId"]) as stays:
        before = [print_of(os.fstat(f.fileno())) for f in (goes, stays)]
        if before[0][:2] == before[1][:2]:
            raise Stays("link", "")
        if before[0][2] != before[1][2] or any(a != b for a, b in zip(pieces(goes), pieces(stays))):
            raise Stays("differs", "")
        if before != [print_of(os.lstat(p)) for p in (row["path"], row["stays"])]:
            raise Stays("changed", "")


def move(row, going):
    if row["stays"] in going:
        raise Stays("changed", "")
    make_sure_they_are_equal(row)
    try:
        hooks.to_bin(row["path"])
    except OSError as why:
        raise Stays("bin", str(why)) from None


def to_bin():
    rows = [{key: str(row[key]) for key in ("path", "id", "stays", "staysId")} for row in json.load(sys.stdin)]
    going = {row["path"] for row in rows}
    for row in rows:
        try:
            move(row, going)
        except (Stays, OSError) as why:
            code, said = why.args if isinstance(why, Stays) else ("changed", str(why))
            hooks.say({"kept": row["path"], "why": code, "said": said})
            continue
        hooks.say({"moved": row["path"]})
        if not os.path.lexists(row["stays"]):
            raise OSError("Two of these folders are the same place: the file that should stay went into the bin too. Bring it back from there")
    return {"ok": True}


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    hooks.serve({"state": state, "find": find, "to-bin": to_bin})
