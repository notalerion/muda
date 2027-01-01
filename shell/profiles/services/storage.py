#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""What takes the space, and cleaning temporary files that the user ticked.

  storage.py usage              a line each: { ok, total, free }, then { kind, size, path } as they are known, then { done }
  storage.py temporary          { ok, total, free, items: [{ id, size, safe }], bin, binSize, bins, binToken, packages, canClean },
                                bin counts the drives too, binSize is what lies at home, bins: [{ place, count, size }]
  storage.py clean ID...        deletes these folders of ~/.cache: { ok, freed, errors }
  storage.py clean-packages     removes old packages, all but the last three versions: { ok, error }
  storage.py largest KIND       the largest files and folders of a kind of `usage`, lines of plugins/muda-core/src/largest.rs
  storage.py to-bin             stdin: [{ path, id }] of `largest`: { ok, moved: [path], error }
  storage.py empty-bin TOKEN    the token of `temporary`: what the question was about

`clean` takes only names that are direct folders of the user's cache folder: no path, no link, no other
disk or mount anywhere inside, nothing of the desktop itself. Programs make these files again. Old packages are the job of
paccache (pacman-contrib); pkexec asks for the password in the desktop's own prompt.

`to-bin` moves only what is still the file or folder of the list, on a way without links, in a folder of the user, not hidden,
and with nothing in it that the desktop needs or that lies on another disk. Nothing is deleted by it.
"""

import glob
import json
import os
import pathlib
import re
import shutil
import stat
import subprocess
import sys

MODULES = pathlib.Path(os.environ.get("MUDA_MODULES_ROOT") or pathlib.Path(__file__).resolve().parents[3] / "modules")
sys.path.insert(0, str(MODULES))
import hooks  # noqa: E402

HOME = pathlib.Path.home()
CORE = MODULES.parent / "build/plugins/muda-core"
CACHE = hooks.xdg("CACHE")
GENTLY = ["setpriv", "--pdeathsig", "TERM", "nice", "-n", "19", "ionice", "-c", "3"]
PACKAGES = "/var/cache/pacman/pkg"
# In use by the running desktop
OURS = {"quickshell", "caelestia", "muda", "hyprland", "fontconfig", "mesa_shader_cache", "mesa_shader_cache_db", "nvidia", "qtshadercache-x86_64-little_endian-lp64"}


def sizes(*paths, skip=()):
    """Bytes on the disk per path; stays on the disk of each. plugins/muda-core counts like du, with several threads."""
    paths = [str(p) for p in paths if os.path.isdir(p) and not os.path.islink(p)]
    if not paths:
        return {}
    count = [CORE, "sizes", *(a for p in skip for a in ("--skip", p))] if CORE.is_file() else ["du", "-xs", "-B1", *(f"--exclude={glob.escape(p)}" for p in skip)]
    done = subprocess.run([*GENTLY, *count, "--", *paths], capture_output=True, text=True, errors="surrogateescape")
    return {line.split("\t", 1)[1]: int(line.split("\t", 1)[0]) for line in done.stdout.splitlines() if "\t" in line}


def user_folders():
    kinds = {"documents": ("DOCUMENTS", "Documents"), "pictures": ("PICTURES", "Pictures"), "music": ("MUSIC", "Music"),
             "videos": ("VIDEOS", "Videos"), "downloads": ("DOWNLOAD", "Downloads"), "desktop": ("DESKTOP", "Desktop")}
    found = {kind: hooks.user_folder(*names) for kind, names in kinds.items()}
    return {kind: str(path) for kind, path in found.items() if path and path.is_dir()}


def usage():
    """Line by line, because a large disk takes minutes."""
    disk = shutil.disk_usage(HOME)
    hooks.say({"ok": True, "total": disk.total, "free": disk.free})
    folders = {**user_folders(), "temporary": str(CACHE), "bin": str(trash())}
    for kind, path in folders.items():
        # The user's folders can lie on another disk: those take nothing of this one
        if os.path.isdir(path) and os.stat(path).st_dev == os.stat(HOME).st_dev:
            hooks.say({"kind": kind, "size": sum(sizes(path).values()), "path": path})
    hooks.say({"kind": "apps", "size": sum(sizes("/usr", "/opt").values()), "path": "/usr"})
    hooks.say({"kind": "other", "size": sum(sizes(HOME, skip=folders.values()).values()), "path": str(HOME)})
    return {"ok": True, "done": True}


def people_folders():
    return {kind: os.path.realpath(path) for kind, path in {**user_folders(), "other": HOME}.items()}


def largest(kind):
    if not CORE.is_file():
        raise OSError("The program that counts is missing. Repair Muda in Settings, Care")
    folders = people_folders()
    skip = [os.path.realpath(p) for p in (CACHE, trash())] + [p for k, p in folders.items() if k != kind]
    sys.stdout.flush()
    os.execvp(GENTLY[0], [*GENTLY, str(CORE), "largest", *(a for p in skip for a in ("--skip", p)), "--", folders[kind]])


def lies_in(path, folder):
    return path == folder or path.startswith(folder.rstrip("/") + "/")


def why_not_to_bin(path, known):
    """Empty when this is still what the list showed and may go."""
    folders = people_folders().values()
    around = [f for f in folders if path != f and lies_in(path, f)]
    if not path.startswith("/") or "\0" in path or os.path.normpath(path) != path or not around:
        return "not one of your folders"
    if any(part.startswith(".") or part.lower() == "steamapps" for part in os.path.relpath(path, max(around, key=len)).split("/")):
        return "belongs to a program"
    try:
        info = os.lstat(path)
    except OSError:
        return "no longer there"
    if os.path.realpath(path) != path or not (stat.S_ISREG(info.st_mode) or stat.S_ISDIR(info.st_mode)) or f"{info.st_dev}:{info.st_ino}" != known:
        return "something else is there now"
    if any(lies_in(p, path) for p in [*folders, os.path.realpath(CACHE), os.path.realpath(trash()), *mounts()]):
        return "holds a folder that the desktop needs, or another disk"
    return ""


def to_bin():
    moved, errors = [], []
    for row in json.load(sys.stdin):
        path, known = str(row["path"]), str(row["id"])
        why = why_not_to_bin(path, known)
        if not why:
            try:
                hooks.to_bin(path)
            except OSError as error:
                why = str(error)
        if why:
            errors.append(f"{os.path.basename(path)}: {why}")
        else:
            moved.append(path)
    return {"ok": not errors, "moved": moved, "error": "; ".join(errors[:5])}


def trash():
    return hooks.xdg("DATA") / "Trash"


def mounts():
    """Where other disks and network folders hang in the tree."""
    with open("/proc/self/mountinfo", encoding="utf-8", errors="surrogateescape") as file:
        raw = [line.split(" ")[4] for line in file]
    return [re.sub(r"\\([0-7]{3})", lambda m: chr(int(m[1], 8)), path) for path in raw]


def candidates():
    try:
        with os.scandir(CACHE) as it:
            disk = os.stat(CACHE).st_dev
            real, hung = os.path.realpath(CACHE), mounts()
            return {e.name: e.path for e in it
                    if e.is_dir(follow_symlinks=False) and e.stat(follow_symlinks=False).st_dev == disk and e.name.lower() not in OURS
                    and not any(m == f"{real}/{e.name}" or m.startswith(f"{real}/{e.name}/") for m in hung)}
    except OSError:
        return {}


def bins(*words):
    """plugins/muda-core/src/bins.rs: the bin at home and those on the drives that are plugged in."""
    if not CORE.is_file():
        raise OSError("The program that counts is missing. Repair Muda in Settings, Care")
    done = subprocess.run([CORE, "bins", *words], stdin=subprocess.DEVNULL, capture_output=True, text=True, errors="replace")
    return json.loads(done.stdout)


def temporary():
    found = candidates()
    got = sizes(*found.values())
    items = [{"id": name, "size": got.get(path, 0), "safe": name == "thumbnails"} for name, path in found.items()]
    items = sorted((i for i in items if i["size"] >= 1 << 20), key=lambda i: -i["size"])
    deleted, error = {"count": 0, "token": "", "bins": []}, ""
    try:
        deleted = bins("measure")
    except (OSError, ValueError) as said:
        error = str(said)
    at_home = sum(b["size"] for b in deleted["bins"] if not b["place"])
    disk = shutil.disk_usage(HOME)
    return {"ok": True, "error": error, "total": disk.total, "free": disk.free, "items": items, "bin": deleted["count"], "binSize": at_home, "bins": deleted["bins"], "binToken": deleted["token"],
            "packages": sizes(PACKAGES).get(PACKAGES, 0), "canClean": os.access("/usr/bin/paccache", os.X_OK) and shutil.which("pkexec") is not None}


def clean(*names):
    # Looked up again, so that nothing but what the list can show is ever deleted
    found, freed, errors = candidates(), 0, []
    if not shutil.rmtree.avoids_symlink_attacks:
        raise OSError("This system cannot delete folders safely")
    for name in names:
        path = found.get(name)
        if not path or not stat.S_ISDIR(os.lstat(path).st_mode):
            errors.append(name)
            continue
        before = sizes(path).get(path, 0)
        bad = []
        shutil.rmtree(path, onerror=lambda _f, p, _e: bad.append(p))
        freed += before - (sizes(path).get(path, 0) if os.path.isdir(path) else 0)
        errors += [name] if bad else []
    return {"ok": not errors, "freed": freed, "errors": errors, "error": "" if not errors else "In use: " + ", ".join(errors)}


def clean_packages():
    done = subprocess.run(["pkexec", "/usr/bin/paccache", "-r"], capture_output=True, text=True)
    # 126: the question was closed
    return {"ok": done.returncode in (0, 126), "error": "" if done.returncode in (0, 126) else done.stderr.strip() or "paccache failed"}


def empty_bin(token):
    said = bins("empty", token)
    return {**said, "error": "The Recycle Bin has changed. Look at it again first"} if said.get("askAgain") else said


if __name__ == "__main__":
    hooks.serve({"usage": usage, "temporary": temporary, "clean": clean, "clean-packages": clean_packages, "empty-bin": empty_bin, "largest": largest, "to-bin": to_bin})
