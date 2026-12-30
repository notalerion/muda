#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Cleaning by rules: what is older than the user said goes, at the times the user said.

  clean.py status              { ok, wishes, last, packagesAlone, logs }
  clean.py preview             { ok, items: [{ id, size, count, names }] }: exactly what a run would take now
  clean.py run                 the same, and it goes: { ok, freed, moved, errors }
  clean.py set KEY VALUE       on | every (week, month, low) | thumbnails, caches, bin, downloads (days, 0 is never)
  clean.py packages on|off     paccache.timer of pacman-contrib: old packages once a week, by the system
  clean.py logs                cuts the journal to the last four weeks; pkexec asks

Rules: thumbnails, small pictures not used since; caches, folders of ~/.cache in which no file was read or written since;
bin, what was put there before; downloads, files in Downloads that nobody touched since: these are moved to the bin.
Folders are chosen by storage.py: no links, no other disks, nothing of the desktop itself. Models and other caches that take
hours to come back are never taken here, only by hand on the page. /tmp and /var/tmp are emptied by systemd.
"""

import os
import re
import shutil
import subprocess
import sys
import json
import time
import urllib.parse
from datetime import datetime
from pathlib import Path

from common import HERE, STATE, Problem, lock, read, wish, wishes, write

sys.path.insert(0, str(HERE.parents[1] / "shell" / "profiles" / "services"))
sys.dont_write_bytecode = True
import storage  # noqa: E402

# Hours of downloads or building
DEAR = {"huggingface", "torch", "whisper", "ollama", "lm-studio", "gpt4all", "models", "yay", "paru", "pikaur", "ms-playwright", "winetricks", "wine",
        "protontricks", "heroic", "lutris", "restic", "rclone", "vagrant", "bazel", "ccache", "sccache"}
RULES = ("thumbnails", "caches", "bin", "downloads")


def newest(path):
    """When a file below was last read or written. Links are not followed."""
    last = 0
    for folder, _names, files in os.walk(path):
        for name in [".", *files]:
            try:
                info = os.lstat(os.path.join(folder, name))
            except OSError:
                continue
            # Folders are read by every search, so only their changes count
            last = max(last, info.st_mtime, 0 if name == "." else info.st_atime)
    return last


def old_thumbnails(before):
    found = []
    for folder, _names, files in os.walk(storage.CACHE / "thumbnails"):
        for name in files:
            path = os.path.join(folder, name)
            try:
                info = os.lstat(path)
            except OSError:
                continue
            if max(info.st_atime, info.st_mtime) < before:
                found.append((path, info.st_size, name))
    return found


def old_caches(before):
    found = {n: p for n, p in storage.candidates().items() if n != "thumbnails" and n.lower() not in DEAR}
    old = {n: p for n, p in found.items() if newest(p) < before}
    size = storage.sizes(*old.values())
    return [(p, size.get(p, 0), n) for n, p in old.items() if size.get(p, 0) >= 1 << 20]


def old_bin(before):
    trash = storage.trash()
    real = os.path.realpath(trash)
    if any(m.startswith(f"{real}/") for m in storage.mounts()):
        return []
    found = []
    for info in (trash / "info").glob("*.trashinfo"):
        try:
            text = info.read_text(errors="surrogateescape")
            gone = datetime.fromisoformat(re.search(r"^DeletionDate=(.+)$", text, re.M)[1].strip()).timestamp()
            if gone >= before:
                continue
            path = trash / "files" / info.stem
            info_name = urllib.parse.unquote(re.search(r"^Path=(.+)$", text, re.M)[1])
            size = sum(storage.sizes(path).values()) if path.is_dir() and not path.is_symlink() else os.lstat(path).st_size if os.path.lexists(path) else 0
        except (OSError, ValueError, TypeError):
            continue
        found.append((str(path), size, os.path.basename(info_name)))
    return found


def old_downloads(before):
    folder = storage.user_folders().get("downloads")
    found = []
    if folder and os.path.isdir(folder) and shutil.which("gio"):
        with os.scandir(folder) as entries:
            for e in entries:
                try:
                    info = e.stat(follow_symlinks=False)
                    # Moved here or renamed counts as touched too
                    if e.is_file(follow_symlinks=False) and not e.name.startswith(".") and max(info.st_mtime, info.st_atime, info.st_ctime) < before:
                        found.append((e.path, info.st_size, e.name))
                except OSError:
                    continue
    return found


def find(rule, days):
    return {"thumbnails": old_thumbnails, "caches": old_caches, "bin": old_bin, "downloads": old_downloads}[rule](time.time() - days * 86400) if days > 0 else []


def preview():
    rules = wishes()["clean"]
    items = []
    for rule in RULES:
        found = sorted(find(rule, rules[rule]), key=lambda f: -f[1])
        if found:
            items.append({"id": rule, "size": sum(f[1] for f in found), "count": len(found), "names": [f[2] for f in found[:5]]})
    return {"ok": True, "items": items}


def run():
    rules = wishes()["clean"]
    freed = moved = 0
    errors = []
    with lock("clean") as mine:
        if not mine:
            raise Problem("busy")
        if not shutil.rmtree.avoids_symlink_attacks:
            raise Problem("unsafe")
        for rule in RULES:
            for path, size, name in find(rule, rules[rule]):
                try:
                    if rule == "downloads":
                        subprocess.run(["gio", "trash", "--", path], check=True, capture_output=True)
                        moved += size
                        continue
                    if os.path.isdir(path) and not os.path.islink(path):
                        shutil.rmtree(path)
                    elif os.path.lexists(path):
                        os.unlink(path)
                    if rule == "bin":
                        (storage.trash() / "info" / f"{os.path.basename(path)}.trashinfo").unlink(missing_ok=True)
                    freed += size
                except (OSError, subprocess.CalledProcessError):
                    errors.append(name)
        write(STATE / "clean.json", {"time": time.time(), "freed": freed, "moved": moved, "errors": len(errors)})
    return {"ok": True, "freed": freed, "moved": moved, "errors": errors[:5]}


def due():
    rules = wishes()["clean"]
    if not rules["on"]:
        return
    if rules["every"] == "low":
        disk = shutil.disk_usage(Path.home())
        wanted, pause = disk.free < disk.total * 0.1, 1
    else:
        wanted, pause = True, 30 if rules["every"] == "month" else 7
    if wanted and time.time() - read(STATE / "clean.json", {}).get("time", 0) > pause * 86400:
        run()


def journal():
    text = subprocess.run(["journalctl", "--disk-usage"], capture_output=True, text=True, env={**os.environ, "LC_ALL": "C.UTF-8", "LANGUAGE": ""}).stdout if shutil.which("journalctl") else ""
    size = re.search(r"take up ([\d.]+)([BKMGT])", text)
    return int(float(size[1]) * 1024 ** "BKMGT".index(size[2])) if size else 0


def packages():
    """True, False, or None where the system has no such timer."""
    if not shutil.which("paccache"):
        return None
    return subprocess.run(["systemctl", "is-enabled", "--quiet", "paccache.timer"], capture_output=True).returncode == 0


def ask(*command):
    done = subprocess.run(command, capture_output=True, text=True)
    # 126: the question was closed
    if done.returncode not in (0, 126):
        raise Problem(done.stderr.strip().split("\n")[-1] or "failed")
    return {"ok": True}


def change(key, value):
    allowed = {"on": ("on", "off"), "every": ("week", "month", "low")}
    if key in allowed and value in allowed[key]:
        value = value == "on" if key == "on" else value
    elif key in RULES and value.isdigit() and int(value) <= 3650:
        value = int(value)
    else:
        raise Problem("value")
    wish("clean", **{key: value})
    return {"ok": True}


def status():
    return {"ok": True, "wishes": wishes()["clean"], "last": read(STATE / "clean.json", {}), "packagesAlone": packages(), "logs": journal()}


def toggle_packages(how):
    if how not in ("on", "off"):
        raise Problem("value")
    return ask("systemctl", "enable" if how == "on" else "disable", "--now", "paccache.timer")


if __name__ == "__main__":
    try:
        said = {"status": status, "preview": preview, "run": run, "set": change, "logs": lambda: ask("pkexec", "/usr/bin/journalctl", "--rotate", "--vacuum-time=4weeks"),
                "packages": toggle_packages}[sys.argv[1]](*sys.argv[2:])
    except (Problem, OSError, ValueError, KeyError, TypeError, IndexError) as error:
        said = {"ok": False, "error": str(error)}
    print(json.dumps(said))
