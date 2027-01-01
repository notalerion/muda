#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Disks and partitions through UDisks2. It mounts, unmounts and names; format.py formats what can be taken out.

  disks.py state                 JSON: { ok, tools, disks: [{ id, name, kind, bus, size, device, table, refused, health, fault, drive, parts }] }
  disks.py mount KEY             { ok, path }
  disks.py unmount KEY
  disks.py label KEY NAME
  disks.py start KEY yes|no      a line for it in /etc/fstab, written by UDisks2, or that line removed

parts: [{ device, key, free, size, label, fs, uuid, mounts, avail, locked, swap, system, ends, names, longest, start, startOurs, disk }]
key: this volume and no other that gets the same device later. free: a gap without a partition. system: the running system is on it, so it can neither be unmounted nor named here.
refused: why it cannot be formatted, empty when it can. start: it is in fstab. startOurs: by us (option x-muda); only such a line is ever removed.
health: what the disk says of itself, as UDisks2 read it: good failing readonly spare hot warns, unknown when it says nothing.
fault: the files on it are in danger. drive: its name for UDisks2, the same after every start.
MUDA_UDISKS: a file with an answer of GetManagedObjects (busctl --json=short), for `state` alone.
polkit asks for the password when one is needed.
"""

import json
import os
import re
import shutil
import subprocess
import sys

U = "org.freedesktop.UDisks2"
ROOT = "/org/freedesktop/UDisks2"
SYSTEM = re.compile(r"/|/(home|nix|opt|root|srv|tmp)|/(boot|efi|usr|var)(/.*)?")
# File systems that take a name, and how many bytes of it
NAMES = {"ext2": 16, "ext3": 16, "ext4": 16, "btrfs": 255, "xfs": 12, "vfat": 11, "exfat": 15, "ntfs": 32, "f2fs": 255}
OURS = "x-muda"
OF_USER = ("/run/media/", "/media/")
TOOLS = ["partitionmanager", "gnome-disks", "gparted"]
GAP = 8 << 20
# https://storaged.org/doc/udisks2-api/latest/gdbus-org.freedesktop.UDisks2.NVMe.Controller.html, the worst first
WARNINGS = {"degraded": "failing", "readonly": "readonly", "spare": "spare", "temperature": "hot"}
FAULTS = ("failing", "readonly", "spare")


def ask(path, interface, method, *args, patience="300"):
    return subprocess.Popen(["busctl", "--json=short", "--system", f"--timeout={patience}", "--", "call", U, path,
                             interface if "." in interface else f"{U}.{interface}", method, *args],
                            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env={**os.environ, "LC_ALL": "C.UTF-8", "LANGUAGE": ""})


def answer(asked):
    said, wrong = asked.communicate()
    if asked.returncode:
        raise OSError(wrong.strip().removeprefix("Call failed: ") or "UDisks2 does not answer")
    return json.loads(said)["data"] if said.strip() else None


def bus(path, interface, method, *args):
    return answer(ask(path, interface, method, *args))


def text(value):
    """A path comes as numbers with a zero at the end."""
    return os.fsdecode(bytes(value)).rstrip("\0") if isinstance(value, list) else str(value or "")


def plain(found):
    return {path: {name.removeprefix(U + "."): {k: v["data"] for k, v in props.items()} for name, props in parts.items()}
            for path, parts in found.items()}


def objects(patience="300"):
    return plain(answer(ask(ROOT, "org.freedesktop.DBus.ObjectManager", "GetManagedObjects", patience=patience))[0])


def seen(patience="300"):
    """For looking only: what is made up must never lead to a change of a disk."""
    made_up = os.environ.get("MUDA_UDISKS")
    if not made_up:
        return objects(patience)
    with open(made_up, encoding="utf-8") as file:
        return plain(json.load(file)["data"][0])


def health(drive):
    ata, nvme = drive.get("Drive.Ata", {}), drive.get("NVMe.Controller", {})
    if ata.get("SmartUpdated"):
        return "failing" if ata["SmartFailing"] else "good"
    if nvme.get("SmartUpdated"):
        said = nvme["SmartCriticalWarning"]
        return next((word for sign, word in WARNINGS.items() if sign in said), "warns" if said else "good")
    return "unknown"


def called(drive):
    return " ".join(f"{drive.get('Vendor', '')} {drive.get('Model', '')}".split())


def fstab(block):
    """The lines of fstab for a block device, as { field: text or number }."""
    return [{k: text(v["data"]) if isinstance(v["data"], list) else v["data"] for k, v in fields.items()}
            for kind, fields in block["Block"].get("Configuration", []) if kind == "fstab"]


def ours(line):
    return OURS in line.get("opts", "").split(",")


def describe(every, path):
    top, locked = every[path], False
    if "Encrypted" in top:
        # Opened: the file system is on another device
        clear = next((o for o in every.values() if o.get("Block", {}).get("CryptoBackingDevice") == path), None)
        inside, locked = clear or top, clear is None
    else:
        inside = top
    b, lines = inside["Block"], fstab(inside)
    mounts = [text(m) for m in inside.get("Filesystem", {}).get("MountPoints", [])]
    swap = "Swapspace" in inside
    system = any(SYSTEM.fullmatch(m) for m in mounts) or any(SYSTEM.fullmatch(line.get("dir", "")) for line in lines) or (swap and bool(inside["Swapspace"].get("Active")))
    avail = -1
    if mounts:
        try:
            room = os.statvfs(mounts[0])
            avail = room.f_bavail * room.f_frsize
        except OSError:
            pass
    # Something that finds the drive by its name would lose it
    named = any(line.get("fsname", "").startswith("LABEL=") for line in lines)
    return {"device": text(b["PreferredDevice"]), "free": False, "size": top["Block"]["Size"], "label": b["IdLabel"], "fs": b["IdType"],
            "uuid": b["IdUUID"], "mounts": mounts, "avail": avail, "locked": locked, "swap": swap, "system": system,
            "kind": top.get("Partition", {}).get("Name", ""), "ends": "Filesystem" in inside,
            "names": "Filesystem" in inside and b["IdType"] in NAMES and not system and not named, "longest": NAMES.get(b["IdType"], 0),
            "start": bool(lines), "startOurs": any(ours(line) for line in lines)}


def parts_of(every, disk):
    table = every[disk].get("PartitionTable")
    if not table:
        return [describe(every, disk)] if every[disk]["Block"]["IdUsage"] else [gap(every[disk]["Block"]["Size"])]
    rows = sorted((o["Partition"]["Offset"], o["Partition"]["Size"], path) for path, o in every.items()
                  if o.get("Partition", {}).get("Table") == disk and not o["Partition"]["IsContainer"])
    out, at = [], 0
    for offset, size, path in rows:
        if offset - at > GAP:
            out.append(gap(offset - at))
        out.append(describe(every, path))
        at = max(at, offset + size)
    rest = every[disk]["Block"]["Size"] - at
    return out + ([gap(rest)] if rest > GAP else [])


def family(every, disk):
    """The disk and all that lies on it: its partitions, what is opened from them, and the partitions of that."""
    found, fresh = set(), {disk}
    while fresh:
        found |= fresh
        fresh = {path for path, o in every.items() if o.get("Partition", {}).get("Table") in found
                 or o.get("Block", {}).get("CryptoBackingDevice") in found} - found
    return found


def names_in(folder):
    try:
        return set(os.listdir(folder))
    except FileNotFoundError:
        return set()


def joined(devices):
    """LVM, RAID, an opened encryption and Ventoy hold a device; btrfs over several devices tells it elsewhere."""
    if any(names_in(f"/sys/class/block/{device}/holders") for device in devices):
        return True
    pools = [names_in(f"/sys/fs/btrfs/{pool}/devices") for pool in names_in("/sys/fs/btrfs")]
    return any(len(pool) > 1 and pool & devices for pool in pools)


def soldered_memory(device):
    try:
        with open(f"/sys/class/block/{device}/device/type", encoding="ascii") as kind:
            return kind.read().strip() != "SD"
    except OSError:
        return True


def built_in(drive, block, device):
    if drive.get("ConnectionBus") == "sdio":
        return soldered_memory(device)
    return block["HintSystem"] or not (drive.get("Removable") or drive.get("ConnectionBus") == "usb")


def refused(every, disk):
    """Why this disk must not be formatted, empty when it may."""
    top = every[disk]
    block, drive = top["Block"], every.get(top["Block"]["Drive"], {}).get("Drive")
    device = os.path.basename(text(block["Device"]))
    if not drive or "Partition" in top or built_in(drive, block, device):
        return "It is built into this computer"
    if drive.get("Optical") or "optical" in " ".join(drive.get("MediaCompatibility", [])):
        return "A disc cannot be formatted"
    if not block["Size"]:
        return "There is nothing in it"
    if block["ReadOnly"]:
        return "It is protected against writing"
    parts = [every[path] for path in family(every, disk)]
    if any(o["Block"].get("Configuration") for o in parts):
        return "The system opens it at every start"
    if any(o.get("Swapspace", {}).get("Active") for o in parts):
        return "The system uses it as memory"
    if any(not text(m).startswith(OF_USER) for o in parts for m in o.get("Filesystem", {}).get("MountPoints", [])):
        return "The system uses it"
    if any(o["Block"]["CryptoBackingDevice"] != "/" for o in parts):
        return "It is encrypted and open. Eject it, put it in again and leave it locked"
    pooled = os.path.exists("/sys/module/zfs") and any(o["Block"]["IdType"] == "zfs_member" for o in parts)
    raided = any(o["Block"].get("MDRaidMember", "/") != "/" for o in parts)
    if pooled or raided or joined({os.path.basename(text(o["Block"]["Device"])) for o in parts}):
        return "It is part of a joined volume that is in use"
    return ""


def times_plugged_in(device):
    try:
        with open(f"/sys/class/block/{device}/diskseq", encoding="ascii") as count:
            return count.read().strip()
    except OSError:
        return ""


def gap(size):
    return {"device": "", "key": "", "free": True, "size": size, "label": "", "fs": "", "mounts": [], "avail": -1}


def state(every=None):
    every, disks = seen() if every is None else every, []
    for path, o in every.items():
        block = o.get("Block")
        if not block or "Partition" in o or block["Drive"] == "/" or not block["Size"]:
            continue
        whole = every.get(block["Drive"], {})
        drive, says = whole.get("Drive", {}), health(whole)
        seq = times_plugged_in(os.path.basename(text(block["Device"])))
        kind = "cd" if drive.get("Optical") or drive.get("MediaRemovable") and "optical" in " ".join(drive.get("MediaCompatibility", [])) else \
            "removable" if drive.get("Removable") or drive.get("ConnectionBus") in ("usb", "sdio") else "disk"
        disks.append({"id": path, "name": called(drive), "kind": kind, "bus": drive.get("ConnectionBus", ""), "size": block["Size"],
                      "device": text(block["PreferredDevice"]), "table": o.get("PartitionTable", {}).get("Type", ""),
                      "refused": refused(every, path), "health": says, "fault": says in FAULTS, "drive": drive.get("Id", ""),
                      "parts": [{**part, "disk": path, "key": "|".join([part["device"], seq, part.get("uuid", ""), str(part["size"])]) if part["device"] else ""} for part in parts_of(every, path)]})
    disks.sort(key=lambda d: (d["kind"] == "cd", d["kind"] != "disk", d["device"]))
    return {"ok": True, "tools": [t for t in TOOLS if shutil.which(t)], "disks": disks}


def find(key):
    """The part that the list shows, and the object behind it: nothing else is ever touched."""
    every = objects()
    part = next((p for d in state(every)["disks"] for p in d["parts"] if key and p["key"] == key), None)
    hit = next(((p, o) for p, o in every.items() if part and text(o.get("Block", {}).get("PreferredDevice")) == part["device"]), None)
    if not part or not hit:
        raise OSError("This volume is not there any more")
    return part, hit[0], hit[1], every


def mount(key):
    _, path, _, _ = find(key)
    return {"ok": True, "path": bus(path, "Filesystem", "Mount", "a{sv}", "0")[0]}


def unmount(key):
    part, path, _, _ = find(key)
    if part["system"]:
        raise OSError("The running system is on this volume")
    bus(path, "Filesystem", "Unmount", "a{sv}", "0")
    return {"ok": True}


def label(key, name):
    part, path, _, _ = find(key)
    if not part["names"]:
        raise OSError("This volume cannot be renamed here")
    if len(name.encode()) > part["longest"] or re.search(r"[\0-\x1f/\\]", name):
        raise OSError(f"The name may have {part['longest']} characters at most, without / and \\")
    bus(path, "Filesystem", "SetLabel", "sa{sv}", name, "0")
    return {"ok": True}


def item(line):
    """A line of fstab in the words of busctl."""
    out = ["fstab", str(len(line))]
    for key, value in line.items():
        if isinstance(value, int):
            out += [key, "i", str(value)]
        else:
            raw = os.fsencode(value) + b"\0"
            out += [key, "ay", str(len(raw)), *map(str, raw)]
    return out


def in_use(folder):
    """The empty folder of the last time may be taken again."""
    if not os.path.lexists(folder):
        return False
    try:
        return os.path.islink(folder) or os.path.ismount(folder) or bool(os.listdir(folder))
    except OSError:
        return True


def start(key, yes):
    part, path, block, every = find(key)
    lines = fstab(block)
    if yes != "yes":
        for line in lines:
            if ours(line):
                bus(path, "Block", "RemoveConfigurationItem", "(sa{sv})a{sv}", *item(line), "0")
        return {"ok": True}
    if lines or part["system"] or not part["ends"]:
        raise OSError("The system already takes care of this volume")
    if not re.fullmatch(r"[A-Za-z0-9-]+", part["uuid"]):
        raise OSError("This volume has no number of its own to find it by")
    folder = re.sub(r"[^A-Za-z0-9_-]+", "-", part["label"]).strip("-") or part["uuid"]
    taken = {line.get("dir") for o in every.values() if "Block" in o for line in fstab(o)}
    if f"/mnt/{folder}" in taken or in_use(f"/mnt/{folder}"):
        folder = part["uuid"]
    # nofail: a disk that is missing or damaged must never stop the computer from starting
    options = ["nosuid", "nodev", "nofail", "x-systemd.device-timeout=10s", OURS]
    if part["fs"] in ("vfat", "exfat", "ntfs"):
        options.append(f"uid={os.getuid()},gid={os.getgid()}")
    line = {"fsname": f"UUID={part['uuid']}", "dir": f"/mnt/{folder}", "type": "auto", "opts": ",".join(options), "freq": 0, "passno": 0}
    bus(path, "Block", "AddConfigurationItem", "(sa{sv})a{sv}", *item(line), "0")
    return {"ok": True}


if __name__ == "__main__":
    try:
        said = {"state": state, "mount": mount, "unmount": unmount, "label": label, "start": start}[sys.argv[1]](*sys.argv[2:])
    except (OSError, ValueError, KeyError, TypeError, IndexError, StopIteration) as error:
        said = {"ok": False, "error": str(error)}
    print(json.dumps(said))
