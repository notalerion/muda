#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Battery charge limit, by the first way that is there: UPower, then the devices of modules/devices.

  battery.py status      JSON: { ok, way, limit, choices, error }
  battery.py set LIMIT   100 is no limit; then the same JSON
  battery.py full        no limit for now; then the same JSON

way: "upower", the name of a device, "missing" (the battery can, but nothing here may set it) or "" (it cannot).
limit is what the battery has now, read back: 100 none, 0 one that the system chooses by itself.
Never asks for a password. Interface: org.freedesktop.UPower.Device.xml.
Same file in shell/profiles/services and prototype/profiles/services.
"""

import json
import os
import pathlib
import subprocess
import sys
import time

SUPPLIES = pathlib.Path(os.environ.get("MUDA_POWER_SUPPLY") or "/sys/class/power_supply")
UPOWER = "org.freedesktop.UPower"
DEVICE = "org.freedesktop.UPower.Device"
MODULES = pathlib.Path(os.environ.get("MUDA_MODULES_ROOT") or pathlib.Path(__file__).resolve().parents[3] / "modules")
sys.path.insert(0, str(MODULES / "devices"))
sys.dont_write_bytecode = True
try:
    import devices
except ImportError:
    devices = None  # the module was taken out: UPower alone


def bus(*args):
    done = subprocess.run(["busctl", "--system", "--json=short", "--timeout=5", "--allow-interactive-authorization=no", *args],
                          capture_output=True, text=True, timeout=10)
    if done.returncode:
        raise RuntimeError(done.stderr.strip() or "busctl failed")
    return json.loads(done.stdout)["data"] if done.stdout.strip() else None


def upower():
    """[(path, properties)] of the batteries that take a limit."""
    found = []
    for path in bus("call", UPOWER, "/org/freedesktop/UPower", UPOWER, "EnumerateDevices")[0]:
        data = bus("call", UPOWER, path, "org.freedesktop.DBus.Properties", "GetAll", "s", DEVICE)[0]
        values = {key: value["data"] for key, value in data.items()}
        if values.get("Type") == 2 and values.get("PowerSupply") and values.get("ChargeThresholdSupported"):
            found.append((path, values))
    return found


def in_battery():
    """What the kernel says the battery has, or None."""
    for file in sorted(SUPPLIES.glob("BAT*/charge_control_end_threshold")):
        try:
            return int(file.read_text())
        except (OSError, ValueError):
            pass
    return None


def look():
    """(way, limit, choices, UPower's batteries)"""
    try:
        batteries = upower()
    except (RuntimeError, OSError, subprocess.TimeoutExpired):
        batteries = []
    if batteries:
        first = batteries[0][1]
        end = first.get("ChargeEndThreshold", 0)
        end = end if 0 < end < 100 else 0
        limit = end if first.get("ChargeThresholdEnabled") else 100
        # The system may choose by itself; then the file says nothing useful
        real = in_battery() if end else None
        return "upower", real or limit, [end, 100], batteries
    own = devices.charge() if devices else {"way": ""}
    if own["way"]:
        return own["way"], own["limit"], own["choices"], []
    limit = in_battery()
    return ("", 100, [], []) if limit is None else ("missing", limit, [], [])


def change(limit, once):
    way, _, choices, batteries = look()
    if limit not in choices:
        raise RuntimeError(f"{limit} % is not possible here")
    if way == "upower":
        for path, _ in batteries:
            bus("call", UPOWER, path, DEVICE, "EnableChargeThreshold", "b", "false" if limit == 100 else "true")
    else:
        try:
            devices.set_charge("full" if once else str(limit))
        except devices.Failed as problem:
            raise RuntimeError(str(problem)) from None
    time.sleep(0.5)  # the battery needs a moment before it tells the new one


def main(args):
    error = ""
    try:
        if args[0] == "set":
            change(int(args[1]), False)
        elif args[0] == "full":
            change(100, True)
    except (RuntimeError, OSError, ValueError, IndexError, subprocess.TimeoutExpired) as problem:
        error = str(problem)
    way, limit, choices, _ = look()
    print(json.dumps({"ok": error == "", "way": way, "limit": limit, "choices": choices, "error": error}))


if __name__ == "__main__":
    main(sys.argv[1:] or ["status"])
