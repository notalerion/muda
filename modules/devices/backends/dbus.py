# SPDX-License-Identifier: GPL-3.0-or-later
"""A service on D-Bus, the bus of the system or of the session.

  { "dbus": "system", "service": "org.x", "path": "/org/x", "interface": "org.x.Y", "property": "Mode", "args": ["s", "{mode}"] }
  { "dbus": "session", ..., "method": "setStatic", "args": ["yyy", "{r}", "{g}", "{b}"] }

Pictures one after the other, for a method that takes the raw reports of a keyboard (aay):
  { "dbus": ..., "method": "Raw", "first": [bytes once], "head": [bytes], "map": [place for each light on the wire], "size": 64 }

A path may end in /* : each object right below it. Nothing is started for it, and no password is asked.
"""

import json
import subprocess

from . import Failed


def bus(way, *args):
    try:
        done = subprocess.run(["busctl", "--user" if way["dbus"] == "session" else "--system", "--json=short", "--timeout=4", "--auto-start=no",
                               "--allow-interactive-authorization=no", *args], capture_output=True, text=True, timeout=8)
    except (OSError, subprocess.TimeoutExpired) as problem:
        raise Failed(f"D-Bus does not answer: {problem}") from None
    if done.returncode:
        raise Failed(done.stderr.strip() or "D-Bus refused it")
    return done.stdout


def there(way):
    try:
        return "true" in bus(way, "call", "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "NameHasOwner", "s", way["service"])
    except Failed:
        return False


def find(way):
    if not there(way):
        return []
    path = way.get("path", "/")
    if not path.endswith("/*"):
        return [path]
    try:
        # --list is plain text whatever the format asked for
        every = subprocess.run(["busctl", "--user" if way["dbus"] == "session" else "--system", "--auto-start=no", "--timeout=4", "tree", "--list", way["service"]],
                               capture_output=True, text=True, timeout=8).stdout.split()
    except (OSError, subprocess.TimeoutExpired):
        return []
    return [p for p in every if p.startswith(path[:-1]) and "/" not in p[len(path) - 1:]]


def refused(way):
    return ""


def place(way):
    """service, path, interface; of several objects the first"""
    path = way["path"]
    if path.endswith("/*"):
        every = find(way)
        if not every:
            raise Failed(f"{way['service']} has nothing at {path}")
        path = every[0]
    return [way["service"], path, way["interface"]]


def plain(value):
    while isinstance(value, list) and len(value) == 1:
        value = value[0]
    return value if isinstance(value, str) else json.dumps(value)


def read(way):
    where = place(way)
    if "property" in way:
        said = bus(way, "get-property", *where, way["property"])
    else:
        said = bus(way, "call", *where, way["method"], *map(str, way.get("args", [])))
    return plain(json.loads(said)["data"]) if said.strip() else ""


def write(way):
    where = place(way)
    args = list(map(str, way.get("args", [])))
    if "property" in way:
        bus(way, "set-property", *where, way["property"], *args)
    else:
        bus(way, "call", *where, way["method"], *args)


class Frames:
    """Keeps one connection: a program for every picture would cost too much"""

    def __init__(self, way):
        try:
            import gi
            gi.require_version("Gio", "2.0")
            from gi.repository import Gio, GLib
        except (ImportError, ValueError):
            raise Failed("Drawn effects need the package python-gobject") from None
        self.way, self.where, self.glib, self.none = way, place(way), GLib, Gio.DBusCallFlags.NO_AUTO_START
        try:
            self.line = Gio.bus_get_sync(Gio.BusType.SESSION if way["dbus"] == "session" else Gio.BusType.SYSTEM, None)
        except GLib.Error as problem:
            raise Failed(problem.message) from None
        self.started = False

    def report(self, data):
        return bytes(data).ljust(int(self.way.get("size", 64)), b"\0")

    def send(self, colours):
        lights = [v for at in self.way["map"] for v in colours[min(at, len(colours) - 1)]]
        reports = [] if self.started or not self.way.get("first") else [self.report(self.way["first"])]
        reports.append(self.report([*self.way.get("head", []), *lights]))
        service, path, interface = self.where
        try:
            self.line.call_sync(service, path, interface, self.way["method"], self.glib.Variant("(aay)", ([list(r) for r in reports],)),
                                None, self.none, 2000, None)
        except self.glib.Error as problem:
            raise Failed(problem.message) from None
        self.started = True

    def close(self):
        pass  # the connection is shared by the whole program


def frames(way):
    return Frames(way)
