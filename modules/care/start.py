#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# New: looked at systemd-analyze (critical-chain): it counts the person at the password and knows no earlier start
"""How long the computer took to start, and what held it up.

  start.py note     once for each start, called by services/care.qml half a minute after the shell

STATE/care/starts.json  { format, starts: the last ten, oldest first }, each { boot, t, parts, held, programs }
  parts     seconds: firmware, kernel (with the disk), system (until the sign-in screen), desktop (from the sign-in on). A part that
            cannot be told is not there. Never counted: the boot menu, a password, the sign-in screen
  held      { who, name, s }: what the sign-in screen waited for longest; who: network drive disk check unit
  programs  { "x.desktop": "little" | "some" | "much" }, read by plugins/muda-core/src/monitor/startup.rs
"""

import json
import os
import re
import sys
import time
from pathlib import Path

import common

STARTS = common.STATE / "starts.json"
KEPT = 10
MANAGER = ("org.freedesktop.systemd1", "/org/freedesktop/systemd1", "org.freedesktop.systemd1.Manager")
STAMPS = ("Firmware", "Loader", "InitRD", "Userspace")
PERSON = re.compile(r"systemd-cryptsetup@|muda-first-account\.service")
NETWORK_DRIVES = re.compile(r"nfs|cifs|smb|sshfs|rclone|davfs|ceph|gluster")
ENOUGH = 3
FIRST_MINUTES = 180
CPU_USED = "ae8f7b866b0347b9af31fe1c80b127c0"  # https://github.com/systemd/systemd/blob/main/src/systemd/sd-messages.h
# As Windows words it: https://support.microsoft.com/en-us/windows/experience/startup-boot/configure-startup-applications-in-windows
SOME, MUCH = 0.3, 1.0


def text(path):
    try:
        return Path(path).read_text(errors="replace")
    except OSError:
        return ""


def told(*args):
    return common.hooks.ran(*args, within=20)[1]


def seconds(digits):
    return int(digits) / 1e6 if digits.isdigit() else 0.0


def blocks(shown):
    return [dict(line.split("=", 1) for line in block.splitlines() if "=" in line) for block in shown.split("\n\n") if block.strip()]


def unit(block):
    began, stood, ended = (seconds(block.get(f"{name}TimestampMonotonic", "")) for name in ("InactiveExit", "ActiveEnter", "InactiveEnter"))
    return {"id": block.get("Id", ""), "names": block.get("Names", "").split(), "after": block.get("After", "").split(), "about": block.get("Description", ""),
            "where": block.get("Where", ""), "type": block.get("Type", ""), "began": began, "done": stood or ended, "again": 0 < ended <= began}


def chain(units, last, floor):
    """What `last` waited for, one after the other, back to the start of the system: [(unit, seconds)]"""
    out, now, seen = [], last, {last["id"]}
    while now["began"] > floor:
        earlier = [units[name] for name in now["after"] if name in units and name not in seen and floor < units[name]["done"] <= now["began"] + 0.01]
        if not earlier:
            break
        now = max(earlier, key=lambda u: u["done"])
        seen.add(now["id"])
        waited_from = floor if now["id"].endswith(".device") else max(floor, now["began"])
        out.append((now, now["done"] - waited_from))
    return out


def named(u, took):
    name = u["id"]
    who, called = "unit", u["about"] or name
    if "wait-online" in name:
        who, called = "network", ""
    elif name.startswith("systemd-fsck"):
        who, called = "check", ""
    elif name.endswith(".mount"):
        who, called = "drive" if NETWORK_DRIVES.search(u["type"]) else "disk", os.path.basename(u["where"]) or "/"
    elif name.endswith(".device"):
        who = "disk"
    return {"who": who, "name": called, "s": round(took, 1)}


def asked(units, start, end):
    """Seconds in which a person was asked, those at the same time once"""
    total, reached = 0.0, start
    for began, done in sorted((u["began"], u["done"]) for u in units.values() if PERSON.match(u["id"]) and u["began"]):
        began, done = max(began, reached), min(done or end, end)
        if done > began:
            total, reached = total + done - began, done
    return total


def measured(stamps, units, encrypted, session, shown):
    """(parts, held); all times in seconds since the kernel began. None when the sign-in screen came a second time"""
    firmware, loader, initrd, system = (stamps[name] for name in STAMPS)
    parts = {"firmware": firmware - loader} if firmware > loader > 0 else {}
    early = asked(units, 0, system)
    if initrd and early or not encrypted:
        parts["kernel"] = system - early
    held = None
    screen = next((u for u in units.values() if "display-manager.service" in u["names"]), None)
    if screen and screen["began"]:
        if screen["again"]:
            return None
        parts["system"] = screen["done"] - system - asked(units, system, screen["done"])
        links = [link for link in chain(units, screen, system) if not PERSON.match(link[0]["id"])]
        held = named(*max(links, key=lambda link: link[1])) if links else None
    if session and 0 < shown - session < 600:
        parts["desktop"] = shown - session
    return {name: round(max(0.0, s), 1) for name, s in parts.items()}, held


def usual(values):
    """The second best: one lucky start does not count, and a slow month does not become the measure"""
    return sorted(values)[1]


def verdict(starts):
    """What to say of the last start: { slow, took, before, part, who, name }; None without one. before is 0 while there is too little to compare"""
    if not starts:
        return None
    *earlier, last = starts
    parts, held = last["parts"], last["held"]
    if not parts:
        return None
    alike = [s["parts"] for s in earlier if s["parts"].keys() == parts.keys()]
    known = len(alike) >= ENOUGH
    normal = {name: usual([p[name] for p in alike]) if known else 0 for name in parts}
    took, before = sum(parts.values()), usual([sum(p.values()) for p in alike]) if known else 0
    more = {name: parts[name] - normal[name] for name in parts}
    who = max(more, key=more.get)
    said = {"who": who, "name": "", "s": parts[who]}
    if who == "system" and held and held["s"] >= more[who] / 2:
        said = held
    return {"slow": known and took > before * 1.5 and took - before >= 8, "took": round(took), "before": round(before), "part": round(said["s"]), "who": said["who"], "name": said["name"]}


def network_drives():
    lines = [line.split() for line in text("/etc/fstab").splitlines() if not line.lstrip().startswith("#")]
    return any(len(f) > 3 and (NETWORK_DRIVES.search(f[2]) or "_netdev" in f[3].split(",")) for f in lines)


def last():
    said = verdict(common.read(STARTS, {}).get("starts", []))
    if said:
        said["fix"] = "waiting" if said["slow"] and said["who"] == "network" and not network_drives() else ""
    return said


def entry(name):
    """app-NAME@autostart.service, written by systemd-xdg-autostart-generator, is NAME.desktop"""
    found = re.fullmatch(r"app-(.+)@autostart\.service", name)
    return re.sub(r"\\x([0-9a-f]{2})", lambda m: chr(int(m[1], 16)), found[1]) + ".desktop" if found else ""


def word(used):
    return "much" if used > MUCH else "some" if used > SOME else "little"


def invocation(group):
    """Browsers move into a scope of their own; what started them stands in their environment"""
    try:
        pid = Path(f"/sys/fs/cgroup{group}/cgroup.procs").read_text().split()[0]
        found = re.search(rb"(?:^|\0)INVOCATION_ID=([0-9a-f]+)", Path(f"/proc/{pid}/environ").read_bytes())
        return found[1].decode() if found else ""
    except (OSError, IndexError):
        return ""


def programs():
    shown = blocks(told("systemctl", "--user", "show", "app-*@autostart.service", "app-*.scope", "-p", "Id,InvocationID,CPUUsageNSec,ControlGroup"))
    ended = []
    for line in told("journalctl", "--user", "-b", "-q", "--no-pager", "-o", "json", f"MESSAGE_ID={CPU_USED}").splitlines():
        try:
            ended.append(json.loads(line))
        except ValueError:
            continue
    rows = [(b["Id"], b.get("InvocationID", ""), b.get("CPUUsageNSec", ""), b.get("ControlGroup", "")) for b in shown if b.get("Id")]
    rows += [(str(e.get("USER_UNIT")), str(e.get("USER_INVOCATION_ID")), str(e.get("CPU_USAGE_NSEC")), "") for e in ended]
    owner = {run: entry(name) for name, run, _, _ in rows if entry(name)}
    used = {}
    for name, run, spent, group in rows:
        app = entry(name) or (owner.get(invocation(group), "") if group and name.endswith(".scope") else "")
        if app and spent.isdigit():
            used[app] = used.get(app, 0) + int(spent) / 1e9
    return {app: word(s) for app, s in used.items()}


def stamps():
    names = [f"{name}TimestampMonotonic" for name in STAMPS]
    lines = told("busctl", "get-property", *MANAGER, *names).splitlines()
    return dict(zip(STAMPS, (seconds(line.split()[-1]) for line in lines))) if len(lines) == len(names) else None


def signed_in():
    session = told("loginctl", "show-user", str(os.getuid()), "--value", "-p", "Display").strip()
    return seconds(told("loginctl", "show-session", session, "--value", "-p", "TimestampMonotonic").strip()) if session else 0.0


def desktop_stood():
    """`muda shell start` renames this file once something is on the screen"""
    try:
        there = (common.RUNTIME.parent / "muda-shell.up").stat().st_ctime
    except OSError:
        return 0.0
    return there - time.time() + time.clock_gettime(time.CLOCK_MONOTONIC)


def note():
    boot = text("/proc/sys/kernel/random/boot_id").strip()
    with common.lock("starts") as mine:
        starts = common.read(STARTS, {}).get("starts", [])
        if not mine or not boot or any(s["boot"] == boot for s in starts):
            return
        session, at = signed_in(), stamps()
        just_signed_in = session and time.clock_gettime(time.CLOCK_MONOTONIC) - session < FIRST_MINUTES
        if not at or not just_signed_in:
            return
        shown = told("systemctl", "show", "*", "-p", "Id,Names,After,Description,Where,Type,InactiveExitTimestampMonotonic,ActiveEnterTimestampMonotonic,InactiveEnterTimestampMonotonic")
        units = {u["id"]: u for u in map(unit, blocks(shown))}
        encrypted = any(text(path).startswith("CRYPT-") for path in Path("/sys/class/block").glob("dm-*/dm/uuid"))
        found = measured(at, units, encrypted, session, desktop_stood())
        if found:
            parts, held = found
            common.write(STARTS, {"format": 1, "starts": [*starts, {"boot": boot, "t": int(time.time()), "parts": parts, "held": held, "programs": programs()}][-KEPT:]})


if __name__ == "__main__":
    if sys.argv[1:] != ["note"]:
        sys.exit(__doc__)
    note()
