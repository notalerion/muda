#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""What takes the space, and cleaning temporary files that the user ticked.

  storage.py usage              a line each: { ok, total, free }, then { kind, size, path } as they are known, then { done }
  storage.py temporary          { ok, items: [{ id, size, safe }], bin, binToken, packages, canClean }
  storage.py clean ID...        deletes these folders of ~/.cache: { ok, freed, errors }
  storage.py clean-packages     removes old packages, all but the last three versions: { ok, error }
  storage.py empty-bin TOKEN    the token of `temporary`: what the question was about

`clean` takes only names that are direct folders of the user's cache folder: no path, no link, no other
disk or mount anywhere inside, nothing of the desktop itself. Programs make these files again. Old packages are the job of
paccache (pacman-contrib); pkexec asks for the password in the desktop's own prompt.
"""

import glob
import hashlib
import json
import os
import pathlib
import re
import shutil
import stat
import subprocess
import sys

HOME = pathlib.Path.home()
CORE = pathlib.Path(os.environ.get("MUDA_MODULES_ROOT") or pathlib.Path(__file__).resolve().parents[3] / "modules").parent / "build/plugins/muda-core"
CACHE = pathlib.Path(os.environ.get("XDG_CACHE_HOME") or HOME / ".cache")
PACKAGES = "/var/cache/pacman/pkg"
# In use by the running desktop
OURS = {"quickshell", "caelestia", "muda", "hyprland", "fontconfig", "mesa_shader_cache", "mesa_shader_cache_db", "nvidia", "qtshadercache-x86_64-little_endian-lp64"}


def sizes(*paths, skip=()):
    """Bytes on the disk per path; stays on the disk of each. plugins/muda-core counts like du, with several threads."""
    paths = [str(p) for p in paths if os.path.isdir(p) and not os.path.islink(p)]
    if not paths:
        return {}
    count = [CORE, "sizes", *(a for p in skip for a in ("--skip", p))] if CORE.is_file() else ["du", "-xs", "-B1", *(f"--exclude={glob.escape(p)}" for p in skip)]
    done = subprocess.run(["nice", "-n", "19", "ionice", "-c", "3", *count, "--", *paths], capture_output=True, text=True, errors="surrogateescape")
    return {line.split("\t", 1)[1]: int(line.split("\t", 1)[0]) for line in done.stdout.splitlines() if "\t" in line}


def user_folders():
    names = {"documents": "DOCUMENTS", "pictures": "PICTURES", "music": "MUSIC", "videos": "VIDEOS", "downloads": "DOWNLOAD", "desktop": "DESKTOP"}
    out = {}
    if shutil.which("xdg-user-dir"):
        for kind, name in names.items():
            path = subprocess.run(["xdg-user-dir", name], capture_output=True, text=True).stdout.strip()
            # A folder that is not set up is the home folder itself
            if path and pathlib.Path(path) != HOME:
                out[kind] = path
    return out


def say(answer):
    print(json.dumps(answer), flush=True)


def usage():
    """Line by line, because a large disk takes minutes."""
    disk = shutil.disk_usage(HOME)
    say({"ok": True, "total": disk.total, "free": disk.free})
    folders = {**user_folders(), "temporary": str(CACHE), "bin": str(trash())}
    for kind, path in folders.items():
        # The user's folders can lie on another disk: those take nothing of this one
        if os.path.isdir(path) and os.stat(path).st_dev == os.stat(HOME).st_dev:
            say({"kind": kind, "size": sum(sizes(path).values()), "path": path})
    say({"kind": "apps", "size": sum(sizes("/usr", "/opt").values()), "path": "/usr"})
    say({"kind": "other", "size": sum(sizes(HOME, skip=folders.values()).values()), "path": str(HOME)})
    return {"ok": True, "done": True}


def trash():
    return pathlib.Path(os.environ.get("XDG_DATA_HOME") or HOME / ".local" / "share") / "Trash"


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


def bin_now():
    if not shutil.which("gio"):
        return 0, ""
    done = subprocess.run(["gio", "trash", "--list"], capture_output=True, timeout=60)
    if done.returncode:
        raise OSError(done.stderr.decode(errors="replace").strip() or "The Recycle Bin cannot be read")
    lines = sorted(line for line in done.stdout.split(b"\n") if line.startswith(b"trash:///"))
    return len(lines), hashlib.sha256(b"\n".join(lines)).hexdigest()


def temporary():
    found = candidates()
    got = sizes(*found.values())
    items = [{"id": name, "size": got.get(path, 0), "safe": name == "thumbnails"} for name, path in found.items()]
    items = sorted((i for i in items if i["size"] >= 1 << 20), key=lambda i: -i["size"])
    count, token, error = 0, "", ""
    try:
        count, token = bin_now()
    except (OSError, subprocess.TimeoutExpired) as said:
        error = str(said)
    return {"ok": True, "error": error, "items": items, "bin": count, "binSize": sizes(trash()).get(str(trash()), 0), "binToken": token,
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
    count, now = bin_now()
    if not count:
        return {"ok": True}
    if now != token:
        return {"ok": False, "error": "The Recycle Bin has changed. Look at it again first"}
    done = subprocess.run(["gio", "trash", "--empty"], capture_output=True, text=True)
    return {"ok": done.returncode == 0, "error": done.stderr.strip()}


if __name__ == "__main__":
    try:
        said = {"usage": usage, "temporary": temporary, "clean": clean, "clean-packages": clean_packages, "empty-bin": empty_bin}[sys.argv[1]](*sys.argv[2:])
    except (OSError, ValueError, KeyError, TypeError, IndexError, subprocess.TimeoutExpired) as error:
        said = {"ok": False, "error": str(error)}
    print(json.dumps(said))
