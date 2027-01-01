#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Clock, time zone and the languages of the system.

  timelang.py status            { ok, zone, auto, canAuto, synced, last (ms), server, canSync, localBoard, windows }
  timelang.py zones             { ok, zones: [{ id, offset }] }  offset: minutes from UTC today
  timelang.py offsets ZONE...   { ok, offsets: { ZONE: minutes from UTC now } }
  timelang.py zone ZONE
  timelang.py auto on|off       the clock sets itself (NTP)
  timelang.py time MS           by hand: milliseconds since 1970
  timelang.py board local|utc   the clock of the board: local time is what Windows reads
  timelang.py sync              asks the time server again
  timelang.py locale            { ok, set: { LANG, LC_... }, installed, available, service }
  timelang.py set-locale KEY=VALUE...   the others stay; localed runs locale-gen when a language is missing

systemd over D-Bus (timedate1, timesync1, locale1, busctl). The question for the password is polkit's.
An error is a word that the service translates: denied, missing, or the text of the system.
"""

import json
import os
import re
import subprocess
import sys
import time
import zoneinfo
from datetime import datetime
from pathlib import Path

sys.path.insert(0, os.environ.get("MUDA_MODULES_ROOT") or str(Path(__file__).resolve().parents[3] / "modules"))
import hooks  # noqa: E402

TIME = ("org.freedesktop.timedate1", "/org/freedesktop/timedate1", "org.freedesktop.timedate1")
LOCALE = ("org.freedesktop.locale1", "/org/freedesktop/locale1", "org.freedesktop.locale1")
CLOCKS = ("systemd-timesyncd.service", "chronyd.service", "ntpd.service", "openntpd.service")
STAMP = Path("/run/systemd/timesync/synchronized")
WINDOWS_RESERVED = "e3c9e316-0b5c-4db8-817d-f92df00215ae"
WINDOWS_SMALLEST = 15 * 2**30
# timesyncd reads /etc/adjtime only at its start: https://github.com/systemd/systemd/blob/v263/src/timesync/timesyncd-manager.c#L280
LOCAL_BOARD = "timedatectl set-local-rtc 1 && systemctl try-restart systemd-timesyncd.service"
KEYS = ("LANG", "LC_ADDRESS", "LC_COLLATE", "LC_CTYPE", "LC_IDENTIFICATION", "LC_MEASUREMENT", "LC_MESSAGES", "LC_MONETARY",
        "LC_NAME", "LC_NUMERIC", "LC_PAPER", "LC_TELEPHONE", "LC_TIME", "LANGUAGE")


def bus(command, *args, wait=120):
    try:
        return hooks.bus(command, *args, within=wait)
    except OSError as error:
        said = str(error)
        if re.search(r"authenti|authoriz|denied|dismissed|not permitted", said, re.I):
            raise OSError("denied") from None
        if re.search(r"not provided|not found|activat|Unknown object|No such file|connect|busctl", said, re.I):
            raise OSError("missing") from None
        raise


def props(service):
    return {k: v["data"] for k, v in bus("call", service[0], service[1], "org.freedesktop.DBus.Properties", "GetAll", "s", service[2])[0].items()}


def clock_unit():
    done = subprocess.run(["systemctl", "is-active", *CLOCKS], capture_output=True, text=True)
    return next((unit for unit, state in zip(CLOCKS, done.stdout.split()) if state == "active"), "")


def holds_windows(disk):
    parts = disk.get("children", [])
    return (disk["tran"] != "usb" and any(p["parttype"] == WINDOWS_RESERVED for p in parts)
            and any(p["fstype"] in ("ntfs", "BitLocker") and p["size"] > WINDOWS_SMALLEST for p in parts))


def windows_here():
    done = subprocess.run(["lsblk", "-J", "-b", "-o", "TRAN,FSTYPE,PARTTYPE,SIZE"], capture_output=True, text=True)
    return done.returncode == 0 and any(map(holds_windows, json.loads(done.stdout)["blockdevices"]))


def status():
    p, unit = props(TIME), clock_unit()
    last, server = 0, ""
    if unit == CLOCKS[0]:
        try:
            last = int(STAMP.stat().st_mtime * 1000)
        except OSError:
            pass
        try:
            server = bus("get-property", "org.freedesktop.timesync1", "/org/freedesktop/timesync1", "org.freedesktop.timesync1.Manager", "ServerName")
        except OSError:
            pass
    elif unit == CLOCKS[1]:
        try:
            row = subprocess.run(["chronyc", "-c", "tracking"], capture_output=True, text=True).stdout.split(",")
            server, last = row[1], int(float(row[3]) * 1000)
        except (OSError, IndexError, ValueError):
            pass
    return {"zone": p["Timezone"], "auto": p["NTP"], "canAuto": p["CanNTP"], "synced": p["NTPSynchronized"],
            "last": last, "server": server, "canSync": unit != "",
            "localBoard": p["LocalRTC"], "windows": windows_here()}


def offset(name, now):
    return int(now.astimezone(zoneinfo.ZoneInfo(name)).utcoffset().total_seconds() // 60)


def offsets(*names):
    now, out = datetime.now().astimezone(), {}
    for name in names:
        try:
            out[name] = offset(name, now)
        except (KeyError, ValueError, OSError):
            pass
    return {"offsets": out}


def zones():
    now, out = datetime.now().astimezone(), []
    for name in bus("call", *TIME, "ListTimezones")[0]:
        # The short old names (EST, GB) say the same again
        if "/" not in name and name != "UTC" or name.startswith(("Etc/", "SystemV/", "US/")):
            continue
        try:
            out.append({"id": name, "offset": offset(name, now)})
        except (KeyError, ValueError):
            pass
    return {"zones": sorted(out, key=lambda z: (z["offset"], z["id"]))}


def zone(name):
    if not re.fullmatch(r"[A-Za-z0-9_+-]+(/[A-Za-z0-9_+-]+)*", name):
        raise ValueError("Not a time zone")
    bus("call", *TIME, "SetTimezone", "sb", name, "true")


def auto(on):
    bus("call", *TIME, "SetNTP", "bb", "true" if on == "on" else "false", "true")


def set_time(ms):
    bus("call", *TIME, "SetTime", "xbb", str(int(ms) * 1000), "false", "true")


def board(kind):
    if kind == "utc":
        bus("call", *TIME, "SetLocalRTC", "bbb", "false", "false", "true")
        return
    if kind != "local":
        raise ValueError("Not a kind of clock")
    done = subprocess.run(["pkexec", "/usr/bin/sh", "-c", LOCAL_BOARD], capture_output=True, text=True)
    if done.returncode in (126, 127):
        raise OSError("denied")
    if done.returncode:
        raise OSError(done.stderr.strip() or "missing")


def sync():
    unit = clock_unit()
    if not unit:
        raise OSError("missing")
    before = status()["last"]
    bus("call", "org.freedesktop.systemd1", "/org/freedesktop/systemd1", "org.freedesktop.systemd1.Manager", "RestartUnit", "ss", unit, "replace")
    for _ in range(20):
        time.sleep(0.5)
        now = status()
        if now["last"] > before or unit not in CLOCKS[:2] and now["synced"]:
            return None
    return {"ok": False, "error": "silent"}


def tidy(name):
    return name.replace(".utf8", ".UTF-8")


def locale():
    installed = [tidy(n) for n in subprocess.run(["locale", "-a"], capture_output=True, text=True, errors="replace").stdout.split()]
    installed = [n for n in installed if re.match(r"[a-z]{2,3}_[A-Z]{2}\.UTF-8", n)]
    available = []
    try:
        for line in Path("/usr/share/i18n/SUPPORTED").read_text().splitlines():
            name, _, kind = line.partition(" ")
            # Those without an ending are UTF-8 too: "mt_MT.UTF-8", but "aa_ER"
            if kind.strip() == "UTF-8" and re.match(r"[a-z]{2,3}_[A-Z]{2}", name):
                available.append(name)
    except OSError:
        pass
    now, service = {}, True
    try:
        now = dict(entry.split("=", 1) for entry in props(LOCALE)["Locale"])
    except OSError:
        service = False
        now = {k: os.environ[k] for k in KEYS if os.environ.get(k)}
    return {"set": now, "installed": sorted(set(installed)), "available": available, "service": service}


def set_locale(*pairs):
    now = dict(entry.split("=", 1) for entry in props(LOCALE)["Locale"])
    for pair in pairs:
        key, value = pair.split("=", 1)
        if key not in KEYS or not re.fullmatch(r"[a-z]{2,3}_[A-Z]{2}(\.UTF-8)?(@[a-z]+)?|", value):
            raise ValueError("Not a language")
        now[key] = value
    # What is not named is cleared, so all of them go. Making a language takes a minute on a slow computer
    entries = [f"{k}={v}" for k, v in now.items() if v]
    bus("call", *LOCALE, "SetLocale", "asb", str(len(entries)), *entries, "true", wait=600)


if __name__ == "__main__":
    hooks.serve({"status": status, "zones": zones, "offsets": offsets, "zone": zone, "auto": auto, "time": set_time, "board": board, "sync": sync, "locale": locale,
                 "set-locale": set_locale})
