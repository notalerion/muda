#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Game controllers: which are there, what is pressed, and vibration. Straight from the kernel's input devices.

  gamepads.py follow      a line now and at every change: { ok, pads: [{ id, name, make, bus, battery, charging, rumble,
                          usable, sticks, triggers, hat, buttons, more }] }
  gamepads.py watch ID    a line for every change, 30 a second at most: { ok, left, right, triggers, hat, down }
  gamepads.py rumble ID   shakes for half a second, first the strong motor, then the weak one

make: "xbox", "playstation", "nintendo" or "". buttons: names of the places on the controller that this one has;
more: how many buttons it has beyond those. It reads only what the user may read (systemd gives controllers to the
one who sits in front). Nothing is stored; there is no dead zone here, because games read the device themselves
and take no notice of one.
"""

import fcntl
import json
import os
import pathlib
import re
import select
import struct
import subprocess
import sys
import time

# Another place only for tests
CLASS = pathlib.Path(os.environ.get("MUDA_INPUT_CLASS") or "/sys/class/input")
NODES = pathlib.Path(os.environ.get("MUDA_INPUT_NODES") or "/dev/input")
EVENT = struct.Struct("llHHi")
KEY, ABS, FF = 1, 3, 21
X, Y, Z, RX, RY, RZ, GAS, BRAKE, HATX, HATY = 0, 1, 2, 3, 4, 5, 9, 10, 16, 17
PLACES = {304: "south", 305: "east", 307: "north", 308: "west", 310: "l1", 311: "r1", 312: "l2", 313: "r2", 314: "select",
          315: "start", 316: "home", 317: "l3", 318: "r3", 544: "up", 545: "down", 546: "left", 547: "right"}
MAKES = {"045e": "xbox", "054c": "playstation", "057e": "nintendo"}


def read(path):
    try:
        return path.read_text(errors="replace").strip()
    except OSError:
        return ""


def bits(path):
    """The numbers a capability file has; it is written in words of the machine, the highest first."""
    size = struct.calcsize("l") * 8
    return {n * size + b for n, word in enumerate(reversed(read(path).split())) for b in range(size) if int(word, 16) >> b & 1}


def layout(event):
    """Which axis is what: controllers differ, and so do the kernel's drivers."""
    has = bits(CLASS / event / "device/capabilities/abs")
    right = (RX, RY) if {RX, RY} <= has else (Z, RZ) if {Z, RZ} <= has else ()
    triggers = (BRAKE, GAS) if {BRAKE, GAS} <= has else (Z, RZ) if right != (Z, RZ) and {Z, RZ} <= has else ()
    return {"left": (X, Y) if {X, Y} <= has else (), "right": right, "triggers": triggers, "hat": (HATX, HATY) if {HATX, HATY} <= has else ()}


def places(event):
    top = CLASS / event / "device"
    names = dict(PLACES)
    # The xpad driver calls the left button "north": its number is that of the letter X
    if read(top / "id/vendor") == "045e" or os.path.basename(os.path.realpath(top / "device/driver")) == "xpad":
        names[307], names[308] = "west", "north"
    return names


def pads():
    found = []
    for top in sorted(CLASS.glob("event*"), key=lambda p: int(p.name[5:] or 0)):
        keys = bits(top / "device/capabilities/key")
        # The first button of a gamepad or of a joystick. Virtual keyboards have every key there is: those have an A too
        if not keys & {0x130, 0x120} or 30 in keys:
            continue
        axes, names = layout(top.name), places(top.name)
        supply = next(iter(sorted((top / "device/device/power_supply").glob("*"))), None)
        charge = read(supply / "capacity") if supply else ""
        found.append({
            "id": top.name, "name": read(top / "device/name") or "Controller",
            "make": MAKES.get(read(top / "device/id/vendor"), ""),
            "bus": {"0003": "usb", "0005": "bluetooth"}.get(read(top / "device/id/bustype"), ""),
            "battery": int(charge) if charge.isdigit() else -1, "charging": bool(supply) and read(supply / "status") == "Charging",
            "rumble": 0x50 in bits(top / "device/capabilities/ff"), "usable": os.access(NODES / top.name, os.R_OK),
            "sticks": [bool(axes["left"]), bool(axes["right"])], "triggers": bool(axes["triggers"]), "hat": bool(axes["hat"]) or 544 in keys,
            "buttons": [name for code, name in names.items() if code in keys],
            "more": len([k for k in keys if 0x100 <= k < 0x2f0 and k not in names])})
    return {"ok": True, "pads": found}


def say(answer):
    print(json.dumps(answer), flush=True)


def follow():
    last = pads()
    say(last)
    try:
        watcher = subprocess.Popen(["setpriv", "--pdeathsig", "TERM", "udevadm", "monitor", "--udev", "--subsystem-match=input", "--subsystem-match=power_supply"],
                                   stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    except OSError:
        return last
    if not watcher.stdout:
        return last
    out_fd = watcher.stdout.fileno()
    poller = select.poll()
    poller.register(out_fd, select.POLLIN | select.POLLHUP | select.POLLERR)
    poller.register(1, select.POLLHUP | select.POLLERR)
    while True:
        events = poller.poll(60000)
        if any(fd == 1 for fd, _ in events):
            break
        if any(fd == out_fd for fd, _ in events) and not os.read(out_fd, 65536):
            break
        time.sleep(0.3)
        now = pads()
        if now != last:
            last = now
            say(last)
    return last


def node(event):
    # Only what the list offers
    if not re.fullmatch(r"event\d+", event) or event not in [p["id"] for p in pads()["pads"]]:
        raise OSError("This controller is not there any more")
    return NODES / event


def span(fd, axis):
    try:
        got = struct.unpack("6i", fcntl.ioctl(fd, 0x80184540 + axis, bytes(24)))
        return got[0], got[1], got[2]
    except OSError:
        return 0, 0, 0


def watch(event):
    axes, names = layout(event), places(event)
    fd = os.open(node(event), os.O_RDONLY | os.O_NONBLOCK)
    spans, value = {}, {}
    for axis in {a for group in axes.values() for a in group}:
        value[axis], low, high = span(fd, axis)
        spans[axis] = (low, high) if high > low else (-1, 1) if axis in (HATX, HATY) else (0, 1023) if axis in axes["triggers"] else (-32768, 32767)
    try:
        held = fcntl.ioctl(fd, 0x80604518, bytes(96))
        down = {n for n in range(96 * 8) if held[n // 8] >> n % 8 & 1}
    except OSError:
        down = set()
    extra = sorted(k for k in bits(CLASS / event / "device/capabilities/key") if 0x100 <= k < 0x2f0 and k not in names)

    def part(axis):
        low, high = spans[axis]
        return max(0.0, min(1.0, (value[axis] - low) / (high - low)))

    def shape():
        middle = lambda group: [round(part(a) * 2 - 1, 3) for a in group]
        hat = middle(axes["hat"])
        keys = {names.get(k) or f"+{extra.index(k) + 1}" for k in down if k in names or k in extra}
        if hat:
            keys |= {n for n, on in (("left", hat[0] < -0.5), ("right", hat[0] > 0.5), ("up", hat[1] < -0.5), ("down", hat[1] > 0.5)) if on}
        return {"ok": True, "left": middle(axes["left"]), "right": middle(axes["right"]),
                "triggers": [round(part(a), 3) for a in axes["triggers"]], "down": sorted(keys)}

    last = shape()
    say(last)
    poller = select.poll()
    poller.register(fd, select.POLLIN)
    poller.register(1, select.POLLHUP | select.POLLERR)
    while True:
        if any(ready == 1 for ready, _ in poller.poll()):
            return last
        try:
            data = os.read(fd, EVENT.size * 64)
        except BlockingIOError:
            continue
        except OSError as gone:
            raise OSError("This controller is not there any more") from gone
        if not data:
            raise OSError("This controller is not there any more")
        for _, _, kind, code, number in EVENT.iter_unpack(data[:len(data) // EVENT.size * EVENT.size]):
            if kind == KEY:
                (down.add if number else down.discard)(code)
            elif kind == ABS and code in value:
                value[code] = number
        now = shape()
        if now != last:
            last = now
            say(last)
            time.sleep(1 / 30)


def rumble(event):
    fd = os.open(node(event), os.O_RDWR)
    for strong, weak in ((0xc000, 0), (0, 0xc000)):
        # struct ff_effect: rumble, new, no direction, no trigger, 250 ms
        effect = bytearray(struct.pack("HhHHHHH2xHH28x", 0x50, -1, 0, 0, 0, 250, 0, strong, weak))
        fcntl.ioctl(fd, 0x40304580, effect)
        number = struct.unpack_from("h", effect, 2)[0]
        os.write(fd, EVENT.pack(0, 0, FF, number, 1))
        time.sleep(0.3)
        fcntl.ioctl(fd, 0x40044581, number)
    return {"ok": True}


if __name__ == "__main__":
    try:
        said = {"follow": follow, "watch": watch, "rumble": rumble}[sys.argv[1]](*sys.argv[2:])
    except BrokenPipeError:
        os._exit(0)
    except PermissionError:
        said = {"ok": False, "error": "This account may not read the controller"}
    except (OSError, ValueError, KeyError, TypeError, IndexError) as error:
        said = {"ok": False, "error": str(error)}
    print(json.dumps(said))
