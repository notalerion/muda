#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# New: looked at bluez5.roles and monitor.bluez.rules of WirePlumber 0.5.21 (one for all devices, or silent here while the telephone still
# sends) and at bluez5-device.c of PipeWire 1.6.12, which plays every telephone that connects its music
"""The music of a telephone, which PipeWire plays here as soon as its Bluetooth profile is connected.

  telephone_sound.py play ADDRESS         connects it, for a telephone that is connected already
  telephone_sound.py silence ADDRESS,...  takes it away, so that the telephone plays by itself again; its calls and its link stay

JSON: { ok, error }. https://github.com/bluez/bluez/blob/5.88/doc/org.bluez.Device.rst
"""

import os
import sys
import time
from pathlib import Path

sys.path.insert(0, os.environ.get("MUDA_MODULES_ROOT") or str(Path(__file__).resolve().parents[3] / "modules"))
import hooks  # noqa: E402

DEVICE = "org.bluez.Device1"
TRANSPORT = "org.bluez.MediaTransport1"
MUSIC_OF_THE_TELEPHONE = "0000110a-0000-1000-8000-00805f9b34fb"
LOUDSPEAKER_HERE = "0000110b-0000-1000-8000-00805f9b34fb"
TRIES = 6
BETWEEN = 0.4


def call(path, *args, patience=5):
    return hooks.bus("call", "org.bluez", path, *args, options=("--system", "--auto-start=no"), within=patience)


def objects():
    return call("/", "org.freedesktop.DBus.ObjectManager", "GetManagedObjects")[0]


def path_of(address):
    return next((path for path, faces in objects().items()
                 if faces.get(DEVICE, {}).get("Address", {}).get("data") == address and faces[DEVICE]["Connected"]["data"]), None)


def sounding(addresses):
    found = objects()
    ways = [faces[TRANSPORT] for faces in found.values() if TRANSPORT in faces]
    paths = {way["Device"]["data"] for way in ways if way["UUID"]["data"].lower() == LOUDSPEAKER_HERE}
    return [path for path in paths if found.get(path, {}).get(DEVICE, {}).get("Address", {}).get("data") in addresses]


def play(address):
    path = path_of(address)
    if path and not sounding([address]):
        call(path, DEVICE, "ConnectProfile", "s", MUSIC_OF_THE_TELEPHONE, patience=30)


def silence(addresses):
    """BlueZ says yes and does nothing while the telephone is still connecting it: disconnect_profile(),
    https://github.com/bluez/bluez/blob/5.88/src/device.c"""
    wanted, problem = addresses.split(","), "It is still connected"
    for _ in range(TRIES):
        paths = sounding(wanted)
        if not paths:
            return
        for path in paths:
            try:
                call(path, DEVICE, "DisconnectProfile", "s", MUSIC_OF_THE_TELEPHONE)
            except OSError as error:
                problem = str(error)
        time.sleep(BETWEEN)
    if sounding(wanted):
        raise OSError(problem)


if __name__ == "__main__":
    hooks.serve({"play": play, "silence": silence})
