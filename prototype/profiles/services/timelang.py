#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Clock, time zone and the languages of the system.

  timelang.py status            { ok, zone, auto, canAuto, synced, last (ms), server, canSync }
  timelang.py zones             { ok, zones: [{ id, offset }] }  offset: minutes from UTC today
  timelang.py zone ZONE
  timelang.py auto on|off       the clock sets itself (NTP)
  timelang.py time MS           by hand: milliseconds since 1970
  timelang.py sync              asks the time server again
  timelang.py locale            { ok, set: { LANG, LC_... }, installed, available, service }
  timelang.py set-locale KEY=VALUE...   the others stay; localed runs locale-gen when a language is missing

systemd over D-Bus (timedate1, timesync1, locale1, busctl). The question for the password is polkit's.
An error is a word that the service translates: denied, missing, or the text of the system.
Same file in shell/profiles/services and prototype/profiles/services.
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

TIME = ("org.freedesktop.timedate1", "/org/freedesktop/timedate1", "org.freedesktop.timedate1")
LOCALE = ("org.freedesktop.locale1", "/org/freedesktop/locale1", "org.freedesktop.locale1")
CLOCKS = ("systemd-timesyncd.service", "chronyd.service", "ntpd.service", "openntpd.service")
STAMP = Path("/run/systemd/timesync/synchronized")
KEYS = ("LANG", "LC_ADDRESS", "LC_COLLATE", "LC_CTYPE", "LC_IDENTIFICATION", "LC_MEASUREMENT", "LC_MESSAGES", "LC_MONETARY",
        "LC_NAME", "LC_NUMERIC", "LC_PAPER", "LC_TELEPHONE", "LC_TIME", "LANGUAGE")


def bus(command, *args, wait=120):
    done = subprocess.run(["busctl", "--json=short", "--system", f"--timeout={wait}", command, *args], capture_output=True, text=True)
    if done.returncode:
        said = done.stderr.strip().removeprefix("Call failed: ")
        if re.search(r"authenti|authoriz|denied|dismissed|not permitted", said, re.I):
            raise OSError("denied")
        if re.search(r"not provided|not found|activat|Unknown object|No such file|connect|busctl", said, re.I):
            raise OSError("missing")
        raise OSError(said or "missing")
    return json.loads(done.stdout)["data"] if done.stdout.strip() else None


def props(service):
    return {k: v["data"] for k, v in bus("call", service[0], service[1], "org.freedesktop.DBus.Properties", "GetAll", "s", service[2])[0].items()}


def clock_unit():
    done = subprocess.run(["systemctl", "is-active", *CLOCKS], capture_output=True, text=True)
    return next((unit for unit, state in zip(CLOCKS, done.stdout.split()) if state == "active"), "")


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
    return {"ok": True, "zone": p["Timezone"], "auto": p["NTP"], "canAuto": p["CanNTP"], "synced": p["NTPSynchronized"],
            "last": last, "server": server, "canSync": unit != ""}


def zones():
    now, out = datetime.now().astimezone(), []
    for name in bus("call", *TIME, "ListTimezones")[0]:
        # The short old names (EST, GB) say the same again
        if "/" not in name and name != "UTC" or name.startswith(("Etc/", "SystemV/", "US/")):
            continue
        try:
            out.append({"id": name, "offset": int(now.astimezone(zoneinfo.ZoneInfo(name)).utcoffset().total_seconds() // 60)})
        except (KeyError, ValueError):
            pass
    return {"ok": True, "zones": sorted(out, key=lambda z: (z["offset"], z["id"]))}


def zone(name):
    if not re.fullmatch(r"[A-Za-z0-9_+-]+(/[A-Za-z0-9_+-]+)*", name):
        raise ValueError("Not a time zone")
    bus("call", *TIME, "SetTimezone", "sb", name, "true")
    return {"ok": True}


def auto(on):
    bus("call", *TIME, "SetNTP", "bb", "true" if on == "on" else "false", "true")
    return {"ok": True}


def set_time(ms):
    bus("call", *TIME, "SetTime", "xbb", str(int(ms) * 1000), "false", "true")
    return {"ok": True}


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
            return {"ok": True}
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
    return {"ok": True, "set": now, "installed": sorted(set(installed)), "available": available, "service": service}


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
    return {"ok": True}


if __name__ == "__main__":
    try:
        said = {"status": status, "zones": zones, "zone": zone, "auto": auto, "time": set_time, "sync": sync, "locale": locale,
                "set-locale": set_locale}[sys.argv[1]](*sys.argv[2:])
    except (OSError, ValueError, KeyError, TypeError, IndexError) as error:
        said = {"ok": False, "error": str(error)}
    print(json.dumps(said))
