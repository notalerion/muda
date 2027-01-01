#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Phones, through kdeconnectd (KDE Connect) on D-Bus. Never starts it by itself: only `start` does.

  phone.py watch                     the state as one JSON line, again after every change; and what has arrived:
                                     { came: { name, files, path, folder } }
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
# Of all plug-ins, those that mean something to a person; True: on after pairing. The rest let the phone act on
# this computer or read more than was asked for, so they wait for the user
ALLOWED = {"battery": True, "connectivity_report": True, "notifications": True, "share": True, "clipboard": True, "findmyphone": True,
           "mprisremote": True, "sftp": True, "mpriscontrol": True, "telephony": True, "sendnotifications": False, "mousepad": False,
           "presenter": False, "runcommand": False, "systemvolume": False, "lockdevice": False, "sms": False, "contacts": False,
           "findthisdevice": False, "pausemusic": False, "screensaver_inhibit": False, "virtualmonitor": False}
APP = "https://kdeconnect.kde.org/download.html"
ASKED_AGAIN = 10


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


def note(bus, who, key):
    p = bus.all(device_path(who, f"notifications/{key}"), f"{DEVICE}.notifications.notification")
    icon = str(p.get("iconPath") or "")
    return {"id": key, "app": str(p.get("appName") or ""), "title": str(p.get("title") or ""), "text": str(p.get("text") or p.get("ticker") or "")[:2000],
            "icon": icon if icon.startswith("/") and os.path.isfile(icon) else "", "answers": bool(p.get("replyId")), "closes": bool(p.get("dismissable")), "silent": bool(p.get("silent"))}


def device(bus, who):
    path = device_path(who)
    p = bus.all(path, DEVICE)
    if not p:
        return None
    state = int(p.get("pairState", 0))
    d = {"id": who, "name": str(p.get("name", "")), "type": str(p.get("type", "phone")), "here": bool(p.get("isReachable")),
         "paired": state == 3, "asks": state == 2, "waits": state == 1, "key": str(p.get("verificationKey", "")) if state in (1, 2) else "",
         "allowed": {}, "notes": [], "battery": None, "signal": None, "media": None}
    if not d["paired"]:
        return d
    known = p.get("supportedPlugins", [])
    for plugin in ALLOWED:
        if f"kdeconnect_{plugin}" in known:
            d["allowed"][plugin] = bus.call(path, DEVICE, "isPluginEnabled", GLib.Variant("(s)", (f"kdeconnect_{plugin}",)))[0]
    if not d["here"]:
        return d
    has = lambda plugin: d["allowed"].get(plugin, False)
    if has("battery"):
        b = bus.all(f"{path}/battery", f"{DEVICE}.battery")
        if b.get("charge", -1) >= 0:
            d["battery"] = {"level": int(b["charge"]), "charging": bool(b.get("isCharging"))}
    if has("connectivity_report"):
        c = bus.all(f"{path}/connectivity_report", f"{DEVICE}.connectivity_report")
        if c.get("cellularNetworkStrength", -1) >= 0 and c.get("cellularNetworkType"):
            d["signal"] = {"type": str(c["cellularNetworkType"]), "bars": int(c["cellularNetworkStrength"])}
    if has("notifications"):
        try:
            keys = bus.call(f"{path}/notifications", f"{DEVICE}.notifications", "activeNotifications")[0]
            d["notes"] = [n for n in (note(bus, who, k) for k in keys[:60]) if n["title"] or n["text"]]
        except Problem:
            pass
    if has("mprisremote"):
        m = bus.all(f"{path}/mprisremote", f"{DEVICE}.mprisremote")
        if m.get("title"):
            art = str(m.get("localAlbumArtUrl") or "")
            d["media"] = {"title": str(m["title"]), "artist": str(m.get("artist") or ""), "player": str(m.get("player") or ""), "playing": bool(m.get("isPlaying")), "art": art if art.startswith("file://") else ""}
    return d


def installed():
    return bool(shutil.which("kdeconnectd") or os.path.exists("/usr/lib/kdeconnectd"))


def lacks():
    return [p for p in ("sshfs", "scrcpy", "qrencode") if not shutil.which(p)]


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


def state(bus):
    on = bus.running()
    s = {"ok": True, "installed": installed(), "running": on, "name": "", "devices": [], "lacks": lacks(), "wall": wall()}
    if on:
        try:
            s["name"] = bus.call(ROOT, DAEMON, "announcedName")[0]
            ids = bus.call(ROOT, DAEMON, "devices", GLib.Variant("(bb)", (False, False)))[0]
            found = [d for d in (device(bus, i) for i in ids) if d]
            s["devices"] = sorted((d for d in found if d["paired"] or d["here"]), key=lambda d: (not d["paired"], not d["here"], d["name"].lower()))
        except Problem as e:
            s["running"] = str(e) != "off" and s["running"]
    return s


def arrival(address):
    """The path of a file that has just been written; "" for a link. The other side can send any address as a link,
    also one of a file that has been here for long."""
    if not address.startswith("file:///"):
        return ""
    try:
        path = GLib.filename_from_uri(address)[0]
        return path if os.path.isfile(path) and abs(time.time() - os.stat(path).st_ctime) < 60 else ""
    except (OSError, GLib.Error):
        return ""


def paired_ids(bus):
    """None when nobody answers: a slow answer must not make every phone look new"""
    try:
        return set(bus.call(ROOT, DAEMON, "devices", GLib.Variant("(bb)", (False, True)))[0])
    except Problem:
        return None


def careful(bus, who):
    """A phone that was paired just now: what lets it act on this computer is off until the user wants it. False when not all of it is off"""
    done = True
    for plugin, on in ALLOWED.items():
        if not on:
            try:
                bus.call(device_path(who), DEVICE, "setPluginEnabled", GLib.Variant("(sb)", (f"kdeconnect_{plugin}", False)))
            except Problem:
                done = False  # the others are switched off all the same
    return done


def watch(bus):
    last, waiting, paired, unsure = None, 0, None, 0

    def tell():
        nonlocal last, waiting, paired, unsure
        waiting = 0
        here = paired_ids(bus)
        open_still = set()
        if here is not None:
            open_still = {who for who in here - (here if paired is None else paired) if not careful(bus, who)}
            paired = here - open_still
        now = state(bus)
        unsure = unsure + 1 if now["running"] and (here is None or open_still) else 0
        if 0 < unsure <= ASKED_AGAIN and not waiting:
            waiting = GLib.timeout_add_seconds(2, tell)
        if now != last:
            last = now
            say(**now)
        return GLib.SOURCE_REMOVE

    def changed(*_):
        nonlocal waiting
        if not waiting:
            waiting = GLib.timeout_add(200, tell)

    came, closing = {}, {}

    def arrived(_bus, _sender, path, _interface, _signal, args):
        found = arrival(args.unpack()[0])
        if not found:
            return
        came.setdefault(path, []).append(found)
        if path in closing:
            GLib.source_remove(closing.pop(path))
        closing[path] = GLib.timeout_add(1000, told, path)

    def told(path):
        closing.pop(path)
        files = came.pop(path)
        name = bus.all(path.removesuffix("/share"), DEVICE).get("name", "")
        say(came={"name": str(name), "files": len(files), "path": files[0], "folder": os.path.dirname(files[0])})
        return GLib.SOURCE_REMOVE

    bus.bus.signal_subscribe(NAME, None, None, None, None, Gio.DBusSignalFlags.NONE, changed)
    bus.bus.signal_subscribe(NAME, f"{DEVICE}.share", "shareReceived", None, None, Gio.DBusSignalFlags.NONE, arrived)
    Gio.bus_watch_name_on_connection(bus.bus, NAME, Gio.BusNameWatcherFlags.NONE, changed, changed)
    tell()
    loop = GLib.MainLoop()
    # The shell has gone
    GLib.io_add_watch(sys.stdin.fileno(), GLib.PRIORITY_DEFAULT, GLib.IOCondition.HUP | GLib.IOCondition.ERR, lambda *_: bool(loop.quit()))
    loop.run()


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
    if verb == "watch":
        return watch(bus)
    if verb == "start":
        start(bus)
    elif verb == "stop":
        subprocess.run(["pkill", "-u", str(os.getuid()), "-x", "kdeconnectd"], check=False)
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
        if sys.argv[1] != "watch":
            say(ok=True, **said)
    except Problem as e:
        say(ok=False, error=str(e))
        sys.exit(1)
    except (OSError, subprocess.SubprocessError, GLib.Error, KeyError, ValueError) as e:
        say(ok=False, error=str(e))
        sys.exit(1)
