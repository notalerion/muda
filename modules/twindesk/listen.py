#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Stands in for TwinDesk while none of the computers paired with this one is near.

  listen.py FOLDER COMMAND...    says that this computer is here, as TwinDesk does, and becomes COMMAND when a paired one is
                                 heard, when another one has just started TwinDesk, or when somebody connects

Started by twindesk.py, which also takes it as a module."""
# New: looked at linux/discovery.js of TwinDesk, whose words it speaks, and at socket units of systemd, which cannot say "here I am"

import base64
import fcntl
import hashlib
import json
import os
import pathlib
import selectors
import socket
import struct
import sys
import time

TCP, UDP = 47800, 47801
VERSION = 1
SAY_EVERY = 4
GONE_AFTER = 12
MOST_STRANGERS = 256
PHONES = ("android", "ios")
SIOCGIFBRDADDR = 0x8919


def read(folder, name, default):
    try:
        value = json.loads((folder / name).read_text(encoding="utf-8"))
        return value if isinstance(value, type(default)) else default
    except (OSError, ValueError):
        return default


def paired(folder):
    """{id: what TwinDesk wrote down about it}. Only the ones this computer calls have an address, so they come last."""
    entries = [e for e in read(folder, "paired-mesh.json", []) + read(folder, "pairings.json", []) if isinstance(e, dict)]
    return {known: e for e in entries if isinstance(known := e.get("macId") or e.get("id"), str) and known}


def ports(folder):
    """The port for connections, and those where computers find each other: the usual one is always among them."""
    app = read(folder, "settings.json", {}).get("app") or {}
    tcp, udp = (p if isinstance(p, int) and 0 < p < 65536 else 0 for p in (app.get("tcpPort"), app.get("udpPort")))
    return tcp or TCP, sorted({UDP, udp or UDP})


def fingerprint(folder):
    body = (folder / "identity" / "cert.pem").read_text(encoding="ascii").split("-----")[2]
    return hashlib.sha256(base64.b64decode(body)).hexdigest()


def introduction(folder):
    """What TwinDesk says about this computer, or None before its first start. `rest` is ours, TwinDesk does not read it."""
    own = read(folder, "device.json", {}).get("id")
    try:
        return own and {"t": "beacon", "v": VERSION, "id": own, "name": socket.gethostname(), "port": ports(folder)[0],
                        "fp": fingerprint(folder), "os": "linux", "role": "host", "rest": 1}
    except (OSError, ValueError, IndexError):
        return None


def understood(packet):
    try:
        said = json.loads(packet)
    except (ValueError, RecursionError):
        return None
    return said if isinstance(said, dict) and said.get("v") == VERSION and isinstance(said.get("id"), str) else None


def is_address(text):
    """Never a name: that would be asked of a name server."""
    try:
        return isinstance(text, str) and bool(socket.inet_pton(socket.AF_INET, text))
    except (OSError, ValueError):
        return False


def ears(folder):
    """One socket for each port. TwinDesk shares them, so both hear what is said to everybody."""
    out = []
    for port in ports(folder)[1]:
        ear = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        ear.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        ear.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)
        ear.setblocking(False)
        ear.bind(("", port))
        out.append(ear)
    return out


def door(port):
    """Where TwinDesk takes connections, or None when another program has that port."""
    out = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    out.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    try:
        out.bind(("", port))
        out.listen(1)
        return out
    except OSError:
        out.close()
        return None


def everybody(ear):
    out = {"255.255.255.255"}
    for _, name in socket.if_nameindex():
        try:
            answer = fcntl.ioctl(ear, SIOCGIFBRDADDR, struct.pack("256s", name.encode()[:15]))
        except OSError:
            continue
        out.add(socket.inet_ntoa(answer[20:24]))
    return out - {"0.0.0.0"}


def say(ear, words, addresses, port):
    for address in addresses:
        try:
            ear.sendto(json.dumps(words).encode(), (address, port))
        except (OSError, UnicodeError):
            continue


def heard(ear):
    try:
        packet, sender = ear.recvfrom(4096)
    except OSError:
        return None, None
    return understood(packet), sender


def near(folder, seconds):
    """Whether a paired computer says something within that time, TwinDesk running beside us or not."""
    known, until = paired(folder).keys(), time.monotonic() + seconds
    with selectors.DefaultSelector() as events:
        for ear in ears(folder):
            events.register(ear, selectors.EVENT_READ)
        while (left := until - time.monotonic()) > 0:
            for key, _ in events.select(left):
                said, _ = heard(key.fileobj)
                if said and said["id"] in known:
                    return True
    return False


def compositor():
    """Ends when Hyprland does; None when that cannot be seen."""
    try:
        lock = pathlib.Path(os.environ["XDG_RUNTIME_DIR"], "hypr", os.environ["HYPRLAND_INSTANCE_SIGNATURE"], "hyprland.lock")
        return os.pidfd_open(int(lock.read_text().split()[0]))
    except (KeyError, OSError, ValueError, IndexError):
        return None


class Strangers:
    """Computers not paired with this one that run TwinDesk: one that has just started it may want to pair."""

    def __init__(self):
        self.last = {}

    def has_just_come(self, who):
        now = time.monotonic()
        self.last = {k: at for k, at in self.last.items() if now - at <= GONE_AFTER}
        new = who not in self.last
        if new and len(self.last) >= MOST_STRANGERS:
            return False
        self.last[who] = now
        return new


def wait(folder):
    """True when TwinDesk is needed, False when the session is over."""
    me = introduction(folder)
    others = {known: e for known, e in paired(folder).items() if e.get("os") not in PHONES}
    addresses = {e["address"] for e in others.values() if is_address(e.get("address"))}
    tcp, listening = ports(folder)[0], ears(folder)
    session, entrance = compositor(), door(tcp)
    strangers, began, next_word = Strangers(), time.monotonic(), 0.0
    with selectors.DefaultSelector() as events:
        for source in (*listening, session, entrance):
            if source is not None:
                events.register(source, selectors.EVENT_READ)
        while True:
            now = time.monotonic()
            if now >= next_word:
                for ear in listening:
                    port = ear.getsockname()[1]
                    say(ear, me, everybody(ear) | addresses, port)
                next_word = now + SAY_EVERY
            for key, _ in events.select(next_word - now):
                if key.fileobj is session:
                    return False
                if key.fileobj is entrance:
                    return True
                said, sender = heard(key.fileobj)
                if not said or said["id"] == me["id"]:
                    continue
                if said["id"] in others:
                    return True
                if said.get("t") == "probe":
                    say(key.fileobj, me, [sender[0]], sender[1])
                elif said.get("t") == "beacon" and not said.get("rest"):
                    if strangers.has_just_come(said["id"]) and now - began > GONE_AFTER:
                        return True


if __name__ == "__main__":
    try:
        needed = wait(pathlib.Path(sys.argv[1]))
    except OSError as e:
        print(f"cannot listen, so TwinDesk does it: {e}", file=sys.stderr)
        needed = True
    if needed:
        os.execv(sys.argv[2], sys.argv[2:])
