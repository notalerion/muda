# SPDX-License-Identifier: GPL-3.0-or-later
"""The advanced way of muda-install: "mode": "custom" (os/installer/PLAN.md). Steps that make, delete, format and resize
partitions are only here; the easy ways do not use this file. look() works out what a list of steps would do, on a copy in
memory. Custom does them, each one only on what it names, with everything else read-only."""

import copy
import json
import os
import pathlib
import re
import secrets
import struct
import time
import uuid

import __main__ as base
from __main__ import ESP, GIB, LINUX, LUKS, MIB, SMALLEST, SOFT, SYSTEM_SIZE, Refused, human, note, run, sysfs, title

DATA_TYPE, SWAP_TYPE = "EBD0A0A2-B9E5-4433-87C0-68B6B72699C7", "0657FD6D-A4AB-43C4-84E5-0933C84B4F4F"
FILES = {"btrfs": (LINUX, 256 * MIB, 64), "ext4": (LINUX, 16 * MIB, 16), "exfat": (DATA_TYPE, 8 * MIB, 11), "ntfs": (DATA_TYPE, 8 * MIB, 32),
         "fat32": (DATA_TYPE, 40 * MIB, 11), "swap": (SWAP_TYPE, 8 * MIB, 15)}  # type, smallest, letters of the label
FIELDS = {"table": set(), "resize": {"part", "size"}, "delete": {"part"}, "make": {"start", "size", "as"}, "format": {"part", "fs", "label", "lock"}, "name": {"part", "name"}}
PLACES = ("/", "/boot", "/efi", "/home", "/data/projects", "/data/machines", "/data/backups", "swap")
KNOWN = {"ntfs": "NTFS", "vfat": "FAT", "swap": "swap", "ext4": "ext4", "btrfs": "btrfs", "exfat": "exFAT"}
SAME = ("node", "start", "size", "type", "uuid", "name", "attrs")
MEMORY = pathlib.Path("/run/muda-room.json")  # what "room" found out; never used for writing


# --- Looking --------------------------------------------------------------------------------------------------------

def used(part):
    """Bytes in use, read from the file system itself without mounting it; None when it does not tell"""
    path, fs = part["path"], part["fs"]
    try:
        if fs == "ntfs":
            text = run("ntfsinfo", "-m", path)
            free, each = re.search(r"Free Clusters: (\d+)", text), re.search(r"Cluster Size: (\d+)", text)
            return part["size"] - int(free[1]) * int(each[1]) if free and each else None
        if fs == "ext4":
            text = run("dumpe2fs", "-h", path)
            count, free, each = (int(re.search(rf"^{k}:\s+(\d+)", text, re.M)[1]) for k in ("Block count", "Free blocks", "Block size"))
            return (count - free) * each
        if fs == "btrfs":
            return int(re.search(r"^bytes_used\s+(\d+)", run("btrfs", "inspect-internal", "dump-super", path), re.M)[1])
    except (Refused, OSError, TypeError):
        pass
    return None


def cannot(disk, part):
    """{ delete, format, resize }: "" or why the button is grey"""
    why = disk["why"] or disk["_table"]
    fs, locked = part["fs"], {"BitLocker": "It is locked with BitLocker. Switch that off in Windows first", "crypto_LUKS": "It is locked"}
    return {"delete": why, "format": why, "resize": why or locked.get(fs) or ("" if fs in ("ntfs", "ext4", "btrfs") else "Only NTFS, ext4 and btrfs can be resized")}


def enrich(found):
    """What only the advanced way needs to know"""
    for disk in found:
        disk["_table"] = "It has no partition table yet. Empty the whole disk first" if disk["empty"] or not disk["gpt"] and not disk["partitions"] else "" if disk["gpt"] and base.sound(
            base.table_bytes(disk["path"], disk["size"], disk["sector"]), disk["size"], disk["sector"]) else "Its partition table is of an old kind or damaged. Only the whole disk can be emptied"
        for part in disk["partitions"]:
            part |= {"used": used(part), "cannot": cannot(disk, part), "use": "", "lock": part["fs"] in ("crypto_LUKS", "BitLocker"), "fresh": False}
            part["windows"] = disk["windows"] and is_windows(part)
            if part["path"] in disk["_efi"]:
                part["used"] = part["size"] - disk["_efi"][part["path"]]["free"]
    return found


def read_file(path, *name):
    """The first 64 KB of a file on an NTFS partition, without mounting it; None when it is not there"""
    import subprocess
    with subprocess.Popen(["ntfscat", "-f", path, *name] if name[0] != "-i" else ["ntfscat", "-f", *name, path], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, env=base.ENV) as cat:
        data = cat.stdout.read(65536)
        cat.stdout.close()
        cat.terminate()
    return data or None


def log_clean(log):
    """The journal of NTFS has nothing left to do"""
    if not log or log[:4096].count(b"\xff") == 4096:
        return bool(log)
    best = None
    for at in (0, struct.unpack_from("<I", log, 16)[0]):
        if at + 4096 > len(log) or log[at:at + 4] != b"RSTR":
            continue
        area = at + struct.unpack_from("<H", log, at + 24)[0]
        newest, _, _, in_use, flags = struct.unpack_from("<QHHHH", log, area)
        if best is None or newest > best[0]:
            best = (newest, in_use == 0xFFFF or bool(flags & 2))
    return bool(best and best[1])


def smallest(part):
    """(bytes a file system can be made smaller to, why not). Reads only"""
    path, fs = part["path"], part["fs"]
    if fs == "ntfs":
        sleeping = read_file(path, "hiberfil.sys")
        if sleeping and sleeping[:4096].strip(b"\0") and sleeping[:4].lower() != b"wake":
            return None, "Windows is only asleep (hibernated or fast start). Start Windows, hold Shift and choose Shut down"
        if not log_clean(read_file(path, "-i", "2")):
            return None, "Windows was not shut down in the right way. Start Windows and shut it down once"
        try:
            text = run("ntfsresize", "--info", "--no-progress-bar", path)
        except Refused:
            return None, "The files on it have to be checked first. In Windows: chkdsk /f"
        found, inside = re.search(r"You might resize at (\d+) bytes", text), re.search(r"Space in use\s*: (\d+) MB", text)
        if not found or not inside:
            return None, "It is full"
        least = max(int(found[1]), (int(inside[1]) + 1) * 10**6)
        windows = read_file(path, "Windows/System32/ntoskrnl.exe") is not None or sleeping is not None
        return max(least * 21 // 20, least * 5 // 4, least + 30 * 10**9 if windows else 0), ""
    if fs == "ext4":
        if re.search(r"needs_recovery", text := run("dumpe2fs", "-h", path)):
            return None, "It was not closed in the right way. Restart the PC"
        try:
            run("e2fsck", "-f", "-n", path)
        except Refused:
            return None, "Its files have to be repaired first"
        blocks, each = re.search(r"size of the filesystem: (\d+)", run("resize2fs", "-P", path)), re.search(r"^Block size:\s+(\d+)", text, re.M)
        return int(blocks[1]) * int(each[1]) * 11 // 10, ""
    text = run("btrfs", "inspect-internal", "dump-super", path)
    if re.search(r"^num_devices\s+(\d+)", text, re.M)[1] != "1":
        return None, "It belongs together with other partitions"
    if re.search(r"^log_root\s+(\d+)", text, re.M)[1] != "0":
        return None, "It was not closed in the right way. Restart the PC"
    with base.mounted(path, base.LOOK, "-t", "btrfs", "-o", "ro,rescue=nologreplay"):
        return int(run("btrfs", "inspect-internal", "min-dev-size", base.LOOK).split()[0]) * 11 // 10, ""


def tell_room(serial, name, found):
    """The command "room" """
    disk = find_disk(serial, enrich(found))
    part = next((p for p in disk["partitions"] if p["id"] == name), None)
    if not part:
        raise Refused("That partition is not there")
    return cached(disk, part, True)


def on_battery():
    """The files move while a file system gets smaller: losing the power then can cost files (seen in os/test/disk-check.sh power)"""
    return any((p / "type").read_text().strip() == "Battery" and (p / "status").read_text().strip() == "Discharging" for p in pathlib.Path("/sys/class/power_supply").glob("BAT*"))


def after(disk, part):
    """Where the free space behind a partition ends"""
    ends = [p["start"] for p in disk["partitions"] if p["start"] > part["start"]]
    return min(ends, default=disk["_range"][1])


def room(disk, part):
    now = {"min": part["size"], "max": (after(disk, part) - part["start"]) // MIB * MIB, "used": part.get("used"), "why": part["cannot"]["resize"]}
    now["max"] = max(now["max"], part["size"])
    if not now["why"]:
        least, now["why"] = smallest(part)
        if least is not None:
            least = -(-max(least, 256 * MIB) // MIB) * MIB
            now["min"] = min(least, part["size"])
            if least >= part["size"]:
                now["why"] = "There is not enough free space in it"
    return now


def cached(disk, part, fresh):
    """room() can take a minute: "steps", which only draws, may use what it said before"""
    key = f"{disk['serial']} {disk['table']} {part['id']}"
    try:
        kept = json.loads(MEMORY.read_text())
    except (OSError, ValueError):
        kept = {}
    if fresh or key not in kept:
        kept[key] = room(disk, part)
        MEMORY.write_text(json.dumps(kept))
    return kept[key]


# --- What a list of steps would do ----------------------------------------------------------------------------------

def text_of(part):
    what = part["what"] + (f' "{part["label"]}"' if part["label"] else "")
    return f"{what} ({human(part['size']) if part['size'] >= 10**9 else str(part['size'] // 10**6) + ' MB'})"


class Wrong(Refused):
    def __init__(self, text, at):
        super().__init__(text)
        self.at = at


def tidy(steps):
    """One step for each thing, in the order they are done. A later one of the same kind takes the place of the earlier"""
    kept = []
    for at, step in enumerate(steps):
        if not isinstance(step, dict) or step.get("do") not in FIELDS:
            raise Wrong("There is a step that is not known", at)
        do = step["do"]
        plain = {k: v for k, v in step.items() if k not in ("text", "loses")}  # what look() added
        if set(plain) - {"do", "disk", "label", "lock"} != FIELDS[do] - {"label", "lock"} or not isinstance(step.get("disk"), str):
            raise Wrong("A step says too much or too little", at)
        same = lambda s: s["disk"] == step["disk"] and s.get("part", s.get("as")) == step.get("part")
        if do == "table":
            kept = [s for s in kept if s["disk"] != step["disk"]]
        elif do == "delete":
            made = any(s["do"] == "make" and same(s) for s in kept)
            kept = [s for s in kept if not same(s)]
            if made:
                continue
        elif do != "make":
            made = next((s for s in kept if s["do"] == "make" and same(s)), None)
            if do == "resize" and made:
                kept[kept.index(made)] = {**made, "size": step["size"], "_at": at}
                continue
            kept = [s for s in kept if not (s["do"] == do and same(s))]
        kept.append({**plain, "_at": at})
    return kept


def find_disk(name, state, at=None):
    disk = next((d for d in state if d["serial"] == name), None)
    if not disk:
        raise Wrong(f"The disk with the serial number {name} is not there", at)
    if disk["why"]:
        raise Wrong(f"{title(disk)} cannot be used: {disk['why']}", at)
    return disk


def find_part(ref, disk, at=None):
    for part in disk["partitions"]:
        if part["part"] == ref:
            return part
    raise Wrong(f"That partition is not on {title(disk)} any more", at)


def whole_mib(value, at):
    if type(value) is not int or value <= 0 or value % MIB:
        raise Wrong("A size is not possible", at)
    return value


def do_table(disk, step, at):
    lost = f"{title(disk)} gets a new, empty table. " + (base.content(disk) + ". All of it is lost" if not disk["empty"] else "It is empty")
    loses = not disk["empty"]
    disk.update(partitions=[], gpt=True, empty=False, bare="no files that are known", windows=False, _windows=False, _efi={}, _table="", _range=(MIB, (disk["size"] - 34 * disk["sector"]) // MIB * MIB))
    return lost, loses


COPY = "Make a copy of your files first. If the power goes off during this step, {} can be damaged"


def once_done(text):
    return text.partition(" " + COPY.partition(".")[0])[0].rstrip(".") + "."


def do_resize(disk, step, at, fresh):
    part, size = find_part(step["part"], disk, at), whole_mib(step["size"], at)
    if part["cannot"]["resize"]:
        raise Wrong(part["cannot"]["resize"], at)
    old = part["size"]
    if size > old:
        if part["start"] + size > after(disk, part):
            raise Wrong("There is not that much free space behind it", at)
    elif size < old:
        may = cached(disk, part, fresh)
        if may["why"] or size < may["min"]:
            raise Wrong(may["why"] or f"It cannot be smaller than {human(may['min'])}: that is what its files need, and some room to work", at)
    text = f"{text_of(part)} on {disk['name']} becomes {'larger' if size > old else 'smaller'}: {human(size)}. Its files stay. {COPY.format('Windows' if is_windows(part) else 'they')}"
    part["size"] = size
    return text, False


def do_delete(disk, step, at):
    part = find_part(step["part"], disk, at)
    text = f"{text_of(part)} on {disk['name']} is deleted, with everything on it"
    disk["_efi"].pop(part["path"], None)
    disk["partitions"].remove(part)
    return text, True


def do_make(disk, step, at):
    start, size = whole_mib(step["start"], at), whole_mib(step["size"], at)
    if not any(g["start"] <= start and start + size <= g["start"] + g["size"] for g in disk["gaps"]):
        raise Wrong("That space is not free", at)
    if not re.fullmatch(r"new\d{1,3}", str(step["as"])) or any(p["part"] == step["as"] for p in disk["partitions"]):
        raise Wrong("A new partition has no name of its own", at)
    if len(disk["partitions"]) >= 128:
        raise Wrong("There are too many partitions on this disk", at)
    disk["partitions"].append({"path": "", "id": "", "part": step["as"], "number": 0, "start": start, "size": size, "type": "", "fs": "", "label": "", "uuid": "", "what": "New",
                               "used": None, "cannot": {"delete": "", "format": "", "resize": ""}, "use": "", "lock": False, "fresh": False, "windows": False})
    disk["partitions"].sort(key=lambda p: p["start"])
    return f"A new partition of {human(size) if size >= 10**9 else str(size // 10**6) + ' MB'} is made on {disk['name']}", False


def do_format(disk, step, at):
    part, fs = find_part(step["part"], disk, at), step["fs"]
    label, lock = step.get("label", ""), step.get("lock", False)
    if fs not in FILES or type(lock) is not bool:
        raise Wrong("That kind of format is not known", at)
    _, least, letters = FILES[fs]
    if part["size"] < least + (32 * MIB if lock else 0):
        raise Wrong("It is too small for that", at)
    if fs == "fat32" and part["size"] > 2 * 10**12:
        raise Wrong("It is too large for FAT32", at)
    if lock and fs not in ("btrfs", "ext4", "swap"):
        raise Wrong("Only btrfs, ext4 and swap can be locked", at)
    if not isinstance(label, str) or not re.fullmatch(r"([A-Za-z0-9_][A-Za-z0-9_ .-]*)?", label) or len(label) > letters:
        raise Wrong(f"The name may have up to {letters} letters, numbers, spaces and - _ .", at)
    old = "" if isinstance(step["part"], str) else text_of(part)
    text = f"{old or 'The new partition'} on {disk['name']} is formatted as {fs}" + (" and locked" if lock else "") + (". Everything on it is lost" if old else "")
    disk["_efi"].pop(part["path"], None)
    part |= {"fs": {"fat32": "vfat"}.get(fs, fs), "label": label, "lock": lock, "fresh": True, "windows": False, "used": 0, "what": "New, " + KNOWN[{"fat32": "vfat"}.get(fs, fs)], "type": FILES[fs][0]}
    return text, bool(old)


def do_name(disk, step, at):
    part = find_part(step["part"], disk, at)
    if not isinstance(step["name"], str) or not re.fullmatch(r"[^\x00-\x1f\"'\\]{1,36}", step["name"]) or step["name"][0] == "-":
        raise Wrong("The name may have up to 36 letters", at)
    return f"{text_of(part)} on {disk['name']} is called {step['name']}", False


def mounting(state, mounts):
    """Puts "use" on the partitions; gives (mounts that count, what is missing)"""
    kept, missing, seen = [], [], {}
    for mount in mounts:
        if not isinstance(mount, dict) or set(mount) != {"disk", "part", "at"} or mount["at"] not in PLACES:
            raise Wrong("A partition has a use that is not known", None)
        try:
            part = find_part(mount["part"], disk := find_disk(mount["disk"], state))
        except Wrong:
            continue  # it was deleted
        if mount["at"] in seen:
            raise Wrong(f"Two partitions cannot both be {mount['at']}", None)
        if part["use"]:
            raise Wrong("A partition cannot have two uses", None)
        part["use"] = mount["at"]
        seen[mount["at"]] = part
        kept.append(mount)
        fs, at, size = part["fs"], mount["at"], part["size"]
        if at == "/":
            if fs != "btrfs" or not part["fresh"]:
                missing.append("The partition for the system (/) has to be formatted as btrfs")
        elif at == "/boot":
            if fs != "ext4" or not part["fresh"] or part["lock"]:
                missing.append("The partition for /boot has to be formatted as ext4, without a lock")
            elif size < 10**9:
                missing.append("The partition for /boot needs 1 GB")
        elif at == "/efi":
            if fs != "vfat" or part["lock"] or not (part["fresh"] or part["type"] == ESP):
                missing.append("The partition for the start files (/efi) has to be an EFI partition or be formatted as FAT32")
            elif not part["fresh"] and disk["_efi"].get(part["path"], {}).get("free", 0) < 16 * MIB:
                missing.append("The partition for the start files (/efi) is full")
        elif at == "swap":
            if fs != "swap":
                missing.append("The partition for swap has to be formatted as swap")
        elif fs not in ("btrfs", "ext4"):
            missing.append(f"The partition for {at} has to be btrfs or ext4" + (" and not locked, or be formatted" if fs == "crypto_LUKS" else ""))
    for at, what in (("/", "a partition for the system (/)"), ("/boot", "a partition for the kernels (/boot)"), ("/efi", "a partition for the start files (/efi)")):
        if at not in seen:
            missing.append(f"Choose {what}")
    if "/" in seen and seen["/"]["size"] < SYSTEM_SIZE:
        missing.append("The system (/) needs 30 GB")
    return kept, missing


def is_windows(part):
    return not part["fresh"] and part["fs"] in ("ntfs", "BitLocker") and part["size"] > 15 * GIB


def warnings(found, state):
    """A Windows that stays, but whose start files go. They may lie on another disk"""
    starts = lambda disk: any(e.get("windows") for e in disk["_efi"].values())
    was = {d["serial"]: d for d in found}
    lost = [d["serial"] for d in state if starts(was[d["serial"]]) and not starts(d)]
    foreign = any(not any(map(is_windows, was[n]["partitions"])) for n in lost)
    return [f"Windows on {title(d)} will not start any more" for d in state if any(map(is_windows, d["partitions"])) and (d["serial"] in lost or foreign and not starts(was[d["serial"]]))]


def staying(before, now, steps):
    """What is on a disk with steps and keeps its files, in sentences"""
    named = {json.dumps(s.get("part")): s["do"] for s in steps if s["disk"] == now["serial"]}
    out = []
    for part in now["partitions"]:
        if part["fresh"] or isinstance(part["part"], str):
            continue
        do = named.get(json.dumps(part["part"]))
        old = next(p for p in before["partitions"] if p["part"] == part["part"])
        out.append(f"{text_of(old)} stays" + (", with another size" if do and old["size"] != part["size"] else " as it is" if not do else ", with another name"))
    return out


ORDER = ("table", "smaller", "delete", "larger", "make", "format", "name")


def look(steps, mounts, found, fresh=False):
    """{ steps, mounts, disks, erase, missing } after a list of steps. Raises Wrong"""
    if not isinstance(steps, list) or not isinstance(mounts, list):
        raise Wrong("The list of steps cannot be read", None)
    state = copy.deepcopy(found)
    kinds = {}
    kept = tidy(steps)
    for step in kept:
        kind = step["do"]
        if kind == "resize":
            size = find_part(step["part"], find_disk(step["disk"], state, step["_at"]), step["_at"])["size"]
            kind = "larger" if whole_mib(step["size"], step["_at"]) > size else "smaller"
        kinds[id(step)] = ORDER.index(kind)
    out = []
    for step in sorted(kept, key=lambda s: kinds[id(s)]):
        at = step.pop("_at")
        disk = find_disk(step["disk"], state, at)
        if step["do"] != "table" and disk["_table"]:
            raise Wrong(disk["_table"], at)
        extra = {"fresh": fresh} if step["do"] == "resize" else {}
        try:
            text, loses = globals()["do_" + step["do"]](disk, step, at, **extra)
        except (TypeError, KeyError):
            raise Wrong("A step says too much or too little", at) from None
        out.append({**step, "text": text, "loses": loses})
        disk["gaps"] = base.gaps(disk)
        disk["free"] = max((g["size"] for g in disk["gaps"]), default=0)
        disk["text"] = base.summary(disk)
    mounts, missing = mounting(state, mounts)
    for disk in state:
        for part in disk["partitions"]:
            if part["use"] == "/efi" and part["fresh"]:
                part["type"] = ESP
        disk["stays"] = staying(next(d for d in found if d["serial"] == disk["serial"]), disk, out)
    return {"steps": out, "warnings": warnings(found, state), "mounts": mounts, "disks": state, "erase": sorted({s["disk"] for s in out if s["loses"]}), "missing": missing}


def make_room(wish, lock, found):
    """The steps for Muda beside a Windows that becomes smaller"""
    if not isinstance(wish, dict) or set(wish) != {"disk", "part", "size"} or type(lock) is not bool:
        raise Wrong("The wish for room cannot be read", None)
    name = wish["disk"]
    steps = [{"do": "resize", "disk": name, "part": wish["part"], "size": wish["size"]}]
    disk = find_disk(name, look(steps, [], found)["disks"])
    part = find_part(wish["part"], disk)
    start = -(-(part["start"] + part["size"]) // MIB) * MIB
    gap = next((g for g in disk["gaps"] if g["start"] == start), {"size": 0})
    if gap["size"] < SMALLEST // MIB * MIB:
        raise Wrong("Muda needs at least 60 GB. Make Windows a little smaller", 0)
    more, mounts = place(disk, gap, lock, 1)
    return steps + more, mounts


def place(disk, gap, lock, number):
    """What Muda needs, in one free space: (steps, mounts). The new partitions are called from this number on"""
    name, start = disk["serial"], gap["start"]
    efi = next((p for p in disk["partitions"] if disk["_efi"].get(p["path"], {}).get("free", 0) > 16 * MIB), None)
    wanted = ([] if efi else [("/efi", base.EFI_SIZE, "fat32", "MUDA_EFI", False)]) + [("/boot", base.BOOT_SIZE, "ext4", "muda-boot", False)]
    wanted.append(("/", gap["size"] - sum(w[1] for w in wanted), "btrfs", "muda", lock))
    steps, mounts = [], [{"disk": name, "part": efi["part"], "at": "/efi"}] if efi else []
    for number, (at, size, fs, label, locked) in enumerate(wanted, number):
        steps += [{"do": "make", "disk": name, "start": start, "size": size, "as": f"new{number}"}, {"do": "format", "disk": name, "part": f"new{number}", "fs": fs, "label": label, "lock": locked}]
        mounts.append({"disk": name, "part": f"new{number}", "at": at})
        start += size
    return steps, mounts


def add_muda(steps, mounts, wish, found):
    """The button "Put Muda here": the list so far and Muda in one free space"""
    if not isinstance(wish, dict) or set(wish) != {"disk", "start", "lock", "number"} or type(wish["lock"]) is not bool or type(wish["number"]) is not int:
        raise Wrong("The wish for a place cannot be read", None)
    now = look(steps, mounts, found)
    disk = find_disk(wish["disk"], now["disks"])
    gap = next((g for g in disk["gaps"] if g["start"] == wish["start"]), None)
    if not gap or gap["size"] < SMALLEST // MIB * MIB:
        raise Wrong("Muda needs at least 60 GB", None)
    more, places = place(disk, gap, wish["lock"], wish["number"])
    new = [m["at"] for m in places]
    return now["steps"] + more, [m for m in now["mounts"] if m["at"] not in new] + places


def answer(ask, found):
    """The command "steps" """
    enrich(found)
    try:
        if not isinstance(ask, dict):
            raise Wrong("The list of steps cannot be read", None)
        steps, mounts = make_room(ask["room"], ask.get("lock", True), found) if "room" in ask else (ask.get("steps", []), ask.get("mounts", []))
        if "muda" in ask:
            steps, mounts = add_muda(steps, mounts, ask["muda"], found)
        done = look(steps, mounts, found)
        return {"ok": True, **done, "disks": base.shown(done["disks"])}
    except Wrong as problem:
        return {"ok": False, "why": str(problem), "step": problem.at}


# --- The plan -------------------------------------------------------------------------------------------------------

def check(plan, found):
    """The job for Custom, or Refused"""
    if plan.get("second") is not None or "lock" in plan:
        raise Refused("The plan mixes the easy and the advanced way")
    enrich(found)
    steps, mounts = plan.get("steps"), plan.get("mounts")
    if on_battery() and any(isinstance(s, dict) and s.get("do") == "resize" for s in steps or []):
        raise Refused("Plug in the charger first. Files can be lost when the power goes while a partition changes its size")
    if plan.get("copy") is not True and any(isinstance(s, dict) and s.get("do") == "resize" for s in steps or []):
        raise Refused("Make a copy of your files first, and say so on the last page")
    done = look(steps, mounts, found, fresh=True)
    if done["missing"]:
        raise Refused(done["missing"][0])
    if [{k: v for k, v in s.items() if k not in ("text", "loses")} for s in steps] != [{k: v for k, v in s.items() if k not in ("text", "loses")} for s in done["steps"]] or len(done["mounts"]) != len(mounts):
        raise Refused("The steps are not in the order they are done")
    if not isinstance(plan.get("erase"), list) or sorted(map(str, plan["erase"])) != done["erase"]:
        raise Refused("The disks where something is lost are not the ones that were confirmed")
    names = {s["disk"] for s in done["steps"]} | {m["disk"] for m in done["mounts"]}
    wanted = {d.get("serial"): d for d in plan.get("disks") or [] if isinstance(d, dict)}
    if set(wanted) != names:
        raise Refused("The plan does not name the disks it uses")
    for disk in found:
        if disk["serial"] in names and (disk["size"], disk["table"]) != (wanted[disk["serial"]].get("size"), wanted[disk["serial"]].get("table")):
            raise Refused(f"{title(disk)} has changed since it was chosen. Choose again")
    use = {p["use"]: (d, p) for d in done["disks"] for p in d["partitions"] if p["use"]}
    root, efi = use["/"][1], use["/efi"]
    others = any(p["lock"] and p["fresh"] for at, (_, p) in use.items() if at not in ("/", "swap"))
    job = {"mode": "custom", "lock": "all" if root["lock"] else "second" if others else "none", "second": None, "places": [at[6:] for at in use if at.startswith("/data/")],
           "system": next(d for d in found if d["serial"] == efi[0]["serial"]), "efi": None if efi[1]["fresh"] else efi[1], "entry": bool(efi[0]["_efi"]), "use": use, "done": done, "names": names,
           "windows": [p for d in done["disks"] for p in d["partitions"] if d["_efi"].get(p["path"], {}).get("windows")],
           "oldWindows": any(map(base.starts_old_windows, done["disks"]))}
    return job


def words(job, found):
    done = job["done"]
    stays = [f"{title(d)}. {base.content(d)}" for d in found if d["serial"] not in job["names"]]
    stays += [f"On {d['name']}: {text}" for d in done["disks"] if d["serial"] in job["names"] for text in d["stays"]]
    return {"ok": True, "erased": done["warnings"] + [s["text"] for s in done["steps"] if s["loses"]], "stays": stays,
            "muda": [f"{at}: {human(p['size'])} on {d['name']}" + (", locked" if p["lock"] else "") + ("" if p["fresh"] else ", kept as it is") for at, (d, p) in job["use"].items()],
            "steps": [s["text"] for s in done["steps"]]}


# --- Doing it -------------------------------------------------------------------------------------------------------

class Custom(base.Install):
    def mark(self):
        """Called right before a step writes for the first time"""
        unfinished = f"Begun, but not finished: {self.now}."
        if unfinished not in self.touched:
            self.touched.append(unfinished)

    def table(self, disk):
        return json.loads(run("sfdisk", "--json", disk["path"]))["partitiontable"]

    def edit(self, disk, *command, send="", change):
        """One change of a partition table. change(partitions) makes the same change on the list from before; anything
        else that is different afterwards stops everything"""
        saved = base.WORK / f"table-{disk['serial'].replace('/', '_')}"
        if not saved.exists():
            saved.write_bytes(b"".join(b for _, b in base.table_bytes(disk["path"], disk["size"], disk["sector"])))
        before = self.table(disk)
        self.mark()
        run("sfdisk", "--no-reread", "--no-tell-kernel", "--wipe", "never", "--wipe-partitions", "never", *command, send=send)
        now = self.table(disk)
        expected = sorted(change(copy.deepcopy(before["partitions"] if "partitions" in before else [])), key=lambda p: p["start"])
        slim = lambda parts: [{k: p.get(k, "") for k in SAME if k != "node" or p.get("node")} for p in sorted(parts, key=lambda p: p["start"])]
        have = now.get("partitions", [])
        for want, got in zip(expected, sorted(have, key=lambda p: p["start"])):
            want.setdefault("node", got["node"])
        if slim(expected) != slim(have) or any(before[k] != now[k] for k in ("id", "firstlba", "lastlba")):
            raise Refused("The partition table is not as it should be after a step")
        self.guard.look()
        return now

    def node(self, step):
        """The device of the partition a step names, only if it is still exactly that one"""
        ref = step["part"]
        disk = next(d for d in self.job["disks"] if d["serial"] == step["disk"])
        if isinstance(ref, str):
            return disk, self.nodes[(step["disk"], ref)]
        part = next(p for p in disk["partitions"] if p["part"] == ref)
        entry = next((p for p in self.table(disk).get("partitions", []) if p.get("uuid") == ref["id"]), None)
        size = self.sizes.get(part["path"], ref["size"])
        name = pathlib.Path(part["path"]).name
        if not entry or entry["node"] != part["path"] or (entry["start"] * disk["sector"], entry["size"] * disk["sector"]) != (ref["start"], size) \
                or (int(sysfs(name, "start", "-1")) * 512, int(sysfs(name, "size", "-1")) * 512) != (ref["start"], size):
            raise Refused(f"{text_of(part)} is not the partition that was chosen any more")
        if part["path"] in self.guard.closed:
            self.guard.open(part["path"])
        return disk, part["path"]

    def step_table(self, step):
        disk = next(d for d in self.job["disks"] if d["serial"] == step["disk"])
        old = base.table_bytes(disk["path"], disk["size"], disk["sector"])
        (base.WORK / f"table-{disk['serial'].replace('/', '_')}").write_bytes(b"".join(b for _, b in old))
        self.guard.closed = [p for p in self.guard.closed if p not in [q["path"] for q in disk["partitions"]]]
        self.erase(disk, f"Begun, but not finished: {self.now}.", "label: gpt\n")
        if self.table(disk).get("partitions") or any(pathlib.Path("/sys/class/block", pathlib.Path(disk["path"]).name).glob("*/partition")):
            raise Refused("The disk is not empty after the step")

    def step_resize(self, step):
        disk, node = self.node(step)
        part = next(p for p in disk["partitions"] if p["path"] == node)
        size, old, fs, sector = step["size"], part["size"], part["fs"], disk["sector"]

        def table():
            number = str(part["number"])

            def change(parts):
                next(p for p in parts if p["node"] == node)["size"] = size // sector
                return parts
            self.edit(disk, "-N", number, disk["path"], send=f"start={part['start'] // sector}, size={size // sector}\n", change=change)
            run("partx", "--update", "--nr", number, disk["path"])
            self.sizes[node] = size
            if int(sysfs(pathlib.Path(node).name, "size")) * 512 != size:
                raise Refused("The partition did not get its new size")

        if size < old and on_battery():
            raise Refused("Plug in the charger first. Files can be lost when the power goes while a partition is made smaller")
        if size > old:
            table()
        if fs == "ntfs":
            how = ["-s", size] if size < old else []
            run("ntfsresize", "--no-progress-bar", "--no-action", *how, node)
            self.mark()
            run("ntfsresize", "--no-progress-bar", *how, node, send="y\n")
            if size < old:
                # An old fault of ntfsresize left parts of files behind the new end. Nothing is cut off before this is known
                each = self.cluster(node)
                behind = run("ntfscluster", "-f", "-c", f"{size // each}-{old // each}", node)
                if "* no inode found" not in behind:
                    raise Refused("Parts of files are still behind the new end. The partition keeps its size, so nothing is lost")
            info = run("ntfsresize", "--info", "--force", "--no-progress-bar", node)
            if int(re.search(r"Current volume size: (\d+) bytes", info)[1]) > size:
                raise Refused("The files are not as small as they should be. The partition keeps its size, so nothing is lost")
        elif fs == "ext4":
            self.mark()
            run("e2fsck", "-f", "-p", node, ok=(0, 1))
            run("resize2fs", node, f"{size // 1024}K")
            run("e2fsck", "-f", "-n", node)
        else:
            self.mark()
            with base.mounted(node, base.LOOK, "-t", "btrfs"):
                run("btrfs", "filesystem", "resize", str(size), base.LOOK)
            run("btrfs", "check", "--readonly", node)
        if size < old:
            table()

    @staticmethod
    def cluster(node):
        return int(re.search(r"Cluster Size: (\d+)", run("ntfsinfo", "-f", "-m", node))[1])

    def step_delete(self, step):
        disk, node = self.node(step)
        number = sysfs(pathlib.Path(node).name, "partition")
        self.edit(disk, "--delete", disk["path"], number, change=lambda parts: [p for p in parts if p["node"] != node])
        run("partx", "--delete", "--nr", number, disk["path"])

    def step_make(self, step):
        disk = next(d for d in self.job["disks"] if d["serial"] == step["disk"])
        sector, name = disk["sector"], str(uuid.uuid4()).upper()
        entry = {"start": step["start"] // sector, "size": step["size"] // sector, "type": LINUX, "uuid": name, "name": "muda"}
        self.added.append((disk, name, entry["start"], entry["size"]))
        now = self.edit(disk, "--append", disk["path"], send=f'start={entry["start"]}, size={entry["size"]}, type={LINUX}, uuid={name}, name="muda"\n', change=lambda parts: [*parts, entry])
        node = next(p["node"] for p in now["partitions"] if p["uuid"] == name)
        run("partx", "--add", "--nr", re.search(r"\d+$", node)[0], disk["path"])
        for _ in range(50):
            if os.path.exists(node) and sysfs(pathlib.Path(node).name, "size"):
                break
            time.sleep(.1)
        self.nodes[(step["disk"], step["as"])] = node
        self.made[node] = (disk["path"], step["start"], step["size"])
        self.ours(node)

    def step_format(self, step):
        disk, node = self.node(step)
        ref, fs, label = step["part"], step["fs"], step.get("label", "")
        target = next(p for d in self.job["done"]["disks"] if d["serial"] == step["disk"] for p in d["partitions"] if p["part"] == ref)
        if not isinstance(ref, str):
            self.made[node] = (disk["path"], ref["start"], self.sizes.get(node, ref["size"]))
            self.nodes[(step["disk"], json.dumps(ref))] = node
        at = target["use"]
        type_ = ESP if at == "/efi" else LUKS if step.get("lock") and fs != "swap" else FILES[fs][0]

        def change(parts):
            next(p for p in parts if p["node"] == node)["type"] = type_
            return parts
        self.edit(disk, "--part-type", disk["path"], sysfs(pathlib.Path(node).name, "partition"), type_, change=change)
        run("wipefs", "-a", self.ours(node))
        device = node
        if step.get("lock") and fs != "swap":
            name = "muda-" + ("root" if at == "/" else at.strip("/").replace("/", "-") or f"part{len(self.opened)}")
            if at not in ("", "/") and self.job["lock"] == "all":
                self.keys[name] = secrets.token_bytes(512)
            device = self.lock_up(node, name, self.keys.get(name))
        if at == "/":
            self.root = (node, device, label)  # made with its subvolumes, in prepare
            return
        if step.get("lock") and fs == "swap":
            return  # a new key at each start: there is nothing to make now
        run(*{"btrfs": ["mkfs.btrfs", "-f", *(["-L", label] if label else [])], "ext4": ["mkfs.ext4", "-q", "-F", "-L", label], "exfat": ["mkfs.exfat", *(["-L", label] if label else [])],
              "ntfs": ["mkfs.ntfs", "-Q", "-F", *(["-L", label] if label else [])], "fat32": ["mkfs.fat", "-F", "32", *(["-n", label.upper()] if label else [])], "swap": ["mkswap", "-L", label]}[fs], device)
        if at.startswith("/data/"):
            with base.mounted(device, base.DATA):
                if at == "/data/machines" and fs == "btrfs":
                    run("chattr", "+C", base.DATA)
                os.chown(base.DATA, *((1000, 1000) if at == "/data/projects" else (0, 0)))
                os.chmod(base.DATA, 0o700 if at == "/data/backups" else 0o755)
        if device != node:
            self.close(self.opened.pop())

    def step_name(self, step):
        disk, node = self.node(step)

        def change(parts):
            next(p for p in parts if p["node"] == node)["name"] = step["name"]
            return parts
        self.edit(disk, "--part-label", disk["path"], sysfs(pathlib.Path(node).name, "partition"), step["name"], change=change)

    def put_back(self):
        """After an error the partitions made in this run go again, so that their space is free for the next try. One that was
        there before never goes, also when this run formatted it: they are known by the id that was made up for them here"""
        if not self.added:
            return
        steps, count = self.job["done"]["steps"], len(self.finished)
        ours = lambda step: isinstance(step.get("part", step.get("as")), str)
        begun = [t for t in self.touched if t.startswith("Begun")] if count < len(steps) and not ours(steps[count]) else []
        self.now = "Taking away the partitions that were made just now"
        note(f"-- {self.now}")
        while self.added:
            disk, name, start, size = self.added[-1]
            entry = next((p for p in self.table(disk).get("partitions", []) if p.get("uuid") == name), None)
            if entry:
                if (entry["start"], entry["size"]) != (start, size):
                    raise Refused(f"{entry['node']} is not as it was made")
                known = pathlib.Path(entry["node"]).name
                if sysfs(known, "start"):
                    if (int(sysfs(known, "start")) * 512, int(sysfs(known, "size")) * 512) != (start * disk["sector"], size * disk["sector"]):
                        raise Refused(f"{entry['node']} is not as it was made")
                    run("partx", "--delete", "--nr", sysfs(known, "partition"), disk["path"])  # the kernel refuses while it is in use
                self.edit(disk, "--delete", disk["path"], re.search(r"\d+$", entry["node"])[0], change=lambda parts: [p for p in parts if p.get("uuid") != name])
            self.added.pop()
        self.finished = [s["text"] for s in steps[:count] if not ours(s)]
        self.touched = [once_done(text) for text in self.finished] + begun

    def prepare(self):
        job = self.job
        self.nodes, self.sizes, self.root = {}, {}, None
        self.fstab, self.crypttab, self.home = [], [], None
        for step in job["done"]["steps"]:
            note(f"-- {step['text']}")
            self.now = step["text"]
            getattr(self, "step_" + step["do"])(step)
            self.touched = [once_done(text) for text in [*self.finished, self.now]]
            self.finished.append(step["text"])
            self.guard.look()
        def device(at):
            disk, part = job["use"][at]
            ref = part["part"]
            return self.nodes[(disk["serial"], ref if isinstance(ref, str) else json.dumps(ref))] if part["fresh"] else part["path"]

        rest = []
        for at, (_, part) in job["use"].items():
            if at in ("/", "/boot", "/efi"):
                continue
            node, name, how = device(at), "muda-" + at.strip("/").replace("/", "-"), SOFT
            if at == "swap":
                if part["lock"]:
                    self.crypttab.append(f"muda-swap PARTUUID={run('blkid', '-p', '-s', 'PART_ENTRY_UUID', '-o', 'value', node).strip()} /dev/urandom swap,cipher=aes-xts-plain64,size=512,nofail")
                source = "/dev/mapper/muda-swap" if part["lock"] else f"UUID={self.uuid_of(node)}"
                rest.append((source, "none", "swap", "pri=10,nofail"))
                continue
            source = f"/dev/mapper/{name}" if part["lock"] else f"UUID={self.uuid_of(node)}"
            if part["lock"]:
                asks = name not in self.keys
                later = asks and at != "/home"
                luks = run("cryptsetup", "luksUUID", node).strip()
                self.crypttab.append(f"{name} UUID={luks} " + (f"none luks{',noauto,nofail' if later else ''}" if asks else f"/etc/cryptsetup-keys.d/{name}.key luks" + (f",{SOFT}" if at != "/home" else "")))
                if later:
                    how = "noauto," + SOFT
                    self.on_demand += [f"systemd-cryptsetup@{name.replace('-', chr(92) + 'x2d')}.service", at[1:].replace("/", "-") + ".mount"]
            fast = base.BTRFS if part["fs"] == "btrfs" else "noatime"
            rest.append((source, at, part["fs"], fast + ("" if at == "/home" else "," + how)))
            if at == "/home":
                self.home = (node, name if part["lock"] else None, part)
        node, mapped, label = self.root
        self.assemble(node, mapped, device("/boot"), device("/efi"), label or "muda", job["lock"] == "all", {"@home"} if self.home else set(), "swap" not in job["use"])
        self.fstab += rest

    @staticmethod
    def uuid_of(node):
        return run("blkid", "-p", "-s", "UUID", "-o", "value", node).strip()

    def mount_home(self):
        """A /home of its own comes in only now, so nothing of the image is written over files that are kept"""
        if not self.home:
            return
        node, name, part = self.home
        if name:
            run("cryptsetup", "open", "--key-file=-", node, f"{name}-install", send=self.secret["disk"])
            self.opened.append(f"{name}-install")
            node = f"/dev/mapper/{name}-install"
        elif node in self.guard.closed:
            self.guard.open(node)
        run("mount", "-t", part["fs"], "-o", base.BTRFS if part["fs"] == "btrfs" else "noatime", node, base.ROOT / "home")
