#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Phones, through kdeconnectd (KDE Connect) on D-Bus. Never starts it by itself: only `start` does.

  phone.py start | stop
  phone.py pair|refuse|unpair|ring|clipboard ID
  phone.py accept ID KEY             only while it asks with this key
  phone.py share ID PATH|LINK...     phone.py text ID            (the text on stdin)
  phone.py reply ID NOTE             (the answer on stdin)       phone.py dismiss ID NOTE
  phone.py media ID play|next|previous
  phone.py files ID                  { ok, places: [{ name, path }] }: opens the storage of the phone
  phone.py allow ID PLUGIN on|off    one of ALLOWED
  phone.py name NAME                 how phones see this computer
  phone.py search                    look for devices again
  phone.py open-wall                 lets phones through firewalld or ufw; the system asks for the password
  phone.py webcam                    the camera of a phone on USB as a webcam, until this is stopped
  phone.py qr                        { ok, rows of 0 and 1 }: where the phone finds the app
  phone.py bluetooth                 { ok, devices: [{ id, name, icon }] }: paired ones that take files
  phone.py bluetooth-send ID PATH... progress as JSON lines

An error is a word that the service translates: missing:PROGRAM, off, gone, or the text of the system.
"""

import contextlib
import functools
import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

NAME, ROOT, DAEMON = "org.kde.kdeconnect", "/modules/kdeconnect", "org.kde.kdeconnect.daemon"
DEVICE = "org.kde.kdeconnect.device"
PROPS = "org.freedesktop.DBus.Properties"
# What a phone may be allowed, and whether it is from the first moment: plugins/muda-core/src/phones.rs, which watches them
ALLOWED = json.loads((Path(__file__).resolve().parents[2] / "plugins/muda-core/allowed.json").read_text())
APP = "https://kdeconnect.kde.org/download.html"


class Problem(Exception):
    pass


try:
    import gi

    gi.require_version("Gio", "2.0")
    from gi.repository import Gio, GLib
except (ImportError, ValueError):
    print(json.dumps({"ok": False, "error": "missing:python-gobject"}))
    sys.exit(1)


def say(**what):
    print(json.dumps(what, ensure_ascii=False), flush=True)


class Bus:
    def __init__(self, kind=Gio.BusType.SESSION):
        self.bus = Gio.bus_get_sync(kind)

    def call(self, path, interface, method, args=None, name=NAME, wait=4000, start=False):
        flags = Gio.DBusCallFlags.NONE if start else Gio.DBusCallFlags.NO_AUTO_START
        try:
            return self.bus.call_sync(name, path, interface, method, args, None, flags, wait, None).unpack()
        except GLib.Error as e:
            kind = Gio.dbus_error_get_remote_error(e) or ""
            if kind.endswith(("ServiceUnknown", "NameHasNoOwner")):
                raise Problem("off") from e
            if kind.endswith(("UnknownObject", "UnknownMethod", "UnknownInterface")):
                raise Problem("gone") from e
            Gio.dbus_error_strip_remote_error(e)
            raise Problem(e.message) from e

    def all(self, path, interface):
        """The properties of one part of a phone; {} when it does not have it."""
        try:
            return self.call(path, PROPS, "GetAll", GLib.Variant("(s)", (interface,)))[0]
        except Problem:
            return {}

    def running(self, name=NAME):
        return self.call("/org/freedesktop/DBus", "org.freedesktop.DBus", "NameHasOwner", GLib.Variant("(s)", (name,)), "org.freedesktop.DBus")[0]

    def await_name(self, name):
        loop = GLib.MainLoop()
        watch = Gio.bus_watch_name_on_connection(self.bus, name, Gio.BusNameWatcherFlags.NONE, lambda *_: loop.quit(), None)
        GLib.timeout_add_seconds(5, loop.quit)
        loop.run()
        Gio.bus_unwatch_name(watch)


def device_path(who, part=""):
    if not re.fullmatch(r"[A-Za-z0-9_-]{1,64}", who):
        raise Problem("gone")
    return f"{ROOT}/devices/{who.replace('-', '_')}" + (f"/{part}" if part else "")


def installed():
    return bool(shutil.which("kdeconnectd") or os.path.exists("/usr/lib/kdeconnectd"))


@functools.cache
def wall():
    """The firewall of the system that runs, if it is not Muda's own; "" when there is none."""
    for unit in ("firewalld", "ufw"):
        if subprocess.run(["systemctl", "is-active", "--quiet", unit], check=False).returncode == 0:
            return unit
    return ""


def open_wall():
    """KDE Connect's ports, in the zone of the network in use; now and after a restart."""
    if wall() == "firewalld":
        route = subprocess.run(["ip", "-j", "route", "show", "default"], capture_output=True, text=True, check=False).stdout
        card = (json.loads(route or "[]") or [{}])[0].get("dev", "")
        zone = subprocess.run(["firewall-cmd", f"--get-zone-of-interface={card}"], capture_output=True, text=True, check=False).stdout.strip() if card else ""
        if not re.fullmatch(r"[A-Za-z0-9_-]+", zone):
            zone = subprocess.run(["firewall-cmd", "--get-default-zone"], capture_output=True, text=True, check=False).stdout.strip()
        if not re.fullmatch(r"[A-Za-z0-9_-]+", zone):
            raise Problem("wall")
        line = 'firewall-cmd --zone="$1" --add-service=kdeconnect && firewall-cmd --permanent --zone="$1" --add-service=kdeconnect'
    elif wall() == "ufw":
        zone, line = "", "ufw allow 1714:1764/udp && ufw allow 1714:1764/tcp"
    else:
        return
    if subprocess.run(["pkexec", "/bin/sh", "-c", line, "sh", zone], stdin=subprocess.DEVNULL, capture_output=True, check=False).returncode:
        raise Problem("wall")


def stop_daemon():
    subprocess.run(["pkill", "-u", str(os.getuid()), "-x", "kdeconnectd"], check=False)


def has_paired(bus=None):
    if bus and bus.running():
        with contextlib.suppress(Problem):
            return bool(bus.call(ROOT, DAEMON, "devices", GLib.Variant("(bb)", (False, True)))[0])
    base = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "kdeconnect"
    trusted = base / "trusted_devices"
    if trusted.is_file():
        if any(s != "General" for s in re.findall(r"^\[([^\]]+)\]", trusted.read_text(errors="ignore"), re.M)):
            return True
    return any(p.is_dir() and (p / "config").is_file() for p in base.glob("*"))


def start(bus):
    if not installed():
        raise Problem("missing:kdeconnect")
    if not bus.running():
        program = shutil.which("kdeconnectd") or "/usr/lib/kdeconnectd"
        subprocess.Popen([program], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        bus.await_name(NAME)
        if not bus.running():
            raise Problem("off")


def files(bus, who):
    if not shutil.which("sshfs"):
        raise Problem("missing:sshfs")
    path, interface = device_path(who, "sftp"), f"{DEVICE}.sftp"
    if not bus.call(path, interface, "mountAndWait", wait=30000)[0]:
        raise Problem(bus.call(path, interface, "getMountError")[0] or "gone")
    places = bus.call(path, interface, "getDirectories")[0]
    return {"places": [{"name": str(n), "path": p} for p, n in places.items()] or [{"name": "", "path": bus.call(path, interface, "mountPoint")[0]}]}


def webcam():
    for program in ("scrcpy", "adb"):
        if not shutil.which(program):
            raise Problem(f"missing:{program}")
    cards = sorted(Path("/sys/devices/virtual/video4linux").glob("video*")) if Path("/sys/devices/virtual/video4linux").is_dir() else []
    if not cards:
        raise Problem("loopback")
    listed = subprocess.run(["adb", "devices"], capture_output=True, text=True, timeout=20).stdout
    if not re.search(r"\tdevice$", listed, re.M):
        raise Problem("usb")
    say(ok=True, webcam=(cards[0] / "name").read_text().strip())
    os.execvp("setpriv", ["setpriv", "--pdeathsig", "TERM", "scrcpy", "--video-source=camera", "--camera-facing=back", "--no-audio", "--no-window", f"--v4l2-sink=/dev/{cards[0].name}"])


def qr():
    if not shutil.which("qrencode"):
        raise Problem("missing:qrencode")
    r = subprocess.run(["qrencode", "-t", "ASCII", "-m", "2", "-o", "-"], input=APP, capture_output=True, text=True, timeout=5)
    return {"rows": ["".join("1" if c == "#" else "0" for c in line[::2]) for line in r.stdout.splitlines()]}


# ---- Without a network: Bluetooth, by the obexd of BlueZ ----

OPP = "00001105-0000-1000-8000-00805f9b34fb"
OBEX = "org.bluez.obex"
OBEXD = "/usr/lib/bluetooth/obexd"
PUSH_ONLY = [OBEXD, "--nodetach", "--plugin=bluetooth,opp,filesystem"]


@contextlib.contextmanager
def obexd(bus):
    """The one that runs, else one for this sending: that of the system would stay and offer OBEX FTP without a question."""
    if bus.running(OBEX):
        yield
        return
    child = subprocess.Popen(["setpriv", "--pdeathsig", "TERM", *PUSH_ONLY], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        bus.await_name(OBEX)
        yield
    finally:
        child.terminate()
        child.wait()


def bluetooth():
    if not os.path.exists(OBEXD):
        raise Problem("missing:bluez-obex")
    objects = Bus(Gio.BusType.SYSTEM).call("/", "org.freedesktop.DBus.ObjectManager", "GetManagedObjects", name="org.bluez")[0]
    found = [o["org.bluez.Device1"] for o in objects.values() if "org.bluez.Device1" in o]
    return {"devices": [{"id": d["Address"], "name": d.get("Alias", d["Address"]), "icon": d.get("Icon", "")} for d in found if d.get("Paired") and OPP in d.get("UUIDs", [])]}


def bluetooth_send(bus, who, paths):
    if not re.fullmatch(r"([0-9A-F]{2}:){5}[0-9A-F]{2}", who):
        raise Problem("gone")
    with obexd(bus):
        session = bus.call("/org/bluez/obex", f"{OBEX}.Client1", "CreateSession", GLib.Variant("(sa{sv})", (who, {"Target": GLib.Variant("s", "opp")})), OBEX, 40000)[0]
        try:
            for n, path in enumerate(paths):
                size = max(1, os.path.getsize(path))
                transfer = bus.call(session, f"{OBEX}.ObjectPush1", "SendFile", GLib.Variant("(s)", (os.path.abspath(path),)), OBEX, 40000)[0]
                while True:
                    try:
                        p = bus.call(transfer, PROPS, "GetAll", GLib.Variant("(s)", (f"{OBEX}.Transfer1",)), OBEX)[0]
                    except Problem:
                        break  # obexd forgets a transfer that has ended
                    if p.get("Status") == "error":
                        raise Problem("refused")
                    if p.get("Status") == "complete":
                        break
                    say(ok=True, part=(n + p.get("Transferred", 0) / size) / len(paths))
                    time.sleep(0.5)  # obexd has no list of what is left; only while a file is on its way
        finally:
            try:
                bus.call("/org/bluez/obex", f"{OBEX}.Client1", "RemoveSession", GLib.Variant("(o)", (session,)), OBEX)
            except Problem:
                pass


def do(verb, rest):
    bus = Bus()
    text = lambda: sys.stdin.read(100000)
    one = lambda kind, value: GLib.Variant(f"({kind})", (value,))
    if verb == "start":
        if "--if-paired" in rest and not has_paired(bus):
            stop_daemon()
            return {"paired": False}
        start(bus)
        return {"paired": has_paired(bus)}
    elif verb == "rest":
        paired = has_paired(bus)
        if not paired:
            stop_daemon()
        return {"paired": paired}
    elif verb == "stop":
        stop_daemon()
    elif verb == "name" and rest:
        bus.call(ROOT, DAEMON, "setAnnouncedName", one("s", rest[0][:32]))
    elif verb == "search":
        bus.call(ROOT, DAEMON, "forceOnNetworkChange")
    elif verb == "accept" and len(rest) == 2:
        asks = bus.all(device_path(rest[0]), DEVICE)
        if int(asks.get("pairState", 0)) != 2 or str(asks.get("verificationKey", "")) != rest[1]:
            raise Problem("gone")
        bus.call(device_path(rest[0]), DEVICE, "acceptPairing")
    elif verb in ("pair", "refuse", "unpair") and rest:
        bus.call(device_path(rest[0]), DEVICE, {"pair": "requestPairing", "refuse": "cancelPairing", "unpair": "unpair"}[verb])
    elif verb == "ring" and rest:
        bus.call(device_path(rest[0], "findmyphone"), f"{DEVICE}.findmyphone", "ring")
    elif verb == "clipboard" and rest:
        bus.call(device_path(rest[0], "clipboard"), f"{DEVICE}.clipboard", "sendClipboard")
    elif verb == "share" and len(rest) > 1:
        urls = [p if re.match(r"(https?|file)://", p) else Path(os.path.abspath(p)).as_uri() for p in rest[1:]]
        bus.call(device_path(rest[0], "share"), f"{DEVICE}.share", "shareUrls", one("as", urls))
    elif verb == "text" and rest:
        bus.call(device_path(rest[0], "share"), f"{DEVICE}.share", "shareText", one("s", text()))
    elif verb in ("reply", "dismiss") and len(rest) == 2 and re.fullmatch(r"\w{1,64}", rest[1]):
        bus.call(device_path(rest[0], f"notifications/{rest[1]}"), f"{DEVICE}.notifications.notification",
                 *(("sendReply", one("s", text())) if verb == "reply" else ("dismiss",)))
    elif verb == "media" and len(rest) == 2 and rest[1] in ("play", "next", "previous"):
        bus.call(device_path(rest[0], "mprisremote"), f"{DEVICE}.mprisremote", "sendAction", one("s", {"play": "PlayPause", "next": "Next", "previous": "Previous"}[rest[1]]))
    elif verb == "files" and rest:
        return files(bus, rest[0])
    elif verb == "allow" and len(rest) == 3 and rest[1] in ALLOWED:
        bus.call(device_path(rest[0]), DEVICE, "setPluginEnabled", GLib.Variant("(sb)", (f"kdeconnect_{rest[1]}", rest[2] == "on")))
    elif verb == "open-wall":
        open_wall()
    elif verb == "webcam":
        webcam()
    elif verb == "qr":
        return qr()
    elif verb == "bluetooth":
        return bluetooth()
    elif verb == "bluetooth-send" and len(rest) > 1:
        bluetooth_send(bus, rest[0], rest[1:])
    else:
        raise Problem("usage")
    return None


if __name__ == "__main__":
    try:
        said = do(sys.argv[1] if len(sys.argv) > 1 else "", sys.argv[2:]) or {}
        say(ok=True, **said)
    except Problem as e:
        say(ok=False, error=str(e))
        sys.exit(1)
    except (OSError, subprocess.SubprocessError, GLib.Error, KeyError, ValueError) as e:
        say(ok=False, error=str(e))
        sys.exit(1)
