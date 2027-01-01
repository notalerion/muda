#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# New: looked at QV4L2CameraDevices of Qt, whose choice of devices this follows, and at phone.py
"""The cameras of this computer, without taking a picture.

  camera.py list [KEY]     { ok, key, cameras: [{ id, name }], denied }; { ok, same: true } when nothing changed since KEY
  camera.py covered ID     { ok, covered } now and at each change, for as long as it runs; ends at once when the camera
                           does not tell. True: its cover is shut or its key has switched it off

https://docs.kernel.org/userspace-api/media/v4l/ext-ctrls-camera.html (V4L2_CID_PRIVACY)
"""

import fcntl
import json
import os
import pathlib
import select
import struct
import sys

QUERYCAP, ENUM_FMT, G_CTRL = 0x80685600, 0xC0405602, 0xC008561B
SUBSCRIBE_EVENT, DQEVENT = 0x4020565A, 0x80885659
VIDEO_CAPTURE, META_CAPTURE, STREAMING = 0x1, 0x800000, 0x4000000
BUFFER_VIDEO_CAPTURE = 1
PRIVACY, EVENT_CTRL = 0x9A0910, 3


def say(**words):
    print(json.dumps(words), flush=True)


def opened(path):
    return os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_CLOEXEC)


def text(path):
    try:
        return path.read_text(errors="replace").strip()
    except OSError:
        return ""


def nodes():
    """[(id, name, format)]: a loopback has a format only while a phone or a program fills it"""
    found = pathlib.Path("/sys/class/video4linux").glob("video*")
    return [(f"/dev/{n.name}", text(n / "name"), text(n / "format")) for n in sorted(found, key=lambda n: (len(n.name), n.name))]


def takes_pictures(path):
    camera = opened(path)
    try:
        *_, everything, here, _, _, _ = struct.unpack("16s32s32s6I", fcntl.ioctl(camera, QUERYCAP, bytes(104)))
        if here & META_CAPTURE or not everything & VIDEO_CAPTURE or not everything & STREAMING:
            return False
        fcntl.ioctl(camera, ENUM_FMT, struct.pack("2I", 0, BUFFER_VIDEO_CAPTURE).ljust(64, b"\0"))
        return True
    except OSError:
        return False
    finally:
        os.close(camera)


def tell_qt(path):
    """Qt looks again only when something in /dev changes, and a phone that begins to send changes nothing there: a new time does.
    https://github.com/qt/qtbase/blob/v6.12.1/src/corelib/io/qfilesystemwatcher_inotify.cpp (IN_ATTRIB)"""
    try:
        os.utime(path)
    except OSError:
        return


def cameras(key=""):
    now = nodes()
    if key == json.dumps(now):
        return {"ok": True, "same": True}
    found, denied = [], False
    for path, name, _ in now:
        try:
            if takes_pictures(path):
                found.append({"id": path, "name": name or path})
        except PermissionError:
            denied = True
        except OSError:
            continue
    for camera in found:
        tell_qt(camera["id"])
    return {"ok": True, "key": json.dumps(now), "cameras": found, "denied": denied}


def is_covered(camera):
    return struct.unpack("Ii", fcntl.ioctl(camera, G_CTRL, struct.pack("Ii", PRIVACY, 0)))[1] != 0


def covered(path):
    camera = opened(path)
    try:
        say(ok=True, covered=is_covered(camera))
        fcntl.ioctl(camera, SUBSCRIBE_EVENT, struct.pack("8I", EVENT_CTRL, PRIVACY, *[0] * 6))
    except OSError:
        return
    changes = select.poll()
    changes.register(camera, select.POLLPRI)
    changes.register(sys.stdout.fileno(), 0)
    while all(what & select.POLLPRI for _, what in changes.poll()):
        fcntl.ioctl(camera, DQEVENT, bytes(136))
        say(ok=True, covered=is_covered(camera))


if __name__ == "__main__":
    try:
        if sys.argv[1] == "list":
            say(**cameras(*sys.argv[2:]))
        else:
            covered(sys.argv[2])
    except (OSError, IndexError, struct.error) as error:
        say(ok=False, error=str(error))
