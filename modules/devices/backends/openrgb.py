# SPDX-License-Identifier: GPL-3.0-or-later
"""The server of OpenRGB, when the user runs it. Never started by us, and we never ask it to look for devices:
that search writes to the SMBus, which can harm some boards.

  { "openrgb": "127.0.0.1:6742", "device": "{path}", "effect": "static", "colors": "{hex} {hex2}", "zone": "{zone}" }

Protocol 1 of Documentation/OpenRGBSDK.md in the OpenRGB sources. "about" gives what a device has.
"""

import re
import socket
import struct

from . import Failed

COUNT, DATA, VERSION, NAME = 0, 1, 40, 50
LEDS, ZONE_LEDS, CUSTOM, MODE = 1050, 1051, 1100, 1101
KINDS = {1: "memory", 2: "graphics", 3: "cooler", 4: "strip", 5: "keyboard", 6: "mouse", 7: "mousemat", 8: "headset", 9: "headset", 10: "gamepad"}
PER_LED, OF_MODE = 1, 2  # colour modes


class Server:
    def __init__(self, way):
        host, _, port = str(way["openrgb"]).partition(":")
        if host not in ("127.0.0.1", "localhost"):
            raise Failed("OpenRGB is only used on this computer")
        try:
            self.line = socket.create_connection(("127.0.0.1", int(port or 6742)), timeout=0.5)
        except (OSError, ValueError):
            raise Failed("The server of OpenRGB does not run") from None
        self.line.settimeout(3)
        self.send(0, NAME, b"muda\0")

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.line.close()

    def send(self, device, what, data=b""):
        self.line.sendall(struct.pack("<4sIII", b"ORGB", device, what, len(data)) + data)

    def exactly(self, size):
        got = b""
        while len(got) < size:
            part = self.line.recv(size - len(got))
            if not part:
                raise Failed("OpenRGB ended the connection")
            got += part
        return got

    def ask(self, device, what, data=b""):
        self.send(device, what, data)
        while True:
            magic, _, kind, size = struct.unpack("<4sIII", self.exactly(16))
            if magic != b"ORGB" or size > 1 << 22:
                raise Failed("That is not OpenRGB")
            said = self.exactly(size)
            if kind == what:  # it may tell about a changed list in between
                return said

    def count(self):
        return struct.unpack("<I", self.ask(0, COUNT)[:4])[0]

    def device(self, index):
        return about(self.ask(index, DATA, struct.pack("<I", 1)))


class Reader:
    def __init__(self, data):
        self.data, self.at = data, 0

    def take(self, form):
        values = struct.unpack_from("<" + form, self.data, self.at)
        self.at += struct.calcsize("<" + form)
        return values[0] if len(values) == 1 else values

    def text(self):
        size = self.take("H")
        self.at += size
        return self.data[self.at - size:self.at].rstrip(b"\0").decode("utf-8", "replace")


def about(data):
    r = Reader(data)
    r.take("I")
    kind = r.take("i")
    name = r.text()
    for _ in range(5):  # maker, description, version, serial number, place: not kept
        r.text()
    modes = []
    count, _ = r.take("Hi")
    for index in range(count):
        start = r.at
        title = r.text()
        numbers = r.take("i8I")  # value, flags, speed from, to, colours from, to, speed, direction, colour mode
        colours_at = r.at - start
        colours = r.take("H")
        r.at += 4 * colours
        modes.append({"index": index, "name": title, "raw": data[start:r.at], "colors_at": colours_at,
                      "colors": colours, "color_mode": numbers[8]})
    zones = []
    for _ in range(r.take("H")):
        title = r.text()
        numbers = r.take("i3I")
        size, grid = r.take("H"), None
        if size >= 8:
            rows, columns = r.take("II")
            cells = struct.unpack_from(f"<{size // 4 - 2}I", data, r.at)
            r.at += size - 8
            grid = [cells[n * columns:(n + 1) * columns] for n in range(rows)]
        zones.append({"name": title, "leds": numbers[3], "grid": grid})
    names = []
    for _ in range(r.take("H")):
        names.append(r.text())
        r.take("I")
    return {"name": name, "kind": KINDS.get(kind, "light"), "modes": modes, "zones": zones, "names": names, "leds": r.take("H")}


def places(d):
    """Where each light is, 0 to 1: zones below each other, a grid as it is on the device"""
    out, row, first = {}, 0, 0
    rows = sum(len(z["grid"]) if z["grid"] else 1 for z in d["zones"] if z["leds"]) or 1
    for zone in d["zones"]:
        if not zone["leds"]:
            continue
        for line in zone["grid"] or [range(zone["leds"])]:
            for column, led in enumerate(line):
                if led < zone["leds"] and first + led < d["leds"]:
                    out[first + led] = [column / len(line), row / rows, 1 / len(line), 1 / rows]
            row += 1
        first += zone["leds"]
    return [{"id": str(n), "name": re.sub(r"^(Key|LED):? ", "", d["names"][n]) if n < len(d["names"]) else str(n + 1), "box": out.get(n, [0, 0, 0, 0])}
            for n in range(d["leds"])]


def colour(word):
    return bytes.fromhex(word[:6]) + b"\0"


def there(way):
    try:
        with Server(way):
            return True
    except Failed:
        return False


def find(way):
    try:
        with Server(way) as server:
            return [str(n) for n in range(server.count())]
    except (Failed, OSError):
        return []


def refused(way):
    return ""


def describe(way):
    """What device.json cannot know beforehand: name, kind, zones, effects"""
    with Server(way) as server:
        d = server.device(int(way["device"]))
    skip = ("direct", "custom", "static", "off")
    return {"name": d["name"], "kind": d["kind"], "places": places(d) if d["leds"] > 1 else [],
            "zones": [{"id": str(n), "name": z["name"], "value": n} for n, z in enumerate(d["zones"])] if len(d["zones"]) > 1 else [],
            "effects": {m["name"].lower(): {"name": m["name"], "colors": min(2, m["colors"]) if m["color_mode"] == OF_MODE else 0}
                        for m in d["modes"] if m["name"].lower() not in skip}}


def read(way):
    raise Failed("OpenRGB does not tell the colours that are shown")


def write(way):
    index = int(way["device"])
    colours = [colour(c) for c in str(way.get("colors", "")).split()] or [colour("000000")]
    try:
        with Server(way) as server:
            d = server.device(index)
            effect = str(way.get("effect", "static")).lower()
            if effect == "static":
                zone = str(way.get("zone", ""))
                server.send(index, CUSTOM)
                if zone.isdigit() and int(zone) < len(d["zones"]):
                    leds = d["zones"][int(zone)]["leds"]
                    body = struct.pack("<IH", int(zone), leds) + colours[0] * leds
                    server.send(index, ZONE_LEDS, struct.pack("<I", len(body) + 4) + body)
                else:
                    body = struct.pack("<H", d["leds"]) + colours[0] * d["leds"]
                    server.send(index, LEDS, struct.pack("<I", len(body) + 4) + body)
            else:
                mode = next((m for m in d["modes"] if m["name"].lower() == effect), None)
                if mode is None:
                    raise Failed(f"{d['name']} has no effect {effect}")
                raw = mode["raw"]
                if mode["color_mode"] == OF_MODE and mode["colors"]:
                    new = b"".join((colours * mode["colors"])[:mode["colors"]])
                    raw = raw[:mode["colors_at"] + 2] + new
                body = struct.pack("<i", mode["index"]) + raw
                server.send(index, MODE, struct.pack("<I", len(body) + 4) + body)
            # Its answer to this proves that it has read the rest
            server.count()
    except (OSError, struct.error) as problem:
        raise Failed(f"OpenRGB: {problem}") from None


class Frames:
    def __init__(self, way):
        self.index = int(way["device"])
        try:
            self.server = Server(way)
            self.server.send(self.index, CUSTOM)
        except OSError as problem:
            raise Failed(f"OpenRGB: {problem}") from None

    def send(self, colours):
        body = struct.pack("<H", len(colours)) + b"".join(bytes(c) + b"\0" for c in colours)
        try:
            self.server.send(self.index, LEDS, struct.pack("<I", len(body) + 4) + body)
        except OSError as problem:
            raise Failed(f"OpenRGB: {problem}") from None

    def close(self):
        self.server.line.close()


def frames(way):
    return Frames(way)
