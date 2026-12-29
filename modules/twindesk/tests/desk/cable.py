#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Writes down whom the programs of one computer want to reach outside its network.

One line per new name asked for ("name") or address tried ("address"). Every name gets an
address that is nobody's, so the attempt that follows shows up too."""
import socket
import struct
import sys
import threading
import time

names_only = "--names-only" in sys.argv
out = open(sys.argv[-1], "a", buffering=1)
start = time.monotonic()
seen = set()


def note(kind, what):
    if (kind, what) not in seen:
        seen.add((kind, what))
        out.write("%.1f %s %s\n" % (time.monotonic() - start, kind, what))


def names():
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    s.bind(("127.0.0.1", 53))
    while True:
        q, who = s.recvfrom(1500)
        at, labels = 12, []
        while q[at]:
            labels.append(q[at + 1:at + 1 + q[at]].decode("ascii", "replace"))
            at += 1 + q[at]
        kind = struct.unpack("!H", q[at + 1:at + 3])[0]
        note("name", ".".join(labels))
        good = kind == 1
        head = q[:2] + b"\x81\x80\0\1" + (b"\0\1" if good else b"\0\0") + b"\0\0\0\0" + q[12:at + 5]
        s.sendto(head + (b"\xc0\x0c\0\1\0\1\0\0\0\x05\0\4" + socket.inet_aton("198.51.100.7") if good else b""), who)


def addresses():
    s = socket.socket(socket.AF_PACKET, socket.SOCK_DGRAM, socket.htons(0x0800))
    while True:
        p, info = s.recvfrom(65535)
        to = socket.inet_ntoa(p[16:20])
        if to.startswith(("10.77.0.", "127.")):
            continue
        head = (p[0] & 15) * 4
        proto = {6: "tcp", 17: "udp"}.get(p[9], str(p[9]))
        port = struct.unpack("!H", p[head + 2:head + 4])[0] if p[9] in (6, 17) else 0
        note("address", "%s %s:%d" % (proto, to, port))


if not names_only:
    threading.Thread(target=addresses, daemon=True).start()
names()
