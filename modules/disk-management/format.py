#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# New: looked at GNOME Disks and KDE Partition Manager, whole programs with a look of their own; the order of the calls is that of GNOME Disks
"""Formats a stick or a card: one volume over all of it, through UDisks2, which asks for the password when one is needed.

  format.py look WHAT                        { ok, stick: { id, drive, key, device, name, size, refused, volumes }, kinds: [{ kind, longest, can }] }
  format.py write ID KEY KIND NAME quick|all lines { step, done, left }, then { ok, path } or { ok, error, gone, stopped, holders }
  format.py stop ID                          ends the writing over everything

WHAT: a device, a folder it is open in, its drive or its block in UDisks2. KEY: what `look` said; another stick in the same place has another one.
"""

import json
import os
import re
import subprocess
import sys
import time

import disks

TIB = 1 << 40
KINDS = {"exfat": 11, "ext4": 16, "vfat": 11}
START = 1 << 20


class Refused(OSError):
    def __init__(self, error, **more):
        super().__init__(error)
        self.more = more


def disk_of(every, what):
    """The whole disk behind a device, a folder or an object."""
    def named(path, o):
        block = o.get("Block", {})
        folders = [disks.text(m) for m in o.get("Filesystem", {}).get("MountPoints", [])]
        whole = block.get("Drive") if "Partition" not in o and block.get("Size") else None
        return what in (path, whole, disks.text(block.get("Device")), disks.text(block.get("PreferredDevice")), *folders)

    at = next((path for path, o in every.items() if "Block" in o and named(path, o)), None)
    while at:
        o = every[at]
        up = o.get("Partition", {}).get("Table") or o["Block"]["CryptoBackingDevice"]
        if up not in every:
            return at
        at = up
    raise Refused("This drive is not there any more", gone=True)


def key_of(every, disk):
    block = every[disk]["Block"]
    drive = every.get(block["Drive"], {}).get("Drive", {})
    return "|".join([disks.times_plugged_in(os.path.basename(disks.text(block["Device"]))), drive.get("Serial", ""), drive.get("Id", ""), str(block["Size"])])


def still_there(disk, key):
    """Asked before every step that writes: the same stick, and nothing on it that must stay."""
    every = disks.objects()
    if "Block" not in every.get(disk, {}) or key_of(every, disk) != key:
        raise Refused("The drive was taken out or changed", gone=True)
    why = disks.refused(every, disk)
    if why:
        raise Refused(why)
    return every


def used(part):
    return part["size"] - part["avail"] if part["avail"] >= 0 else -1


def look(what):
    every = disks.objects()
    disk = disk_of(every, what)
    block = every[disk]["Block"]
    drive = every.get(block["Drive"], {}).get("Drive", {})
    volumes = [{"name": p["label"], "fs": p["fs"], "size": p["size"], "used": used(p), "locked": p["locked"]}
               for p in disks.parts_of(every, disk) if not p["free"]]
    can = {kind: disks.bus(disks.ROOT + "/Manager", "Manager", "CanFormat", "s", kind)[0][0] for kind in KINDS}
    return {"ok": True,
            "stick": {"id": disk, "drive": block["Drive"], "key": key_of(every, disk), "device": disks.text(block["PreferredDevice"]), "size": block["Size"],
                      "name": disks.called(drive), "refused": disks.refused(every, disk), "volumes": volumes},
            "kinds": [{"kind": kind, "longest": longest, "can": can[kind] and not (kind == "vfat" and block["Size"] > 2 * TIB)}
                      for kind, longest in KINDS.items()]}


def fitting(kind, name):
    """The name as this file system keeps it."""
    if kind == "vfat":
        name = name.upper()
    length = len(name.encode()) if kind == "ext4" else len(name.encode("utf-16-le")) // 2
    if length > KINDS[kind] or re.search(r'[\0-\x1f\x7f/\\*?<>|":]', name) or kind == "vfat" and re.search(r"[^ -~]|[+,.;=\[\]]", name):
        raise Refused("This name does not fit. Take a shorter one, of plain letters and digits")
    return name


def say(what):
    try:
        print(json.dumps(what), flush=True)
        return True
    except BrokenPipeError:
        return False


def programs_in(folder):
    try:
        found = subprocess.run(["fuser", "-M", "-m", folder], capture_output=True, text=True, timeout=20).stdout.split()
    except (OSError, subprocess.TimeoutExpired):
        return []
    names = set()
    for number in found:
        try:
            with open(f"/proc/{int(number)}/comm", encoding="utf-8") as name:
                names.add(name.read().strip())
        except (OSError, ValueError):
            continue
    return sorted(names)


def close_all(every, disk):
    for path in disks.family(every, disk):
        for folder in every[path].get("Filesystem", {}).get("MountPoints", []):
            try:
                disks.bus(path, "Filesystem", "Unmount", "a{sv}", "0")
            except OSError as error:
                raise Refused(str(error), holders=programs_in(disks.text(folder))) from error


def closed(disk, key):
    """What is there once nothing on the stick is open any more"""
    say({"step": "close"})
    close_all(still_there(disk, key), disk)
    every = still_there(disk, key)
    if any(every[path].get("Filesystem", {}).get("MountPoints") for path in disks.family(every, disk)):
        raise Refused("Something opened it again. Close it, then try again")
    return every


def erasing(every, disk):
    return [(path, o["Job"]) for path, o in every.items() if o.get("Job", {}).get("Operation") == "format-erase" and disk in o["Job"]["Objects"]]


def stop(disk):
    for path, _ in erasing(disks.objects(), disk):
        disks.bus(path, "Job", "Cancel", "a{sv}", "0")
    return {"ok": True}


def lay_table(disk, size, everything):
    """An empty table of partitions, with zeros over the whole stick before it when that is wanted."""
    table = "dos" if size <= 2 * TIB else "gpt"
    options = ["1", "erase", "s", "zero"] if everything else ["0"]
    asked, began = disks.ask(disk, "Block", "Format", "sa{sv}", table, *options, patience="30d"), time.monotonic()
    while everything:
        try:
            asked.wait(2)
            break
        except subprocess.TimeoutExpired:
            done = next((job["Progress"] for _, job in erasing(disks.objects(), disk)), 0)
            left = (time.monotonic() - began) * (1 - done) / done if done else -1
            if not say({"step": "erase", "done": done, "left": round(left)}):
                stop(disk)
    disks.answer(asked)


def write(disk, key, kind, name, how):
    if kind not in KINDS or how not in ("quick", "all"):
        raise ValueError("unknown kind")
    name = fitting(kind, name)
    every = closed(disk, key)
    say({"step": "erase" if how == "all" else "write", "done": 0, "left": -1})
    try:
        lay_table(disk, every[disk]["Block"]["Size"], how == "all")
        still_there(disk, key)
        say({"step": "write"})
        options = [["update-partition-type", "b", "true"], *([["label", "s", name]] if name else []), *([["take-ownership", "b", "true"]] if kind == "ext4" else [])]
        volume = disks.bus(disk, "PartitionTable", "CreatePartitionAndFormat", "ttssa{sv}sa{sv}", str(START), "0", "", "", "0",
                           kind, str(len(options)), *(word for option in options for word in option))[0]
    except OSError as error:
        if "ancel" in str(error):
            raise Refused("Stopped", stopped=True) from error
        still_there(disk, key)
        raise
    return {"ok": True, "path": opened(volume)}


def opened(volume):
    """The folder it is open in. Empty when it is formatted but does not open."""
    for _ in range(20):
        try:
            return disks.bus(volume, "Filesystem", "Mount", "a{sv}", "0")[0]
        except OSError:
            folders = disks.objects().get(volume, {}).get("Filesystem", {}).get("MountPoints", [])
            if folders:
                return disks.text(folders[0])
            time.sleep(0.25)
    return ""


def go_on_without_the_window():
    worker = os.fork()
    if worker:
        os.waitpid(worker, 0)
        sys.exit()
    os.setsid()


def main(action, *args):
    try:
        said = {"look": look, "write": write, "stop": stop}[action](*args)
    except Refused as error:
        said = {"ok": False, "error": str(error), **error.more}
    except (OSError, ValueError, KeyError, TypeError, IndexError) as error:
        said = {"ok": False, "error": str(error)}
    say(said)


if __name__ == "__main__":
    if sys.argv[1:2] == ["write"]:
        go_on_without_the_window()
    main(*sys.argv[1:])
