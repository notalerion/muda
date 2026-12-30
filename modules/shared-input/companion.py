#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Single event-driven companion process for the optional muda shared-input module.

Replaces the separate clipboard-sync, revive, announce and guard daemons with one
selectors-based process (PartOf=lan-mouse.service):

  companion.py run [--config PATH] [--dry-run]   start the event-driven companion daemon
  companion.py status [--config PATH]            print one JSON line with companion and guard status
  companion.py reset [--config PATH]             leave the Hyprland sharedinput submap (ExecStopPost / emergency)

Design and security properties:
  - Python standard library and python-cryptography only.
  - Blocks in selectors.select(None) when idle; while offline with clipboard enabled, wakes only
    for exponential reconnect backoff (doubling up to 300 s).
  - Binds the clipboard UDP socket and starts wl-paste --watch ONLY when enabled = true,
    clipboard = true, and confirmed peers are configured. When all peer IPv4 addresses are
    loopback (127.0.0.0/8), binds 127.0.0.1 instead of 0.0.0.0.
  - Preserves the X25519 + ECDSA-P256 (lan-mouse.pem) + HKDF-SHA256 + ChaCha20-Poly1305
    selective-ack clipboard protocol, 4096-packet anti-replay window, 10 MiB cap, MIME allowlist,
    and Echo loop guard.
  - Refuses incoming clipboard data when effective role is "give".
  - Never sends password-manager clipboard entries.
  - Shares one journalctl follow stream between portal revive and the held-key / submap guard.
  - Supervises optional mDNS announce (avahi-publish) via SIGCHLD without polling timers,
    publishing a neutral fingerprint-derived label rather than any machine hostname.
"""

import array
import ctypes
import errno
import fcntl
import glob
import hashlib
import ipaddress
import json
import os
import re
import secrets
import selectors
import shlex
import shutil
import signal
import socket
import stat
import struct
import subprocess
import sys
import time
import urllib.parse

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import shared_input  # noqa: E402

EARLY_SIGNALS = {
    signal.SIGHUP: "reload_requested",
    signal.SIGUSR1: "wake_requested",
    signal.SIGUSR2: "reset_requested",
}
EARLY_PENDING = set()


def _catch_early_signals():
    for sig in EARLY_SIGNALS:
        signal.signal(sig, lambda n, _f: EARLY_PENDING.add(n))


if __name__ == "__main__" and "run" in sys.argv[1:4]:
    _catch_early_signals()

try:
    from cryptography import x509
    from cryptography.exceptions import UnsupportedAlgorithm
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import ec
    from cryptography.hazmat.primitives.asymmetric.x25519 import X25519PrivateKey, X25519PublicKey
    from cryptography.hazmat.primitives.ciphers.aead import ChaCha20Poly1305
    from cryptography.hazmat.primitives.kdf.hkdf import HKDF

    HAVE_CRYPTO = True
except ImportError:
    UnsupportedAlgorithm = Exception
    HAVE_CRYPTO = False

# Clipboard wire protocol constants (compatible with upstream clipsync1)
MAX_BYTES = 10 * 1024 * 1024
CHUNK = 1100
WINDOW = 128
RTO = 0.35
STALL = 20.0
PING_EVERY = 20.0
DEAD_AFTER = 70.0
PROBE_INITIAL = float(os.environ.get("SHARED_INPUT_PROBE_INITIAL") or 2.0)
PROBE_MAX = float(os.environ.get("SHARED_INPUT_PROBE_MAX") or 300.0)
PROBE, M1, M2, M3, DATA = 1, 2, 3, 4, 0x10
F_PING, F_DATA, F_ACK = 0, 1, 2

SENSITIVE_TYPES = ("x-kde-passwordmanagerhint", "x-kde-passwordmanager", "sensitive")
ALLOWED_IMAGE_MIMES = ("image/png", "image/jpeg", "image/bmp", "image/gif", "image/webp")
ALLOWED_RAW_TEXT_MIMES = ("UTF8_STRING", "STRING", "TEXT")
FILE_MIME = "application/x-muda-file-v1"
DEFAULT_FILE_MAX_BYTES = 25 * 1024 * 1024
MAX_FILES_PER_COPY = 20
MAX_WIRE_BYTES = 100 * 1024 * 1024

# Shared journal stream for portal revive and held-key / submap guard
PORTAL_UNIT = "xdg-desktop-portal-hyprland.service"
DEFAULT_JOURNAL_CMD = [
    "journalctl",
    "--user",
    "-u",
    shared_input.LAN_UNIT,
    "-u",
    PORTAL_UNIT,
    "-f",
    "-n0",
    "-o",
    "cat",
]

# Revive constants
EXIT_RE = re.compile(r"\binput (capture|emulation) exited\b")
PORTAL_INIT_RE = re.compile(r"\[input-capture\] init successful|\bStarted Portal service \(Hyprland implementation\)")
EMULATION_BACKEND_RE = re.compile(r"\busing emulation backend:\s*([A-Za-z0-9_-]+)", re.IGNORECASE)
X11_TARGET_RE = re.compile(r"\binput_emulation::x11\b", re.IGNORECASE)
LAN_MOUSE_LIFECYCLE_RE = re.compile(r"\b(?:Starting|Started|Stopping|Stopped)\s+lan-mouse\b", re.IGNORECASE)
REASON_X11_ON_WAYLAND = "x11 emulation backend selected in Wayland session"
ACTIVE_RE = re.compile(r"^\s*(?:id\s+)?(\d+)\b.*\bactive:\s*true\b")
PORTAL_PING_CMD = [
    "busctl",
    "--user",
    "--timeout=5",
    "call",
    "org.freedesktop.portal.Desktop",
    "/org/freedesktop/portal/desktop",
    "org.freedesktop.DBus.Peer",
    "Ping",
]

# Guard constants
SUBMAP = "sharedinput"
BEGIN_RE = re.compile(
    r"lan_mouse::service\]\s+entering client\s+\d+(?:\s+\.\.\.|\s+\([^\n)]*\)\s+at\s+(?:left|right|top|bottom))\s*$"
)
END_RE = re.compile(
    r"lan_mouse::capture\]\s+sending Leave event to client\s+\d+\s*$|lan_mouse::capture\]\s+releasing capture:\s+.+$"
)
PORTAL_BEGIN_RE = re.compile(r"\[input-capture\] activate, activationId\b")
PORTAL_END_RE = re.compile(r"\[input-capture\] (New Release request|New Disable request|Session \S+ destroyed)")
PORTAL_ANY_RE = re.compile(r"\[input-capture\]")
LM_PORTAL_START_RE = re.compile(r"using capture backend: input-capture-portal")
LAYER_RE = re.compile(r"input_capture::layer_shell|using capture backend: layer-shell")
ENTERED_RE = re.compile(r"lan_mouse::emulation\]\s+releasing capture: .*entered this device")
BARRIERS_RE = re.compile(r"\[input-capture\] New SetPointerBarriers request")
BARRIER_RE = re.compile(r"forwarding barrier \d+ as logical coords \[(\d+), (\d+)\] \[(\d+), (\d+)\]")

SLEEP_JUMP = 5.0
KEY_MAX = 0x2FF
COOLDOWN = 1.5
DEBOUNCE = 0.4
EDGE = 3
MARGIN = 24
NUDGE_DELAY = 0.1
MOVED = 40

ANNOUNCE_BACKOFF_INITIAL = 5.0
ANNOUNCE_BACKOFF_MAX = 300.0
ANNOUNCE_STABLE_S = 60.0
JOURNAL_STABLE_S = 30.0


def log(msg):
    print("muda-shared-input: %s" % msg, file=sys.stderr, flush=True)


def env_float(name, default):
    try:
        val = os.environ.get(name)
        return float(val) if val not in (None, "") else float(default)
    except ValueError:
        return float(default)


def fp_bytes(fp):
    return bytes.fromhex(fp.replace(":", ""))


def bytes_fp(raw):
    h = raw.hex()
    return ":".join(h[i : i + 2] for i in range(0, 64, 2))


# ================================================================ Encrypted clipboard protocol
class Identity:
    """Certificate and ECDSA P-256 signing key loaded from lan-mouse.pem."""

    def __init__(self, key, der):
        self.key = key
        self.der = der
        self.fp = shared_input.fp_of_der(der)

    @classmethod
    def load(cls, path=None):
        p = path or shared_input.pem_path()
        shared_input.ensure_private_mode(p)
        with open(p, "rb") as f:
            data = f.read()
        # lan-mouse writes "PRIVATE_KEY" with an underscore; standard PEM loaders expect a space.
        key = serialization.load_pem_private_key(data.replace(b"PRIVATE_KEY", b"PRIVATE KEY"), None)
        if not isinstance(key, ec.EllipticCurvePrivateKey):
            raise UnsupportedAlgorithm("lan-mouse.pem private key is not an ECDSA key")
        cert = x509.load_pem_x509_certificate(data)
        if not isinstance(cert.public_key(), ec.EllipticCurvePublicKey):
            raise UnsupportedAlgorithm("lan-mouse.pem certificate public key is not an ECDSA key")
        return cls(key, cert.public_bytes(serialization.Encoding.DER))

    def sign(self, msg):
        return self.key.sign(msg, ec.ECDSA(hashes.SHA256()))


def verify_sig(der, sig, msg):
    try:
        x509.load_der_x509_certificate(der).public_key().verify(sig, msg, ec.ECDSA(hashes.SHA256()))
        return True
    except Exception:  # noqa: BLE001
        return False


def transcript(eph_i, eph_r, fp_i, fp_r):
    return hashlib.sha256(b"clipsync1" + eph_i + eph_r + fp_bytes(fp_i) + fp_bytes(fp_r)).digest()


def derive(shared, th):
    okm = HKDF(hashes.SHA256(), 68, th, b"clipsync1 keys").derive(shared)
    return okm[:32], okm[32:64], okm[64:68]


def pub_raw(priv):
    return priv.public_key().public_bytes(serialization.Encoding.Raw, serialization.PublicFormat.Raw)


class Session:
    """Established AEAD channel to one trusted peer: 4096-packet replay window and selective-ack transfer."""

    def __init__(self, peer_fp, addr, send_key, recv_key, sid, now, send_fn, on_message, max_bytes=MAX_BYTES):
        self.peer_fp = peer_fp
        self.addr = addr
        self.sid = sid
        self.max_bytes = max_bytes
        self.tx = ChaCha20Poly1305(send_key)
        self.rx = ChaCha20Poly1305(recv_key)
        self.ctr = 0
        self.seen = set()
        self.high = -1
        self.send_fn = send_fn
        self.on_message = on_message
        self.last_rx = self.last_tx = self.last_progress = now
        self.confirmed = False
        self.out = None
        self.waiting = None
        self.inc = {}
        self.done = []
        self.next_mid = secrets.randbits(31)

    def _seal(self, frame):
        nonce = b"\0\0\0\0" + struct.pack(">Q", self.ctr)
        pkt = bytes([DATA]) + self.sid + struct.pack(">Q", self.ctr) + self.tx.encrypt(nonce, frame, self.sid)
        self.ctr += 1
        return pkt

    def _emit(self, frame, now):
        self.send_fn(self._seal(frame), self.addr)
        self.last_tx = now

    def receive(self, pkt, now):
        if len(pkt) < 1 + 4 + 8 + 16 or pkt[1:5] != self.sid:
            return False
        ctr = struct.unpack(">Q", pkt[5:13])[0]
        if ctr in self.seen or ctr + 4096 < self.high:
            return False
        try:
            frame = self.rx.decrypt(b"\0\0\0\0" + pkt[5:13], pkt[13:], self.sid)
        except Exception:  # noqa: BLE001
            return False
        self.seen.add(ctr)
        if ctr > self.high:
            self.high = ctr
            if len(self.seen) > 8192:
                self.seen = {c for c in self.seen if c + 4096 >= self.high}
        self.last_rx = now
        self.confirmed = True
        if not frame:
            return True
        kind = frame[0]
        if kind == F_DATA and len(frame) >= 13:
            self._on_data(frame, now)
        elif kind == F_ACK and len(frame) >= 17:
            self._on_ack(frame, now)
        return True

    def send_message(self, blob, now):
        if self.out is not None:
            self.waiting = blob
            return
        self._start(blob, now)

    def _start(self, blob, now):
        chunks = [blob[i : i + CHUNK] for i in range(0, len(blob), CHUNK)] or [b""]
        self.next_mid = (self.next_mid + 1) & 0x7FFFFFFF
        self.out = {"mid": self.next_mid, "chunks": chunks, "acked": set(), "sent": {}, "base": 0}
        self.last_progress = now
        self.tick(now)

    def tick(self, now):
        o = self.out
        if o is not None:
            if now - self.last_progress > STALL:
                self.out = None
            else:
                budget = WINDOW
                i = o["base"]
                total = len(o["chunks"])
                while i < total and i < o["base"] + WINDOW and budget > 0:
                    if i not in o["acked"] and now - o["sent"].get(i, -1e9) >= RTO:
                        o["sent"][i] = now
                        self._emit(struct.pack(">BIII", F_DATA, o["mid"], i, total) + o["chunks"][i], now)
                        budget -= 1
                    i += 1
        if self.out is None and self.waiting is not None:
            blob, self.waiting = self.waiting, None
            self._start(blob, now)
        if now - self.last_tx >= PING_EVERY:
            self._emit(bytes([F_PING]), now)

    def _on_ack(self, frame, now):
        mid, cum, mask = struct.unpack(">IIQ", frame[1:17])
        o = self.out
        if o is None or o["mid"] != mid:
            return
        total = len(o["chunks"])
        prev_base = o["base"]
        prev_acked = len(o["acked"])
        acked = o["acked"]
        sent = o["sent"]
        if cum > o["base"]:
            new_base = min(cum, total)
            if acked:
                for idx in [x for x in acked if x < new_base]:
                    acked.discard(idx)
            for idx in range(o["base"], new_base):
                sent.pop(idx, None)
            o["base"] = new_base
        for b in range(64):
            idx = cum + 1 + b
            if ((mask >> b) & 1) and o["base"] <= idx < total:
                acked.add(idx)
        while o["base"] < total and o["base"] in acked:
            acked.discard(o["base"])
            sent.pop(o["base"], None)
            o["base"] += 1
        if o["base"] > prev_base or len(acked) > prev_acked:
            self.last_progress = now
        if o["base"] >= total:
            self.out = None
            self.tick(now)

    def _on_data(self, frame, now):
        mid, idx, total = struct.unpack(">III", frame[1:13])
        payload = frame[13:]
        if total < 1 or idx >= total or total * CHUNK > self.max_bytes + 8192 + CHUNK:
            return
        if mid in self.done:
            self._emit(struct.pack(">BIIQ", F_ACK, mid, total, 0), now)
            return
        st = self.inc.get(mid)
        if st is None:
            if len(self.inc) >= 2:
                del self.inc[min(self.inc)]
            st = self.inc[mid] = {"total": total, "chunks": {}, "cum": 0}
        if st["total"] != total:
            return
        chunks = st["chunks"]
        chunks.setdefault(idx, payload)
        cum = st["cum"]
        while cum in chunks:
            cum += 1
        st["cum"] = cum
        mask = 0
        for b in range(64):
            if (cum + 1 + b) in chunks:
                mask |= 1 << b
        self._emit(struct.pack(">BIIQ", F_ACK, mid, cum, mask), now)
        if cum == total:
            blob = b"".join(chunks[i] for i in range(total))
            del self.inc[mid]
            self.done = (self.done + [mid])[-8:]
            self.on_message(self.peer_fp, blob)


class Engine:
    """Pure protocol state machine: feed datagrams and monotonic time, emits packets via send_fn(bytes, addr)."""

    def __init__(self, identity, trusted, send_fn, on_message, max_bytes=MAX_BYTES):
        self.id = identity
        self.trusted = dict(trusted)
        self.send_fn = send_fn
        self.on_message = on_message
        self.max_bytes = max_bytes
        self.sessions = {}
        self.pending_i = {}
        self.pending_r = {}
        self.learned = {}
        self.last_reply = {}
        self.sent_m3 = {}

    def update_trusted(self, trusted):
        """Update trusted peers in-place on reload without dropping sessions that remain authorized."""
        self.trusted = dict(trusted)
        for mapping in (self.sessions, self.pending_i, self.pending_r, self.learned, self.sent_m3):
            for fp in [k for k in mapping if k not in self.trusted]:
                del mapping[fp]

    def is_initiator(self, peer_fp):
        return self.id.fp < peer_fp

    def probe_packet(self):
        return bytes([PROBE]) + fp_bytes(self.id.fp)

    def datagram(self, pkt, addr, now):
        if not pkt or not addr or not shared_input.is_local_addr(addr[0]):
            return
        kind = pkt[0]
        try:
            if kind == PROBE and len(pkt) == 33:
                self._probe(bytes_fp(pkt[1:33]), addr, now)
            elif kind == M1:
                self._m1(pkt, addr, now)
            elif kind == M2:
                self._m2(pkt, addr, now)
            elif kind == M3:
                self._m3(pkt, addr, now)
            elif kind == DATA and len(pkt) > 5:
                self._data(pkt, addr, now)
        except (struct.error, ValueError, IndexError):
            pass

    def _probe(self, fp, addr, now):
        if fp not in self.trusted or fp == self.id.fp:
            return
        s = self.sessions.get(fp)
        if s is not None and s.addr == addr and now - s.last_rx < PING_EVERY + 5:
            return
        if self.is_initiator(fp):
            if now - self.pending_i.get(fp, {}).get("t", -1e9) >= 1.0:
                self.start_handshake(fp, addr, now)
        elif now - self.last_reply.get(addr, -1e9) >= 1.0:
            self.last_reply[addr] = now
            self.send_fn(self.probe_packet(), addr)

    def start_handshake(self, fp, addr, now):
        priv = X25519PrivateKey.generate()
        pub = pub_raw(priv)
        self.pending_i[fp] = {"priv": priv, "pub": pub, "addr": addr, "t": now}
        self.send_fn(bytes([M1]) + pub + struct.pack(">H", len(self.id.der)) + self.id.der, addr)

    def _cert(self, pkt, off):
        if off + 2 > len(pkt):
            raise ValueError("short cert header")
        n = struct.unpack(">H", pkt[off : off + 2])[0]
        der = pkt[off + 2 : off + 2 + n]
        if len(der) != n or n > 2000:
            raise ValueError("invalid cert length")
        return der, off + 2 + n

    def _m1(self, pkt, addr, now):
        if len(pkt) < 35:
            return
        eph_i = pkt[1:33]
        der, _ = self._cert(pkt, 33)
        fp = shared_input.fp_of_der(der)
        if fp not in self.trusted or fp == self.id.fp or self.is_initiator(fp):
            return
        prev = self.pending_r.get(fp)
        if prev is not None and prev["eph_i"] == eph_i:
            self.send_fn(prev["m2"], addr)
            return
        priv = X25519PrivateKey.generate()
        eph_r = pub_raw(priv)
        th = transcript(eph_i, eph_r, fp, self.id.fp)
        shared = priv.exchange(X25519PublicKey.from_public_bytes(eph_i))
        sig = self.id.sign(b"R" + th)
        m2 = bytes([M2]) + eph_r + struct.pack(">H", len(self.id.der)) + self.id.der + sig
        self.pending_r[fp] = {
            "eph_i": eph_i,
            "shared": shared,
            "th": th,
            "cert": der,
            "addr": addr,
            "m2": m2,
            "t": now,
        }
        self.send_fn(m2, addr)

    def _m2(self, pkt, addr, now):
        if len(pkt) < 35:
            return
        eph_r = pkt[1:33]
        der, off = self._cert(pkt, 33)
        sig = pkt[off:]
        fp = shared_input.fp_of_der(der)
        pend = self.pending_i.get(fp)
        if pend is None or fp not in self.trusted or not self.is_initiator(fp):
            return
        th = transcript(pend["pub"], eph_r, self.id.fp, fp)
        if not verify_sig(der, sig, b"R" + th):
            return
        shared = pend["priv"].exchange(X25519PublicKey.from_public_bytes(eph_r))
        k_ir, k_ri, sid = derive(shared, th)
        del self.pending_i[fp]
        s = Session(fp, addr, k_ir, k_ri, sid, now, self.send_fn, self.on_message, max_bytes=self.max_bytes)
        self.sessions[fp] = s
        self.learned[fp] = addr
        pkt3 = bytes([M3]) + sid + self.id.sign(b"I" + th)
        self.sent_m3[fp] = [pkt3, addr, now]
        self.send_fn(pkt3, addr)

    def _m3(self, pkt, addr, now):
        if len(pkt) < 6:
            return
        sid, sig = pkt[1:5], pkt[5:]
        for fp, p in list(self.pending_r.items()):
            k_ir, k_ri, want = derive(p["shared"], p["th"])
            if want != sid or not verify_sig(p["cert"], sig, b"I" + p["th"]):
                continue
            s = Session(fp, addr, k_ri, k_ir, sid, now, self.send_fn, self.on_message, max_bytes=self.max_bytes)
            s.confirmed = True
            self.sessions[fp] = s
            self.learned[fp] = addr
            del self.pending_r[fp]
            s._emit(bytes([F_PING]), now)
            return
        for s in self.sessions.values():
            if s.sid == sid and s.confirmed:
                s._emit(bytes([F_PING]), now)

    def _data(self, pkt, addr, now):
        sid = pkt[1:5]
        for fp, s in self.sessions.items():
            if s.sid == sid:
                if s.receive(pkt, now):
                    if s.addr != addr:
                        s.addr = addr
                    self.learned[fp] = addr
                    self.sent_m3.pop(fp, None)
                return

    def tick(self, now):
        dropped = False
        for fp, s in list(self.sessions.items()):
            if now - s.last_rx > DEAD_AFTER:
                del self.sessions[fp]
                self.sent_m3.pop(fp, None)
                dropped = True
                continue
            m3 = self.sent_m3.get(fp)
            if m3 and not s.confirmed and now - m3[2] >= 1.0:
                m3[2] = now
                self.send_fn(m3[0], m3[1])
            s.tick(now)
        for d in (self.pending_i, self.pending_r):
            for fp in [f for f, p in d.items() if now - p["t"] > 10]:
                del d[fp]
        for addr in [a for a, t in self.last_reply.items() if now - t > 10]:
            del self.last_reply[addr]
        return dropped

    def broadcast(self, blob, now):
        for s in self.sessions.values():
            s.send_message(blob, now)

    def next_deadline(self, now):
        """Seconds until tick() must run again, or None when no session/handshake timer is active."""
        deadlines = []
        for fp, s in self.sessions.items():
            deadlines.append(s.last_tx + PING_EVERY - now)
            deadlines.append(s.last_rx + DEAD_AFTER - now)
            if s.out is not None or s.waiting is not None:
                deadlines.append(RTO / 2)
            if fp in self.sent_m3 and not s.confirmed:
                deadlines.append(1.0)
        for d in (self.pending_i, self.pending_r):
            for p in d.values():
                deadlines.append(p["t"] + 10.0 - now)
        if self.last_reply:
            deadlines.append(min(self.last_reply.values()) + 10.0 - now)
        return max(0.05, min(deadlines)) if deadlines else None


# ================================================================ Clipboard, file & lock policy
def _loginctl_session_props(sid):
    rc, out = shared_input.run_cmd(
        ["loginctl", "show-session", sid, "-p", "State", "-p", "Class", "-p", "LockedHint"],
        2,
    )
    if rc != 0 or not out:
        return None
    props = {}
    for line in out.splitlines():
        if "=" in line:
            k, _, v = line.partition("=")
            props[k.strip().lower()] = v.strip().lower()
    return props


def is_session_locked(runtime_dir=None):
    """Fail-closed session lock check: blocks clipboard and file sync while locked or indeterminate."""
    override = os.environ.get("MUDA_SHARED_INPUT_LOCK_FILE")
    if override:
        try:
            with open(override, "r", encoding="utf-8") as f:
                return f.read().strip() != "0"
        except OSError:
            return True

    rt = runtime_dir or shared_input.runtime_dir()
    lock_file = os.path.join(rt, "muda-session-locked")
    try:
        with open(lock_file, "r", encoding="utf-8") as f:
            if f.read().strip() == "1":
                return True
    except OSError:
        pass

    if not shared_input.have("loginctl"):
        return True

    sid = (os.environ.get("XDG_SESSION_ID") or "").strip()
    if sid:
        props = _loginctl_session_props(sid)
        if props is not None:
            hint = props.get("lockedhint")
            if hint == "yes":
                return True
            if hint == "no":
                return False

    uid_str = str(os.getuid())
    rc, out = shared_input.run_cmd(["loginctl", "list-sessions", "--no-legend", "--no-pager"], 2)
    saw_unlocked = False
    if rc == 0 and out:
        for line in out.splitlines():
            parts = line.split()
            if len(parts) < 2 or parts[1] != uid_str:
                continue
            props = _loginctl_session_props(parts[0])
            if props is None:
                continue
            sclass = props.get("class", "")
            sstate = props.get("state", "")
            if sclass not in ("", "user") or sstate not in ("active", "online"):
                continue
            hint = props.get("lockedhint")
            if hint == "yes":
                return True
            if hint == "no":
                saw_unlocked = True
    if saw_unlocked:
        return False

    rc_u, disp = shared_input.run_cmd(["loginctl", "show-user", uid_str, "-p", "Display", "--value"], 2)
    if rc_u == 0 and disp.strip():
        props = _loginctl_session_props(disp.strip())
        if props is not None and props.get("lockedhint") == "no":
            return False

    # Cannot determine lock state from logind -> fail closed (treat as locked).
    return True


def classify(types, allow_files=False):
    """Select MIME type from `wl-paste --list-types`; returns 'skip' for password-manager entries."""
    low = [t.strip().lower() for t in types if t.strip()]
    if any(t.split(";")[0] in SENSITIVE_TYPES or "passwordmanager" in t for t in low):
        return "skip"
    if allow_files and "text/uri-list" in low:
        return ("files", "text/uri-list")
    for t in low:
        if t.startswith("text/plain"):
            return ("text", [x for x in types if x.strip().lower() == t][0].strip())
    for pref in ("text", "string", "utf8_string"):
        for t in types:
            if t.strip().lower() == pref:
                return ("text", t.strip())
    for t in low:
        if t in ALLOWED_IMAGE_MIMES:
            return ("image", t)
    return None


def _truncate_utf8(text, max_bytes):
    if max_bytes <= 0:
        return ""
    raw = text.encode("utf-8")
    if len(raw) <= max_bytes:
        return text
    return raw[:max_bytes].decode("utf-8", "ignore")


def sanitize_filename(raw_name, max_bytes=200):
    """Strip traversal, control chars, leading dots, and cap UTF-8 bytes safely under NAME_MAX."""
    base = str(raw_name or "").replace("\\", "/").rsplit("/", 1)[-1]
    clean = "".join(ch for ch in base if ord(ch) >= 32 and ord(ch) != 127 and ch not in ("/", "\\", "\0"))
    clean = clean.lstrip(". ").strip()
    if not clean or clean in (".", ".."):
        return "received-file"
    if len(clean.encode("utf-8")) > max_bytes or len(clean) > 120:
        stem, ext = os.path.splitext(clean)
        ext = _truncate_utf8(ext[:20], 32)
        stem_budget = max(1, max_bytes - len(ext.encode("utf-8")))
        stem = _truncate_utf8(stem[: max(1, 120 - len(ext))], stem_budget).rstrip(" .")
        clean = (stem or "received-file") + ext
    return clean


def default_receive_dir(cfg):
    raw = str((cfg or {}).get("file_receive_dir") or "").strip()
    if raw:
        return os.path.expanduser(raw)
    dl = (os.environ.get("XDG_DOWNLOAD_DIR") or "").strip()
    base = dl if dl else os.path.join(os.path.expanduser("~"), "Downloads")
    return os.path.join(base, "SharedDesk")


def _ensure_safe_dir(path):
    """Create receive dir (mode 0700) and refuse symlinked target or parent symlink escape."""
    abs_path = os.path.abspath(path)
    if os.path.islink(abs_path):
        raise OSError("refusing symlinked receive directory")
    if not os.path.exists(abs_path):
        os.makedirs(abs_path, mode=0o700, exist_ok=True)
    st = os.lstat(abs_path)
    if not stat.S_ISDIR(st.st_mode) or stat.S_ISLNK(st.st_mode):
        raise OSError("receive path is not a real directory")
    return os.path.realpath(abs_path)


def save_received_file(receive_dir, raw_name, data, expected_sha256, max_bytes=DEFAULT_FILE_MAX_BYTES):
    """Write a received file atomically into one folder with mode 0600, never overwriting or following links."""
    if not isinstance(data, (bytes, bytearray)) or len(data) == 0 or len(data) > max_bytes:
        raise ValueError("file size out of bounds")
    if hashlib.sha256(data).hexdigest() != str(expected_sha256 or "").lower():
        raise ValueError("file sha256 mismatch")

    safe_dir = _ensure_safe_dir(receive_dir)
    safe_name = sanitize_filename(raw_name)
    stem, ext = os.path.splitext(safe_name)

    tmp_name = ".muda-recv-%d-%s.tmp" % (os.getpid(), secrets.token_hex(8))
    tmp_path = os.path.join(safe_dir, tmp_name)
    fd = os.open(tmp_path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_NOFOLLOW", 0), 0o600)
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(data)
            f.flush()
            os.fsync(f.fileno())
        os.chmod(tmp_path, 0o600)

        for idx in range(10000):
            cand = safe_name if idx == 0 else ("%s (%d)%s" % (stem, idx, ext))
            dest = os.path.join(safe_dir, cand)
            if os.path.dirname(os.path.abspath(dest)) != safe_dir:
                raise ValueError("destination escaped receive directory")
            try:
                os.link(tmp_path, dest)
                return dest
            except FileExistsError:
                continue
            except OSError as exc:
                if exc.errno not in (errno.EPERM, errno.EOPNOTSUPP, errno.EXDEV, errno.ENOSYS, errno.EMLINK):
                    raise
                # Fallback for filesystems without hard links (e.g. FAT/exFAT/FUSE): still O_EXCL + O_NOFOLLOW.
                try:
                    dfd = os.open(dest, os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_NOFOLLOW", 0), 0o600)
                except FileExistsError:
                    continue
                with os.fdopen(dfd, "wb") as df:
                    df.write(data)
                    df.flush()
                    os.fsync(df.fileno())
                os.chmod(dest, 0o600)
                return dest
        raise OSError("too many colliding filenames in receive directory")
    finally:
        try:
            os.unlink(tmp_path)
        except OSError:
            pass


def pack_file_message(path, max_bytes=DEFAULT_FILE_MAX_BYTES):
    """Read a regular non-symlink local file within max_bytes and wrap it for encrypted transfer."""
    flags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_NONBLOCK", 0)
    fd = os.open(path, flags)
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode):
            raise ValueError("only regular files may be transferred")
        if st.st_size <= 0 or st.st_size > max_bytes:
            raise ValueError("file exceeds maximum transfer size")
        with os.fdopen(fd, "rb") as f:
            fd = -1
            data = f.read(max_bytes + 1)
    finally:
        if fd >= 0:
            os.close(fd)
    if not data or len(data) > max_bytes:
        raise ValueError("file exceeds maximum transfer size")
    meta = json.dumps(
        {
            "name": sanitize_filename(os.path.basename(path)),
            "size": len(data),
            "sha256": hashlib.sha256(data).hexdigest(),
        },
        separators=(",", ":"),
    ).encode("utf-8")
    return pack_message(FILE_MIME, struct.pack(">I", len(meta)) + meta + data)


def unpack_file_payload(data, max_bytes=DEFAULT_FILE_MAX_BYTES):
    if not data or len(data) < 5:
        return None
    meta_len = struct.unpack_from(">I", data, 0)[0]
    if meta_len < 2 or meta_len > 4096 or 4 + meta_len > len(data):
        return None
    try:
        meta = json.loads(data[4 : 4 + meta_len].decode("utf-8"))
    except (UnicodeDecodeError, ValueError):
        return None
    if not isinstance(meta, dict):
        return None
    name = meta.get("name")
    size = meta.get("size")
    digest = meta.get("sha256")
    file_bytes = data[4 + meta_len :]
    if not isinstance(name, str) or not isinstance(size, int) or not isinstance(digest, str):
        return None
    if size != len(file_bytes) or size <= 0 or size > max_bytes:
        return None
    if hashlib.sha256(file_bytes).hexdigest() != digest.lower():
        return None
    return name, file_bytes, digest.lower()


def parse_file_uris(raw_bytes):
    """Extract local file paths from a text/uri-list clipboard payload."""
    paths = []
    for line in raw_bytes.decode("utf-8", "replace").splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        parsed = urllib.parse.urlparse(line)
        if parsed.scheme != "file" or parsed.netloc not in ("", "localhost"):
            continue
        p = urllib.parse.unquote(parsed.path)
        if p and p not in paths:
            paths.append(p)
    return paths


def pack_message(mime, data):
    m = mime.encode("ascii")
    return bytes([len(m)]) + m + data


def unpack_message(blob, max_bytes=MAX_BYTES):
    if not blob or len(blob) > max_bytes + 8192:
        return None
    n = blob[0]
    if 1 + n > len(blob):
        return None
    mime = blob[1 : 1 + n].decode("ascii", "replace")
    data = blob[1 + n :]
    if len(data) > max_bytes + 4096:
        return None
    if mime == FILE_MIME:
        return mime, data
    if len(data) > max_bytes:
        return None
    if not (mime.startswith("text/") or mime in ALLOWED_IMAGE_MIMES or mime in ALLOWED_RAW_TEXT_MIMES):
        return None
    return mime, data


def content_hash(mime, data):
    return hashlib.sha256(mime.encode("utf-8") + b"\0" + data).hexdigest()


class Echo:
    """Suppresses re-broadcasting a clipboard entry we just applied locally."""

    def __init__(self):
        self.last_set = None
        self.last_sent = None

    def should_send(self, h):
        return h != self.last_set and h != self.last_sent

    def sent(self, h):
        self.last_sent = h
        self.last_set = None

    def was_set(self, h):
        self.last_set = h
        self.last_sent = h


# ================================================================ Portal revive state machine
def _default_revive_sh(cmd, timeout=10):
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, stdin=subprocess.DEVNULL)
        return p.returncode, p.stdout or ""
    except (OSError, subprocess.SubprocessError):
        return None, ""


def _status_socket_path():
    return os.environ.get("SHARED_INPUT_REVIVE_SOCKET") or os.path.join(
        shared_input.runtime_dir(), "lan-mouse-socket.sock"
    )


def disabled_parts(sock_path=None, wait=1.0):
    """Return subset of {'capture', 'emulation'} reported as Disabled on lan-mouse's frontend socket."""
    seen = {}
    buf = b""
    path = sock_path or _status_socket_path()
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
            s.settimeout(wait)
            s.connect(path)
            end = time.monotonic() + wait
            while len(seen) < 2 and time.monotonic() < end:
                chunk = s.recv(65536)
                if not chunk:
                    break
                buf += chunk
                while b"\n" in buf:
                    ln, buf = buf.split(b"\n", 1)
                    try:
                        doc = json.loads(ln)
                    except ValueError:
                        continue
                    if isinstance(doc, dict):
                        for key, part in (("CaptureStatus", "capture"), ("EmulationStatus", "emulation")):
                            if key in doc:
                                seen[part] = doc[key]
    except OSError:
        pass
    return {part for part, val in seen.items() if val == "Disabled"}


class Reviver:
    """Event-driven portal and session-bus recovery for lan-mouse capture/emulation (no sleeping)."""

    def __init__(
        self,
        now=0.0,
        settle=None,
        backoff=None,
        backoff_max=None,
        restart_max=None,
        portal_settle=None,
        pause=None,
        grace=None,
        sh_fn=None,
        disabled_fn=None,
        state_file=None,
        compositor_fn=None,
        wayland_fn=None,
        initial_signature=None,
    ):
        self.settle = env_float("SHARED_INPUT_REVIVE_SETTLE", 20) if settle is None else float(settle)
        self.first = env_float("SHARED_INPUT_REVIVE_BACKOFF", 5) if backoff is None else float(backoff)
        self.cap = env_float("SHARED_INPUT_REVIVE_BACKOFF_MAX", 60) if backoff_max is None else float(backoff_max)
        self.restart_cap = (
            env_float("SHARED_INPUT_REVIVE_RESTART_MAX", 300) if restart_max is None else float(restart_max)
        )
        self.portal_settle = (
            env_float("SHARED_INPUT_REVIVE_PORTAL_SETTLE", 3) if portal_settle is None else float(portal_settle)
        )
        self.pause = env_float("SHARED_INPUT_REVIVE_PAUSE", 1) if pause is None else float(pause)
        grace_val = env_float("SHARED_INPUT_REVIVE_GRACE", 10) if grace is None else grace
        self.startup_check_at = (now + float(grace_val)) if grace_val is not None and grace_val >= 0 else None

        self.sh_fn = sh_fn or _default_revive_sh
        self.disabled_fn = disabled_fn or disabled_parts
        self.state_file = state_file or os.path.join(shared_input.runtime_dir(), "muda-shared-input-revive.json")
        self._explicit_compositor_fn = compositor_fn is not None
        self.compositor_fn = compositor_fn or (lambda: shared_input.compositor_status(use_systemctl=False))
        self.wayland_fn = wayland_fn or shared_input.is_wayland_session

        self.session_signature = (
            initial_signature
            if initial_signature is not None
            else (os.environ.get("HYPRLAND_INSTANCE_SIGNATURE") or "").strip() or None
        )
        self.pending_signature = None
        self.emulation_backend = None
        self.restart_reasons = set()
        self.session_check_due = None
        self.session_check_delay = self.first
        self.compositor_waiting_said = False

        self.pending = {}
        self.revived = {}
        self.delay = self.first
        self.due = None
        self.waiting_said = False
        self.last_restart = None
        self.restart_delay = self.first
        self._load_restart_state(now)

        self.cycle_due = None
        self.activate_due = None
        self.cycle_delay = self.first
        self.deactivated = []
        self.owed = []

    def _healthy_window(self):
        return max(self.restart_cap, self.restart_delay * 2.0)

    def _load_restart_state(self, now):
        try:
            with open(self.state_file, "r", encoding="utf-8") as f:
                doc = json.load(f)
        except (OSError, ValueError):
            return
        if not isinstance(doc, dict):
            return
        lr = doc.get("last_restart")
        rd = doc.get("restart_delay")
        if (
            isinstance(lr, (int, float))
            and not isinstance(lr, bool)
            and isinstance(rd, (int, float))
            and not isinstance(rd, bool)
            and 0.0 <= now - float(lr) < max(self.restart_cap, float(rd) * 2.0)
        ):
            self.last_restart = float(lr)
            self.restart_delay = min(self.restart_cap, max(self.first, float(rd)))

    def _save_restart_state(self):
        doc = {"last_restart": self.last_restart, "restart_delay": self.restart_delay}
        try:
            shared_input.write_atomic(self.state_file, json.dumps(doc, separators=(",", ":")))
        except OSError:
            pass

    def portal_ready(self):
        return self.sh_fn(PORTAL_PING_CMD, 5)[0] == 0

    def active_clients(self):
        code, out = self.sh_fn(["lan-mouse", "cli", "list"], 10)
        if code != 0:
            return None
        return [m.group(1) for m in map(ACTIVE_RE.match, out.splitlines()) if m]

    def _compositor_required(self):
        return bool(
            self._explicit_compositor_fn
            or self.restart_reasons
            or self.session_signature
            or self.wayland_fn()
        )

    def request_restart(self, reason, now, new_sig=None):
        if reason not in self.restart_reasons:
            log("scheduling %s restart: %s" % (shared_input.LAN_UNIT, reason))
        self.restart_reasons.add(reason)
        if new_sig:
            self.pending_signature = new_sig
        self.session_check_due = None
        self.session_check_delay = self.first
        if self.due is None or now < self.due:
            self.delay = self.first
            self.due = now

    def check_session(self, now):
        """Check whether HYPRLAND_INSTANCE_SIGNATURE changed or the current compositor socket went away."""
        if not self._compositor_required():
            return False
        st = self.compositor_fn()
        if st.get("ok"):
            self.compositor_waiting_said = False
            self.session_check_due = None
            self.session_check_delay = self.first
            cur_sig = st.get("signature")
            if self.session_signature is None and cur_sig:
                self.session_signature = cur_sig
            elif cur_sig and self.session_signature and cur_sig != self.session_signature:
                self.request_restart(
                    "HYPRLAND_INSTANCE_SIGNATURE changed (%s -> %s)" % (self.session_signature, cur_sig),
                    now,
                    new_sig=cur_sig,
                )
                return True
            return False

        # Compositor socket stopped answering while a session signature was active: re-check with backoff
        # so a restarted compositor with a new signature is caught even if its socket binds moments later.
        if self.session_signature and not self.restart_reasons and self.session_check_due is None:
            self.session_check_due = now + self.session_check_delay
            self.session_check_delay = min(self.cap, self.session_check_delay * 2.0)
        return False

    def line(self, text, now):
        if LAN_MOUSE_LIFECYCLE_RE.search(text):
            self.emulation_backend = None
            self.restart_reasons.discard(REASON_X11_ON_WAYLAND)

        em = EMULATION_BACKEND_RE.search(text)
        backend = em.group(1).lower() if em else ("x11" if X11_TARGET_RE.search(text) else None)
        if backend is not None:
            self.emulation_backend = backend
            if backend == "x11" and self.wayland_fn():
                self.request_restart(REASON_X11_ON_WAYLAND, now)
            elif backend != "x11" and REASON_X11_ON_WAYLAND in self.restart_reasons:
                self.restart_reasons.discard(REASON_X11_ON_WAYLAND)
                if not self.restart_reasons and not self.pending:
                    self.due = None

        m = EXIT_RE.search(text)
        if m:
            self.check_session(now)
            self.exited(m.group(1), now)
        elif PORTAL_INIT_RE.search(text):
            if not self.check_session(now):
                self.portal_restarted(now)

    def portal_restarted(self, now):
        if self.cycle_due is None and self.activate_due is None:
            log("portal restarted: active lan-mouse clients will be cycled")
        self.cycle_due = now + self.portal_settle
        self.cycle_delay = self.first

    def exited(self, part, now):
        again = part in self.revived and now - self.revived[part] <= self.settle
        log("%s exited%s" % (part, " again right after re-enable" if again else ""))
        self.pending[part] = bool(self.pending.get(part) or again)
        if self.due is None:
            self.delay = self.first
            self.due = now + (0.0 if not self.pending[part] else self.first)

    def force_wake(self, now):
        if self.due is not None:
            self.due = now
        if self.cycle_due is not None:
            self.cycle_due = now
        if self.session_check_due is not None:
            self.session_check_due = now

    def next_deadline(self, now):
        dues = [
            d
            for d in (self.startup_check_at, self.due, self.cycle_due, self.activate_due, self.session_check_due)
            if d is not None
        ]
        return max(0.0, min(dues) - now) if dues else None

    def tick(self, now):
        if self.session_check_due is not None and now >= self.session_check_due:
            self.session_check_due = None
            self.check_session(now)

        if self.startup_check_at is not None and now >= self.startup_check_at:
            self.startup_check_at = None
            self.check_session(now)
            for part in sorted(self.disabled_fn() - set(self.pending)):
                log("%s was already disabled at startup" % part)
                self.exited(part, now)

        if self._tick_parts(now) == "restart":
            if not self.owed and not self.deactivated:
                self.cycle_due = None
                self.activate_due = None
            return "restart"
        self._tick_portal(now)
        return None

    def _do_service_restart(self, now, why_label, comp_status=None):
        if self.last_restart is not None and now - self.last_restart >= self._healthy_window():
            self.last_restart = None
            self.restart_delay = self.first

        if self.last_restart is not None:
            earliest = self.last_restart + self.restart_delay
            if now < earliest:
                self.due = earliest
                return None

        next_delay = self.first if self.last_restart is None else min(self.restart_cap, self.restart_delay * 2.0)
        prev_last, prev_delay = self.last_restart, self.restart_delay
        self.last_restart = now
        self.restart_delay = next_delay
        self._save_restart_state()

        if self.sh_fn(["systemctl", "--user", "--no-block", "restart", shared_input.LAN_UNIT], 10)[0] == 0:
            log("restarting %s (%s)" % (shared_input.LAN_UNIT, why_label))
            new_sig = (comp_status or {}).get("signature") or self.pending_signature
            if new_sig:
                self.session_signature = new_sig
            self.pending_signature = None
            self.restart_reasons.clear()
            self.pending = {}
            self.due = None
            self.session_check_due = None
            self.session_check_delay = self.first
            self.delay = self.first
            return "restart"

        self.last_restart, self.restart_delay = prev_last, prev_delay
        self._save_restart_state()
        self.due = now + self.delay
        self.delay = min(self.cap, self.delay * 2)
        return None

    def _tick_parts(self, now):
        if self.due is None or now < self.due:
            return None

        comp_status = None
        if self._compositor_required():
            comp_status = self.compositor_fn()
            if not comp_status.get("ok"):
                if not self.compositor_waiting_said:
                    log("compositor socket not answering (%s); waiting before recovery" % comp_status.get("message"))
                    self.compositor_waiting_said = True
                self.due = now + self.delay
                self.delay = min(self.cap, self.delay * 2)
                return None
            self.compositor_waiting_said = False
            cur_sig = comp_status.get("signature")
            if self.session_signature is None and cur_sig:
                self.session_signature = cur_sig
            elif cur_sig and self.session_signature and cur_sig != self.session_signature:
                self.restart_reasons.add(
                    "HYPRLAND_INSTANCE_SIGNATURE changed (%s -> %s)" % (self.session_signature, cur_sig)
                )
                self.pending_signature = cur_sig

        if self.restart_reasons:
            return self._do_service_restart(now, "; ".join(sorted(self.restart_reasons)), comp_status=comp_status)

        if not self.portal_ready():
            if not self.waiting_said:
                log("desktop portal not answering on session bus; backing off")
                self.waiting_said = True
            self.due = now + self.delay
            self.delay = min(self.cap, self.delay * 2)
            return None
        self.waiting_said = False
        hard = [p for p, again in self.pending.items() if again]
        if not hard:
            failed = [p for p in sorted(self.pending) if self.sh_fn(["lan-mouse", "cli", "enable-" + p], 10)[0] != 0]
            if not failed:
                for p in self.pending:
                    self.revived[p] = now
                log("re-enabled %s" % " and ".join(sorted(self.pending)))
                self.pending = {}
                self.due = None
                return None
            hard = failed
            for p in hard:
                self.pending[p] = True

        return self._do_service_restart(
            now,
            "%s remained down" % (" and ".join(sorted(hard))),
            comp_status=comp_status,
        )

    def _tick_portal(self, now):
        if self.activate_due is not None and now >= self.activate_due:
            self.activate_due = None
            to_activate = list(dict.fromkeys(self.owed + self.deactivated))
            self.deactivated = []
            still = []
            done = []
            for cid in to_activate:
                if self.sh_fn(["lan-mouse", "cli", "activate", cid], 10)[0] == 0:
                    done.append(cid)
                else:
                    still.append(cid)
            self.owed = still
            if done:
                log("cycled client(s): %s" % ", ".join(done))
            if self.owed:
                log("activate failed for client(s) %s; backing off" % ", ".join(self.owed))
                self.cycle_due = now + self.cycle_delay
                self.cycle_delay = min(self.cap, self.cycle_delay * 2)
            return

        if self.cycle_due is None or now < self.cycle_due:
            return
        if self.pending:
            self.cycle_due = now + self.first
            return
        if not self.portal_ready():
            self.cycle_due = now + self.cycle_delay
            self.cycle_delay = min(self.cap, self.cycle_delay * 2)
            return

        self.cycle_due = None
        if self.owed and not self.active_clients():
            self.activate_due = now
            self._tick_portal(now)
            return

        deact = []
        for cid in self.active_clients() or []:
            if cid in self.owed:
                continue
            if self.sh_fn(["lan-mouse", "cli", "deactivate", cid], 10)[0] == 0:
                deact.append(cid)
        if deact or self.owed:
            self.deactivated = deact
            self.activate_due = now + (self.pause if deact else 0.0)
            if self.activate_due <= now:
                self._tick_portal(now)


# ================================================================ Held-keys & submap guard
def lua_string(value):
    """Escape a string literal safely for Hyprland's Lua dispatch parser."""
    out = ['"']
    for ch in str(value):
        code = ord(ch)
        if code < 32 or ch in ('"', "\\"):
            out.append("\\%03d" % code)
        else:
            out.append(ch)
    out.append('"')
    return "".join(out)


def codes_in_bitmap(buf):
    """Extract depressed keyboard evdev codes (1..0xff, excluding mouse BTN_* >= 0x100) from EVIOCGKEY bytes."""
    return [c for c in range(1, 0x100) if (c // 8) < len(buf) and (buf[c // 8] & (1 << (c % 8)))]


def held_codes():
    """Return sorted evdev keycodes currently held on local keyboards (or from SHARED_INPUT_GUARD_HELD in tests)."""
    fake = os.environ.get("SHARED_INPUT_GUARD_HELD")
    if fake:
        try:
            with open(fake, "r", encoding="utf-8") as f:
                return sorted({int(x) for x in f.read().split() if x.isdigit() and 1 <= int(x) < 0x100})
        except OSError:
            return []
    size = KEY_MAX // 8 + 1
    req = (2 << 30) | (size << 16) | (ord("E") << 8) | 0x18  # EVIOCGKEY(len)
    held = set()
    devs = sorted(set(glob.glob("/dev/input/by-path/*-kbd") + glob.glob("/dev/input/by-id/*-kbd")))
    for dev in devs:
        try:
            fd = os.open(dev, os.O_RDONLY | os.O_NONBLOCK)
        except OSError:
            continue
        try:
            buf = array.array("B", [0] * size)
            fcntl.ioctl(fd, req, buf, True)
            held.update(codes_in_bitmap(buf))
        except OSError:
            pass
        finally:
            os.close(fd)
    return sorted(held)


def _default_guard_sh(cmd, timeout=3):
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, stdin=subprocess.DEVNULL)
        return p.returncode, (p.stdout or "")
    except (OSError, subprocess.SubprocessError):
        return None, ""


def u32_to_i32(val):
    v = int(val)
    return v - (1 << 32) if v >= (1 << 31) else v


def parse_monitors_json(raw_text):
    """Parse `hyprctl monitors -j` into logical (x, y, w, h) tuples, ignoring null/disabled/invalid outputs."""
    try:
        items = json.loads(raw_text)
    except (ValueError, TypeError):
        return []
    if not isinstance(items, list):
        return []
    out = []
    for m in items:
        if not isinstance(m, dict) or m.get("disabled") is True:
            continue
        try:
            sc = float(m.get("scale") or 1.0)
            if sc <= 0:
                sc = 1.0
            w = float(m["width"]) / sc
            h = float(m["height"]) / sc
            if w <= 0 or h <= 0:
                continue
            if int(m.get("transform") or 0) % 2:
                w, h = h, w
            out.append((float(m["x"]), float(m["y"]), w, h))
        except (KeyError, TypeError, ValueError):
            continue
    return out


def nudge_target(pos, barriers, mons, edge=EDGE, margin=MARGIN):
    """Compute an inward cursor position when parked on a portal barrier, clamped to the containing monitor."""
    if pos is None or not mons or not barriers:
        return None
    px, py = pos
    mon = next(((x, y, w, h) for x, y, w, h in mons if x <= px < x + w and y <= py < y + h), None)
    if mon is None:
        return None
    mx, my, mw, mh = mon
    cx, cy = mx + mw / 2.0, my + mh / 2.0
    max_x = max(int(mx), int(mx + mw - 1))
    max_y = max(int(my), int(my + mh - 1))
    for x1, y1, x2, y2 in barriers:
        if y1 == y2 and min(x1, x2) <= px <= max(x1, x2) and abs(py - y1) <= edge:
            ty = int(y1 + (margin if cy > y1 else -margin))
            tx = min(max(int(px), int(mx)), max_x)
            ty = min(max(ty, int(my)), max_y)
            return (tx, ty)
        if x1 == x2 and min(y1, y2) <= py <= max(y1, y2) and abs(px - x1) <= edge:
            tx = int(x1 + (margin if cx > x1 else -margin))
            tx = min(max(tx, int(mx)), max_x)
            ty = min(max(int(py), int(my)), max_y)
            return (tx, ty)
    return None


def boot_ahead():
    shift = 0.0
    shift_file = os.environ.get("SHARED_INPUT_GUARD_SLEEP_SHIFT")
    if shift_file:
        try:
            with open(shift_file, "r", encoding="utf-8") as fh:
                shift = float(fh.read().strip() or 0.0)
        except (OSError, ValueError):
            pass
    return time.clock_gettime(time.CLOCK_BOOTTIME) + shift - time.monotonic()


def write_guard_state(captured, submap, since, dry_run=False):
    doc = {
        "captured": bool(captured),
        "submap": submap,
        "since": since if captured else None,
        "dryRun": bool(dry_run),
    }
    try:
        shared_input.write_atomic(shared_input.guard_state_path(), json.dumps(doc, separators=(",", ":")))
    except OSError:
        pass


def read_guard_state():
    try:
        with open(shared_input.guard_state_path(), "r", encoding="utf-8") as f:
            d = json.load(f)
        if isinstance(d, dict):
            return {
                "captured": bool(d.get("captured")),
                "submap": d.get("submap"),
                "since": d.get("since"),
                "dryRun": bool(d.get("dryRun")),
            }
    except (OSError, ValueError):
        pass
    return {"captured": False, "submap": None, "since": None, "dryRun": False}


class Guard:
    """Event-driven input-capture guard: releases locally held keys on crossing and isolates Hyprland binds."""

    def __init__(self, dry=False, sh_fn=None, held_fn=None, boot_ahead_fn=None, state_file=None):
        self.dry = bool(dry or os.environ.get("SHARED_INPUT_GUARD_DRY_RUN") == "1")
        self.sh_fn = sh_fn or _default_guard_sh
        self.held_fn = held_fn or held_codes
        self.boot_ahead_fn = boot_ahead_fn or boot_ahead
        self.state_file = state_file
        self.reassert_interval = env_float("SHARED_INPUT_GUARD_REASSERT", 2.0)
        self.max_capture_s = env_float("SHARED_INPUT_GUARD_MAX_CAPTURE", 1800.0)

        self.captured = False
        self.prev_submap = None
        self.restore_target = "reset"
        self.since = None
        self.began = None
        self.last_reassert = 0.0
        self.lm_pid = None
        self.leave_pending = False
        self.cursor = None
        self.portal = False
        self.entered = None
        self.pending = None
        self.nudge_at = None
        self.barriers = []
        self.bounces = 0
        self.ahead_baseline = self.boot_ahead_fn()

    def current_submap(self):
        code, out = self.sh_fn(["hyprctl", "submap"], 3)
        return out.strip() if code == 0 else None

    def dispatch_submap(self, name):
        code, _ = self.sh_fn(["hyprctl", "dispatch", "hl.dsp.submap(%s)" % lua_string(name)], 3)
        return code == 0

    def cursor_pos(self):
        code, out = self.sh_fn(["hyprctl", "cursorpos"], 3)
        if code != 0:
            return None
        m = re.match(r"\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)", out)
        return (float(m.group(1)), float(m.group(2))) if m else None

    def monitors(self):
        code, out = self.sh_fn(["hyprctl", "monitors", "-j"], 3)
        return parse_monitors_json(out) if code == 0 else []

    def lan_mouse_pid(self):
        code, out = self.sh_fn(["systemctl", "--user", "show", "-p", "MainPID", "--value", shared_input.LAN_UNIT], 3)
        if code != 0:
            return None
        try:
            return int(out.strip())
        except ValueError:
            return None

    def release_held(self):
        count = 0
        for code in self.held_fn():
            expr = 'hl.dsp.send_key_state({ mods = "", key = "code:%d", state = "up" })' % (code + 8)
            rc, _ = self.sh_fn(["hyprctl", "dispatch", expr], 3)
            if rc == 0:
                count += 1
        return count

    def record(self, submap=None):
        sm = submap if submap is not None else (SUBMAP if self.captured and not self.dry else None)
        if self.state_file:
            doc = {
                "captured": bool(self.captured),
                "submap": sm,
                "since": self.since if self.captured else None,
                "dryRun": bool(self.dry),
            }
            try:
                shared_input.write_atomic(self.state_file, json.dumps(doc, separators=(",", ":")))
            except OSError:
                pass
        else:
            write_guard_state(self.captured, sm, self.since, self.dry)

    def startup_cleanup(self):
        if not self.dry and self.current_submap() == SUBMAP:
            log("stale sharedinput submap at startup: resetting")
            self.prev_submap = None
            self.leave("startup reset")
        self.record()

    def owed(self):
        return (not self.captured) and self.leave_pending

    def next_deadline(self, now):
        """Seconds until next active guard check, or None when idle and not captured."""
        dues = []
        if self.pending is not None:
            dues.append(self.pending - now)
        if self.nudge_at is not None:
            dues.append(self.nudge_at - now)
        if self.captured or self.owed():
            dues.append(self.last_reassert + self.reassert_interval - now)
        return max(0.0, min(dues)) if dues else None

    def _enter_submap(self):
        if not self.dispatch_submap(SUBMAP) or self.current_submap() != SUBMAP:
            log("could not confirm sharedinput submap; will retry while captured")
            return False
        return True

    def begin(self, now):
        if self.captured:
            return
        self.captured = True
        self.since = int(time.time())
        self.began = now
        self.last_reassert = now
        self.leave_pending = False
        self.cursor = None
        self.ahead_baseline = self.boot_ahead_fn()
        if self.dry:
            log("capture begin (dry-run)")
            self.record()
            return
        released = self.release_held()
        self.lm_pid = self.lan_mouse_pid()
        sm = self.current_submap()
        self.prev_submap = None if sm in (None, "", "default", SUBMAP) else sm
        self._enter_submap()
        log("capture begin: submap %s%s" % (SUBMAP, (", released %d held key(s)" % released) if released else ""))
        self.record()

    def end(self, now, why="capture end"):
        self.pending = None
        if not self.captured:
            if self.owed():
                self.retry_leave(now)
            return
        self.captured = False
        self.last_reassert = now
        self.leave(why)

    def leave(self, why):
        if self.dry:
            log("%s (dry-run)" % why)
            self.record()
            return
        self.restore_target = self.prev_submap if self.prev_submap else "reset"
        self.prev_submap = None
        self.leave_pending = True
        self.retry_leave(time.monotonic())
        log("%s: submap %s%s" % (why, self.restore_target, " (retrying)" if self.leave_pending else ""))

    def retry_leave(self, now):
        self.last_reassert = now
        if self.dry:
            self.leave_pending = False
            self.record()
            return
        sm = self.current_submap()
        if sm == SUBMAP:
            self.dispatch_submap(self.restore_target)
            sm = self.current_submap()
        self.leave_pending = sm is None or sm == SUBMAP
        self.record(submap=sm or "")

    def _capture_started(self, now):
        if self.entered is not None and now - self.entered < COOLDOWN and not self.captured:
            if self.pending is None:
                self.pending = now + DEBOUNCE
            return
        self.begin(now)

    def _capture_ended(self, now, why, force=False, nudge=True):
        was = self.captured
        if self.pending is not None:
            self.pending = None
            self.bounces += 1
            was = True
        self.end(now, why)
        if nudge and (was or force):
            self.nudge_at = now + NUDGE_DELAY

    def lines(self, texts, now):
        """Process a batch of journal lines; burst portal activate/release pairs collapse to their final state."""
        portal_pending = None
        portal_count = 0

        def flush_portal():
            nonlocal portal_pending, portal_count
            if portal_pending is None:
                return
            is_begin, count = portal_pending, portal_count
            portal_pending, portal_count = None, 0
            if is_begin:
                self._capture_started(now)
            else:
                self._capture_ended(now, "portal released capture", nudge=(count == 1))

        for text in texts:
            if PORTAL_BEGIN_RE.search(text) or PORTAL_END_RE.search(text):
                self.portal = True
                portal_pending = bool(PORTAL_BEGIN_RE.search(text))
                portal_count += 1
                continue
            flush_portal()
            self._single_line(text, now)
        flush_portal()

    def _single_line(self, text, now):
        if BARRIERS_RE.search(text):
            self.barriers = []
            return
        m = BARRIER_RE.search(text)
        if m:
            self.barriers.append(tuple(u32_to_i32(v) for v in m.groups()))
            return
        if ENTERED_RE.search(text):
            self.entered = now
            self._capture_ended(now, "remote peer entered this device", force=True)
        elif LM_PORTAL_START_RE.search(text) or LAYER_RE.search(text):
            self.portal = False
        elif PORTAL_ANY_RE.search(text):
            self.portal = True
        elif BEGIN_RE.search(text):
            if not self.portal:
                self._capture_started(now)
        elif END_RE.search(text):
            self._capture_ended(now, "capture end")

    def _nudge_cursor(self):
        if self.dry or not self.barriers:
            return
        target = nudge_target(self.cursor_pos(), self.barriers, self.monitors())
        if target is None:
            return
        self.sh_fn(["hyprctl", "dispatch", "hl.dsp.cursor.move({ x = %d, y = %d })" % target], 3)

    def _check_alive(self, now):
        if not self.captured:
            return False
        now_ahead = self.boot_ahead_fn()
        if now_ahead - self.ahead_baseline > SLEEP_JUMP:
            self.ahead_baseline = now_ahead
            self.end(now, "system resumed from suspend")
            return True
        self.ahead_baseline = now_ahead
        if self.began is not None and now - self.began >= self.max_capture_s:
            self.end(now, "capture duration cap reached")
            return True
        if self.dry:
            return False
        pid = self.lan_mouse_pid()
        if pid == 0:
            self.end(now, "lan-mouse stopped")
            return True
        if pid is not None and self.lm_pid and pid != self.lm_pid:
            self.end(now, "lan-mouse restarted")
            return True
        pos = self.cursor_pos()
        if (
            pos is not None
            and self.cursor is not None
            and max(abs(pos[0] - self.cursor[0]), abs(pos[1] - self.cursor[1])) > MOVED
        ):
            self.end(now, "local pointer moved while captured")
            return True
        if pos is not None:
            self.cursor = pos
        return False

    def tick(self, now):
        if self.pending is not None and now >= self.pending:
            self.pending = None
            self.begin(now)
        if self.nudge_at is not None and now >= self.nudge_at and not self.captured and self.pending is None:
            self.nudge_at = None
            self._nudge_cursor()
        if self.captured and now - self.last_reassert >= self.reassert_interval:
            self.last_reassert = now
            if not self._check_alive(now) and not self.dry and self.captured:
                sm = self.current_submap()
                if sm is not None and sm != SUBMAP:
                    self.prev_submap = None if sm in ("", "default") else sm
                    self._enter_submap()
                self.record()
        elif self.owed() and now - self.last_reassert >= self.reassert_interval:
            self.retry_leave(now)

    def reset(self, now=None):
        now = time.monotonic() if now is None else now
        self.pending = None
        self.nudge_at = None
        if self.captured:
            self.end(now, "reset requested")
        elif not self.dry:
            sm = self.current_submap()
            for _ in range(3):
                if sm != SUBMAP:
                    break
                self.dispatch_submap("reset")
                sm = self.current_submap()
            self.leave_pending = False
            self.record(submap=None if sm in (None, SUBMAP) else sm)
        else:
            self.leave_pending = False
            self.record(submap=None)


# ================================================================ Event-driven mDNS announcer
class Announcer:
    """Supervises avahi-publish without polling timers (reaped on SIGCHLD wakeup)."""

    def __init__(self, popen_fn=None, have_fn=None, stable_s=ANNOUNCE_STABLE_S):
        self.popen_fn = popen_fn or subprocess.Popen
        self.have_fn = have_fn or shared_input.have
        self.stable_s = float(stable_s)
        self.proc = None
        self.active_key = None
        self.spawned_at = None
        self.backoff = ANNOUNCE_BACKOFF_INITIAL
        self.retry_at = None

    @staticmethod
    def label_for(fp):
        # Neutral fingerprint prefix only: never leaks a machine hostname.
        return "muda-" + fp.replace(":", "")[:8]

    def sync(self, enabled, port, fp, now):
        want = (self.label_for(fp), int(port), fp) if (enabled and fp and self.have_fn("avahi-publish")) else None
        if want is None:
            self.stop()
            self.retry_at = None
            self.backoff = ANNOUNCE_BACKOFF_INITIAL
            return
        if self.proc is not None and self.proc.poll() is None:
            if self.active_key == want:
                if self.spawned_at is not None and now - self.spawned_at >= self.stable_s:
                    self.backoff = ANNOUNCE_BACKOFF_INITIAL
                return
            self.stop()
            self.backoff = ANNOUNCE_BACKOFF_INITIAL
        elif self.proc is not None:
            # Exited unexpectedly; reset backoff only if it stayed up for stable_s, else double.
            lived = (now - self.spawned_at) if self.spawned_at is not None else 0.0
            self.proc = None
            self.spawned_at = None
            if lived >= self.stable_s:
                self.backoff = ANNOUNCE_BACKOFF_INITIAL
            if self.active_key == want and self.retry_at is None:
                self.retry_at = now + self.backoff
                self.backoff = min(ANNOUNCE_BACKOFF_MAX, self.backoff * 2)
                return
        if self.retry_at is not None and self.active_key == want and now < self.retry_at:
            return
        self._spawn(want, now)

    def _spawn(self, want, now):
        label, port, fp = want
        self.retry_at = None
        try:
            self.proc = self.popen_fn(
                ["avahi-publish", "-s", label, shared_input.SERVICE_TYPE, str(port), "fp=" + fp, "v=1"],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
            self.active_key = want
            self.spawned_at = now
        except OSError:
            self.proc = None
            self.spawned_at = None
            self.active_key = want
            self.retry_at = now + self.backoff
            self.backoff = min(ANNOUNCE_BACKOFF_MAX, self.backoff * 2)

    def next_deadline(self, now):
        return max(0.0, self.retry_at - now) if self.retry_at is not None else None

    def stop(self):
        p, self.proc, self.active_key, self.spawned_at = self.proc, None, None, None
        if p is not None and p.poll() is None:
            p.terminate()
            try:
                p.wait(2)
            except subprocess.TimeoutExpired:
                p.kill()
                p.wait()


# ================================================================ Unified Companion Daemon
_IN_NONBLOCK = 0x00000800
_IN_CLOEXEC = 0x00080000
_IN_CREATE = 0x00000100
_IN_DELETE = 0x00000200
_IN_MOVED_FROM = 0x00000040
_IN_MOVED_TO = 0x00000080
_IN_DELETE_SELF = 0x00000400
_IN_MASK = _IN_CREATE | _IN_DELETE | _IN_MOVED_FROM | _IN_MOVED_TO | _IN_DELETE_SELF


class _HyprDirWatcher:
    """Zero-polling Linux inotify watcher for $XDG_RUNTIME_DIR/hypr signature changes."""

    def __init__(self):
        self.fd = None
        self.watched = {}
        self._libc = None
        try:
            libc = ctypes.CDLL("libc.so.6", use_errno=True)
            libc.inotify_init1.argtypes = [ctypes.c_int]
            libc.inotify_init1.restype = ctypes.c_int
            libc.inotify_add_watch.argtypes = [ctypes.c_int, ctypes.c_char_p, ctypes.c_uint32]
            libc.inotify_add_watch.restype = ctypes.c_int
            self._libc = libc
        except OSError:
            self._libc = None

    def open(self, rt_dir, hypr_dir):
        if self._libc is None:
            return None
        if self.fd is None:
            fd = self._libc.inotify_init1(_IN_NONBLOCK | _IN_CLOEXEC)
            if fd < 0:
                return None
            self.fd = fd
        self.refresh(rt_dir, hypr_dir)
        return self.fd

    def refresh(self, rt_dir, hypr_dir):
        if self.fd is None or self._libc is None:
            return
        for d in (rt_dir, hypr_dir):
            if d and d not in self.watched and os.path.isdir(d):
                wd = self._libc.inotify_add_watch(self.fd, os.fsencode(d), _IN_MASK)
                if wd >= 0:
                    self.watched[d] = wd

    def drain(self):
        if self.fd is None:
            return False
        got = False
        while True:
            try:
                chunk = os.read(self.fd, 4096)
                if not chunk:
                    break
                got = True
            except (BlockingIOError, OSError):
                break
        return got

    def close(self):
        fd, self.fd = self.fd, None
        self.watched.clear()
        if fd is not None:
            try:
                os.close(fd)
            except OSError:
                pass


def wayland_env(runtime=None, comp_status=None):
    env = dict(os.environ)
    rt = runtime or shared_input.runtime_dir()
    if comp_status and comp_status.get("signature"):
        env["HYPRLAND_INSTANCE_SIGNATURE"] = comp_status["signature"]
    if comp_status and comp_status.get("waylandDisplay"):
        env["WAYLAND_DISPLAY"] = comp_status["waylandDisplay"]
    cur_wl = env.get("WAYLAND_DISPLAY")
    if not cur_wl or not shared_input.probe_wayland_socket(cur_wl, runtime=rt)[0]:
        try:
            socks = sorted(n for n in os.listdir(rt) if re.match(r"^wayland-\d+$", n))
        except OSError:
            socks = []
        for name in socks:
            if shared_input.probe_wayland_socket(name, runtime=rt)[0]:
                env["WAYLAND_DISPLAY"] = name
                break
        else:
            if not cur_wl and socks:
                env["WAYLAND_DISPLAY"] = socks[0]
    return env


def _journal_command():
    override = os.environ.get("SHARED_INPUT_JOURNAL_CMD")
    if override is not None:
        return shlex.split(override) if override.strip() else None
    return DEFAULT_JOURNAL_CMD if shared_input.have("journalctl") else None


class Companion:
    """Single event-driven process hosting clipboard sync, portal revive, mDNS announce, and held-key guard."""

    def __init__(
        self,
        cfg_path=None,
        pem_path=None,
        runtime_dir=None,
        dry_guard=False,
        read_clipboard_fn=None,
        write_clipboard_fn=None,
        start_watch_fn=None,
        journal_cmd="auto",
        revive_grace=None,
        revive_sh_fn=None,
        guard_sh_fn=None,
        guard_held_fn=None,
        announcer=None,
    ):
        self.cfg_path = cfg_path
        self.pem_file = pem_path
        self.rt_dir = runtime_dir
        self.cfg = shared_input.load_settings(cfg_path)
        self.effective_role = shared_input.effective_role(self.cfg["role"])
        init_comp = self._query_compositor()
        self.env = wayland_env(runtime=self._effective_runtime_dir(), comp_status=init_comp if init_comp.get("ok") else None)

        self.read_clipboard_fn = read_clipboard_fn
        self.write_clipboard_fn = write_clipboard_fn
        self.start_watch_fn = start_watch_fn
        self.journal_cmd_spec = journal_cmd

        self.ident = None
        self.ident_retry_at = None
        self.ident_backoff = PROBE_INITIAL
        self.ident_last_err = None

        self.echo = Echo()
        self.sock = None
        self.bound_addr = None
        self.engine = None
        self.watch = None
        self.skip_first_watch = True
        self.last_in = None
        self.last_out = None
        self.last_file_in = None
        self.probe_backoff = PROBE_INITIAL
        self.next_probe = None
        self.clip_retry_at = None
        self.clip_open_backoff = PROBE_INITIAL
        self.clip_last_err = None

        now = time.monotonic()
        guard_file = os.path.join(runtime_dir, "shared-input-guard.json") if runtime_dir else None
        revive_file = os.path.join(runtime_dir, "muda-shared-input-revive.json") if runtime_dir else None
        init_sig = init_comp.get("signature") or (os.environ.get("HYPRLAND_INSTANCE_SIGNATURE") or "").strip() or None
        need_comp_watch = bool(init_sig or shared_input.is_wayland_session(runtime=self._effective_runtime_dir()))
        self.reviver = Reviver(
            now=now,
            grace=revive_grace,
            sh_fn=revive_sh_fn,
            state_file=revive_file,
            compositor_fn=self._query_compositor if need_comp_watch else None,
            wayland_fn=lambda: shared_input.is_wayland_session(runtime=self._effective_runtime_dir()),
            initial_signature=init_sig,
        )
        self.guard = Guard(dry=dry_guard, sh_fn=guard_sh_fn, held_fn=guard_held_fn, state_file=guard_file)
        self.announcer = announcer or Announcer()
        self.hypr_watcher = _HyprDirWatcher()
        self.hypr_watch_registered = False

        self.journal_proc = None
        self.journal_buf = b""
        self.journal_opened_at = None
        self.journal_retry_at = None
        self.journal_backoff = PROBE_INITIAL

        self.sel = None
        self.wake_r = None
        self.wake_w = None
        self.stopping = False
        self.reload_requested = False
        self.wake_requested = False
        self.reset_requested = False

    # ---- config predicates
    def _effective_runtime_dir(self):
        return self.rt_dir or shared_input.runtime_dir()

    def _effective_hypr_dir(self):
        return shared_input.hypr_runtime_dir(self._effective_runtime_dir())

    def _query_compositor(self):
        return shared_input.compositor_status(
            runtime=self._effective_runtime_dir(),
            hypr_dir=self._effective_hypr_dir(),
            use_systemctl=False,
        )

    @property
    def session_signature(self):
        return self.reviver.session_signature

    def _open_hypr_watch(self):
        if self.sel is None:
            return
        rt = self._effective_runtime_dir()
        hdir = self._effective_hypr_dir()
        fd = self.hypr_watcher.open(rt, hdir)
        if fd is not None and not self.hypr_watch_registered:
            self.sel.register(fd, selectors.EVENT_READ, "hypr")
            self.hypr_watch_registered = True

    def _close_hypr_watch(self):
        if self.hypr_watch_registered and self.hypr_watcher.fd is not None and self.sel is not None:
            try:
                self.sel.unregister(self.hypr_watcher.fd)
            except (KeyError, ValueError):
                pass
        self.hypr_watch_registered = False
        self.hypr_watcher.close()

    def _inspect_current_lan_mouse_log(self, now):
        """Read current lan-mouse invocation lines once on startup so early X11 fallback before -f -n0 is caught."""
        if not self.cfg["enabled"] or self.journal_cmd_spec != "auto":
            return
        if not (shared_input.have("systemctl") and shared_input.have("journalctl")):
            return
        rc, inv = shared_input.run_cmd(
            ["systemctl", "--user", "show", "-p", "InvocationID", "--value", shared_input.LAN_UNIT], 3
        )
        inv = inv.strip()
        if rc != 0 or not re.match(r"^[0-9a-f]{32}$", inv):
            return
        rc2, out = shared_input.run_cmd(
            ["journalctl", "--user", "_SYSTEMD_USER_INVOCATION_ID=" + inv, "-o", "cat", "--no-pager"], 4
        )
        if rc2 == 0 and out:
            for ln in out.splitlines():
                self.reviver.line(ln, now)

    def trusted_map(self):
        return {p["fingerprint"]: p["label"] for p in self.cfg["peers"] if p.get("confirmed") is True}

    def ipv4_targets(self):
        """[(ip_str, clipboard_port, fp)] of configured IPv4 peer endpoints within local/private/loopback scope."""
        out = []
        for p in self.cfg["peers"]:
            if not p.get("confirmed"):
                continue
            cport = p.get("clipboard_port", self.cfg["clipboard_port"])
            for ip_text in p["ips"]:
                try:
                    addr = ipaddress.ip_address(ip_text)
                except ValueError:
                    continue
                if addr.version == 4 and shared_input.is_local_addr(ip_text):
                    out.append((str(addr), cport, p["fingerprint"]))
        return out

    def clipboard_max_bytes(self):
        return int(self.cfg.get("clipboard_max_mb", 10)) * 1024 * 1024

    def file_max_bytes(self):
        return int(self.cfg.get("file_max_mb", 25)) * 1024 * 1024

    def channel_max_bytes(self):
        return max(self.clipboard_max_bytes(), self.file_max_bytes() if self.cfg.get("files", False) else 0)

    def is_locked(self):
        return is_session_locked(self._effective_runtime_dir())

    def clipboard_wanted(self):
        return bool(self.cfg["enabled"] and (self.cfg["clipboard"] or self.cfg.get("files", False)) and self.ipv4_targets())

    def guard_wanted(self):
        return bool(
            self.cfg["enabled"]
            and self.cfg.get("pointer", True)
            and self.cfg["guard"]
            and self.effective_role != "receive"
            and bool(self.cfg["peers"])
        )

    def announce_wanted(self):
        return bool(self.cfg["enabled"] and self.cfg["announce"])

    def desired_bind_ip(self):
        override = os.environ.get("SHARED_INPUT_BIND")
        if override:
            return override
        targets = self.ipv4_targets()
        if targets and all(ipaddress.ip_address(ip).is_loopback for ip, _port, _fp in targets):
            return "127.0.0.1"
        return "0.0.0.0"

    # ---- identity & clipboard socket lifecycle
    def _ensure_identity(self, now):
        if self.ident is not None:
            return True
        if not HAVE_CRYPTO:
            return False
        if self.ident_retry_at is not None and now < self.ident_retry_at:
            return False
        try:
            self.ident = Identity.load(self.pem_file)
            self.ident_retry_at = None
            self.ident_backoff = PROBE_INITIAL
            self.ident_last_err = None
            return True
        except (OSError, ValueError, TypeError, UnsupportedAlgorithm) as e:
            err_msg = str(e) or type(e).__name__
            if err_msg != self.ident_last_err:
                log("cannot load lan-mouse.pem (%s); retrying with backoff" % err_msg)
                self.ident_last_err = err_msg
            self.ident_retry_at = now + self.ident_backoff
            self.ident_backoff = min(PROBE_MAX, self.ident_backoff * 2.0)
            return False

    def _schedule_clip_retry(self, now, err_msg):
        if err_msg and err_msg != self.clip_last_err:
            log("clipboard unavailable (%s); retrying with backoff" % err_msg)
            self.clip_last_err = err_msg
        self.clip_retry_at = now + self.clip_open_backoff
        self.clip_open_backoff = min(PROBE_MAX, self.clip_open_backoff * 2.0)

    def _watch_wanted(self):
        return self.sock is not None and self.effective_role != "receive"

    def _stop_watch(self):
        if self.watch is None:
            return
        if getattr(self.watch, "stdout", None) is not None:
            try:
                self.sel.unregister(self.watch.stdout)
            except (KeyError, ValueError):
                pass
        if self.watch.poll() is None:
            self.watch.terminate()
            try:
                self.watch.wait(1)
            except subprocess.TimeoutExpired:
                self.watch.kill()
                self.watch.wait()
        if getattr(self.watch, "stdout", None) is not None:
            self.watch.stdout.close()
        self.watch = None

    def _sync_watch(self, now):
        if not self._watch_wanted():
            self._stop_watch()
            return True
        if self.watch is not None and self.watch.poll() is None:
            return True
        self._stop_watch()
        self.skip_first_watch = True
        if self.start_watch_fn is not None:
            try:
                self.watch = self.start_watch_fn(self.env)
            except OSError as e:
                self._schedule_clip_retry(now, str(e))
                return False
        elif self.read_clipboard_fn is None:
            if not shared_input.have("wl-paste"):
                self._schedule_clip_retry(now, "wl-paste not found")
                return False
            try:
                self.watch = subprocess.Popen(
                    ["wl-paste", "--watch", "echo", "c"],
                    stdout=subprocess.PIPE,
                    stderr=subprocess.DEVNULL,
                    stdin=subprocess.DEVNULL,
                    env=self.env,
                    text=True,
                    bufsize=1,
                )
            except OSError as e:
                self._schedule_clip_retry(now, str(e))
                return False
        if self.watch is not None and getattr(self.watch, "stdout", None) is not None:
            self.sel.register(self.watch.stdout, selectors.EVENT_READ, "clip")
        return True

    def _open_clipboard(self, now):
        if self.sock is not None:
            if self._sync_watch(now):
                self.clip_retry_at = None
                self.clip_open_backoff = PROBE_INITIAL
                self.clip_last_err = None
            return
        if not HAVE_CRYPTO:
            self._schedule_clip_retry(now, "python-cryptography not installed")
            return
        if not self._ensure_identity(now):
            return
        need_paste = self.effective_role != "receive" and self.read_clipboard_fn is None and self.start_watch_fn is None
        need_copy = self.effective_role != "give" and self.write_clipboard_fn is None
        if (need_paste and not shared_input.have("wl-paste")) or (need_copy and not shared_input.have("wl-copy")):
            self._schedule_clip_retry(now, "wl-clipboard (wl-paste / wl-copy) not found")
            return

        bind_addr = (self.desired_bind_ip(), self.cfg["clipboard_port"])
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        try:
            sock.bind(bind_addr)
            sock.setblocking(False)
        except OSError as e:
            sock.close()
            self._schedule_clip_retry(now, "UDP bind %s:%d failed: %s" % (bind_addr[0], bind_addr[1], e))
            return
        self.sock = sock
        self.bound_addr = sock.getsockname()
        self.engine = Engine(
            self.ident,
            self.trusted_map(),
            self._send_udp,
            self.on_message,
            max_bytes=self.channel_max_bytes(),
        )
        self.sel.register(self.sock, selectors.EVENT_READ, "udp")

        if self._sync_watch(now):
            self.clip_retry_at = None
            self.clip_open_backoff = PROBE_INITIAL
            self.clip_last_err = None

        self.probe_backoff = PROBE_INITIAL
        self._probe_unconnected(now)

    def _close_clipboard(self):
        if self.sock is not None:
            try:
                self.sel.unregister(self.sock)
            except (KeyError, ValueError):
                pass
            self.sock.close()
            self.sock = None
            self.bound_addr = None
        self._stop_watch()
        self.engine = None
        self.next_probe = None
        self.probe_backoff = PROBE_INITIAL
        self.clip_retry_at = None
        self.clip_open_backoff = PROBE_INITIAL
        self.clip_last_err = None

    def _send_udp(self, data, addr):
        if self.sock is None:
            return
        try:
            self.sock.sendto(data, addr)
        except OSError:
            pass

    def _unconnected_targets(self):
        if self.engine is None:
            return []
        targets = set()
        for ip_str, cport, fp in self.ipv4_targets():
            if fp not in self.engine.sessions:
                targets.add((ip_str, cport))
        for fp, addr in self.engine.learned.items():
            if fp in self.engine.trusted and fp not in self.engine.sessions and shared_input.is_local_addr(addr[0]):
                targets.add(addr)
        return sorted(targets)

    def _probe_unconnected(self, now):
        if self.engine is None:
            self.next_probe = None
            return
        targets = self._unconnected_targets()
        if not targets:
            self.next_probe = None
            self.probe_backoff = PROBE_INITIAL
            return
        pkt = self.engine.probe_packet()
        for target in targets:
            self._send_udp(pkt, target)
        self.next_probe = now + self.probe_backoff
        self.probe_backoff = min(PROBE_MAX, self.probe_backoff * 2.0)

    # ---- clipboard & file I/O
    def _read_local_clipboard(self):
        if self.read_clipboard_fn is not None:
            return self.read_clipboard_fn()
        timeout = env_float("SHARED_INPUT_CLIP_TIMEOUT", 3.0)
        clip_limit = self.clipboard_max_bytes()
        try:
            listed = subprocess.run(
                ["wl-paste", "--list-types"],
                capture_output=True,
                text=True,
                timeout=timeout,
                stdin=subprocess.DEVNULL,
                env=self.env,
            )
            if listed.returncode != 0:
                return None
            choice = classify(listed.stdout.splitlines(), allow_files=bool(self.cfg.get("files", False)))
            if choice is None or choice == "skip":
                return None
            p = subprocess.Popen(
                ["wl-paste", "--no-newline", "--type", choice[1]],
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                stdin=subprocess.DEVNULL,
                env=self.env,
            )
            chunks = []
            total = 0
            timed_out = False
            try:
                fd = p.stdout.fileno()
                os.set_blocking(fd, False)
                deadline = time.monotonic() + timeout
                with selectors.DefaultSelector() as rsel:
                    rsel.register(fd, selectors.EVENT_READ)
                    while total <= clip_limit:
                        rem = deadline - time.monotonic()
                        if rem <= 0 or not rsel.select(rem):
                            timed_out = True
                            break
                        try:
                            part = os.read(fd, min(65536, clip_limit + 1 - total))
                        except BlockingIOError:
                            continue
                        if not part:
                            break
                        chunks.append(part)
                        total += len(part)
            finally:
                if p.poll() is None:
                    p.kill()
                p.wait()
                p.stdout.close()
            if timed_out or total == 0 or total > clip_limit or p.returncode not in (0, None):
                return None
            # Re-verify types after reading: drop data if the clipboard changed to a password entry mid-read.
            listed_after = subprocess.run(
                ["wl-paste", "--list-types"],
                capture_output=True,
                text=True,
                timeout=timeout,
                stdin=subprocess.DEVNULL,
                env=self.env,
            )
            if listed_after.returncode != 0 or classify(listed_after.stdout.splitlines()) == "skip":
                return None
            return choice[1], b"".join(chunks)
        except (OSError, subprocess.SubprocessError):
            return None

    def _write_local_clipboard(self, mime, data):
        if self.write_clipboard_fn is not None:
            self.write_clipboard_fn(mime, data)
            return True
        p = None
        try:
            p = subprocess.Popen(
                ["wl-copy", "--type", mime],
                stdin=subprocess.PIPE,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                env=self.env,
            )
            try:
                p.stdin.write(data)
            finally:
                p.stdin.close()
            try:
                p.wait(timeout=3)
            except subprocess.TimeoutExpired:
                p.kill()
                p.wait()
            return True
        except OSError:
            if p is not None:
                if p.poll() is None:
                    p.kill()
                p.wait()
            return False

    def send_file(self, path, now=None):
        """Send one regular local file to connected paired peers when files = true and session is unlocked."""
        now = time.monotonic() if now is None else now
        if (
            self.engine is None
            or not self.cfg["enabled"]
            or not self.cfg.get("files", True)
            or self.effective_role == "receive"
            or self.is_locked()
        ):
            return False
        try:
            blob = pack_file_message(path, max_bytes=self.file_max_bytes())
        except (OSError, ValueError):
            return False
        if not self.engine.sessions:
            self.probe_backoff = PROBE_INITIAL
            self._probe_unconnected(now)
            return False
        self.engine.broadcast(blob, now)
        self.last_out = int(time.time())
        self.write_status()
        return True

    def notify_local_copy(self, now=None):
        """Broadcast current local clipboard/file copy to connected peers (blocked when receive-only or locked)."""
        now = time.monotonic() if now is None else now
        if self.engine is None or not self.clipboard_wanted() or self.effective_role == "receive" or self.is_locked():
            return False
        got = self._read_local_clipboard()
        if got is None:
            return False
        mime, data = got
        if mime == "text/uri-list":
            if not self.cfg.get("files", False):
                return False
            paths = parse_file_uris(data)
            if not paths:
                return False
            if len(paths) > MAX_FILES_PER_COPY:
                log("refusing file batch: %d files exceeds limit %d" % (len(paths), MAX_FILES_PER_COPY))
                return False
            limit = self.file_max_bytes()
            total_size = 0
            valid_paths = []
            open_flags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_NONBLOCK", 0)
            for fpath in paths:
                try:
                    fd = os.open(fpath, open_flags)
                except OSError:
                    continue
                try:
                    st = os.fstat(fd)
                    if not stat.S_ISREG(st.st_mode) or st.st_size <= 0:
                        continue
                    total_size += st.st_size
                    if total_size > limit:
                        log("refusing file batch: total size exceeds limit %d bytes" % limit)
                        return False
                    valid_paths.append(fpath)
                finally:
                    os.close(fd)
            sent_any = False
            for fpath in valid_paths:
                if self.send_file(fpath, now=now):
                    sent_any = True
            return sent_any
        if not self.cfg.get("clipboard", True):
            return False
        if len(data) == 0 or len(data) > self.clipboard_max_bytes():
            return False
        h = content_hash(mime, data)
        if not self.echo.should_send(h):
            return False
        if not self.engine.sessions:
            # Wake reconnect backoff on fresh user activity when offline.
            self.probe_backoff = PROBE_INITIAL
            self._probe_unconnected(now)
            return False
        self.echo.sent(h)
        self.engine.broadcast(pack_message(mime, data), now)
        self.last_out = int(time.time())
        self.write_status()
        return True

    def on_message(self, fp, blob):
        # Security invariants: give-only machines and locked sessions refuse all incoming clipboard and file data.
        if not self.clipboard_wanted() or self.effective_role == "give" or self.is_locked():
            return
        parsed = unpack_message(blob, max_bytes=self.channel_max_bytes())
        if parsed is None:
            return
        mime, data = parsed
        if mime == FILE_MIME:
            if not self.cfg.get("files", False):
                return
            unpacked = unpack_file_payload(data, max_bytes=self.file_max_bytes())
            if unpacked is None:
                return
            raw_name, file_bytes, digest = unpacked
            try:
                saved = save_received_file(
                    default_receive_dir(self.cfg),
                    raw_name,
                    file_bytes,
                    digest,
                    max_bytes=self.file_max_bytes(),
                )
            except (OSError, ValueError) as exc:
                log("could not save received file %r: %s" % (sanitize_filename(raw_name), exc))
                return
            self.last_file_in = os.path.basename(saved)
            self.last_in = int(time.time())
            self.write_status()
            return
        if not self.cfg.get("clipboard", True) or len(data) > self.clipboard_max_bytes():
            return
        h = content_hash(mime, data)
        self.echo.was_set(h)
        if self._write_local_clipboard(mime, data):
            self.last_in = int(time.time())
            self.write_status()

    # ---- shared journal stream
    def _desired_journal_cmd(self):
        if not self.cfg["enabled"]:
            return None
        if self.journal_cmd_spec != "auto":
            return self.journal_cmd_spec
        return _journal_command()

    def _open_journal(self, now=None):
        now = time.monotonic() if now is None else now
        if self.journal_proc is not None and self.journal_proc.poll() is None:
            if self.journal_opened_at is not None and now - self.journal_opened_at >= JOURNAL_STABLE_S:
                self.journal_backoff = PROBE_INITIAL
            return
        if self.journal_proc is not None:
            self._close_journal()
        cmd = self._desired_journal_cmd()
        if not cmd:
            self.journal_retry_at = None
            self.journal_backoff = PROBE_INITIAL
            return
        try:
            proc = subprocess.Popen(
                cmd,
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                stdin=subprocess.DEVNULL,
            )
        except OSError as e:
            log("cannot start journal watcher (%s); retrying with backoff" % e)
            self.journal_retry_at = now + self.journal_backoff
            self.journal_backoff = min(PROBE_MAX, self.journal_backoff * 2.0)
            return
        os.set_blocking(proc.stdout.fileno(), False)
        self.journal_proc = proc
        self.journal_buf = b""
        self.journal_opened_at = now
        self.journal_retry_at = None
        self.sel.register(proc.stdout, selectors.EVENT_READ, "journal")

    def _close_journal(self):
        self.journal_opened_at = None
        if self.journal_proc is None:
            return
        proc, self.journal_proc = self.journal_proc, None
        self.journal_buf = b""
        if proc.stdout is not None:
            try:
                self.sel.unregister(proc.stdout)
            except (KeyError, ValueError):
                pass
        if proc.poll() is None:
            proc.terminate()
            try:
                proc.wait(2)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.wait()
        if proc.stdout is not None:
            proc.stdout.close()

    def _on_journal_eof(self, now):
        lived = (now - self.journal_opened_at) if self.journal_opened_at is not None else 0.0
        self._close_journal()
        if self.guard.captured or self.guard.owed():
            log("journal stream ended while captured: resetting guard")
            self.guard.reset(now)
        if lived >= JOURNAL_STABLE_S:
            self.journal_backoff = PROBE_INITIAL
        if self._desired_journal_cmd():
            log("journal stream ended; reopening in %.1f s" % self.journal_backoff)
            self.journal_retry_at = now + self.journal_backoff
            self.journal_backoff = min(PROBE_MAX, self.journal_backoff * 2.0)
        self.write_status()

    def feed_journal_lines(self, lines, now=None):
        """Feed journal lines into Reviver and (when guard is active) Guard."""
        now = time.monotonic() if now is None else now
        if self.ident is None and (self.clipboard_wanted() or self.announce_wanted()):
            self._sync_subsystems(now)
        for ln in lines:
            self.reviver.line(ln, now)
        if self.guard_wanted():
            self.guard.lines(lines, now)

    # ---- subsystem sync & in-place reload
    def _sync_subsystems(self, now):
        if not self.cfg["enabled"]:
            self._close_clipboard()
            self._close_journal()
            self._close_hypr_watch()
            self.journal_retry_at = None
            self.journal_backoff = PROBE_INITIAL
            self.announcer.stop()
            if self.guard.captured or self.guard.owed():
                self.guard.reset(now)
            return

        self._open_hypr_watch()
        if self.journal_proc is None and (self.journal_retry_at is None or now >= self.journal_retry_at):
            self._open_journal(now)

        if self.clipboard_wanted():
            want_bind = (self.desired_bind_ip(), self.cfg["clipboard_port"])
            if self.sock is not None and (self.bound_addr[0] != want_bind[0] or self.cfg["clipboard_port"] != self.bound_addr[1]):
                self._close_clipboard()
            if self.sock is None:
                if self.clip_retry_at is None or now >= self.clip_retry_at:
                    self._open_clipboard(now)
            else:
                if self._sync_watch(now):
                    self.clip_retry_at = None
                    self.clip_open_backoff = PROBE_INITIAL
                    self.clip_last_err = None
                if self.engine is not None:
                    self.engine.max_bytes = self.channel_max_bytes()
                    for sess in self.engine.sessions.values():
                        sess.max_bytes = self.engine.max_bytes
                    self.engine.update_trusted(self.trusted_map())
                    if self._unconnected_targets() and self.next_probe is None:
                        self.probe_backoff = PROBE_INITIAL
                        self._probe_unconnected(now)
                    elif not self._unconnected_targets():
                        self.next_probe = None
        else:
            self._close_clipboard()

        if not self.guard_wanted() and (self.guard.captured or self.guard.owed()):
            self.guard.reset(now)

        if self.announce_wanted() and self._ensure_identity(now):
            self.announcer.sync(True, self.cfg["port"], self.ident.fp, now)
        else:
            self.announcer.sync(False, self.cfg["port"], None, now)

    def reload_config(self, now=None):
        """Reload shared-input.toml in-place without losing established sessions or active guard state."""
        now = time.monotonic() if now is None else now
        try:
            new_cfg = shared_input.load_settings(self.cfg_path)
        except shared_input.Invalid as e:
            log("ignoring invalid config on reload: %s" % e)
            return False
        self.cfg = new_cfg
        self.effective_role = shared_input.effective_role(self.cfg["role"])
        self._sync_subsystems(now)
        self.write_status()
        return True

    def write_status(self):
        trusted = self.trusted_map()
        sessions = self.engine.sessions if self.engine is not None else {}
        peers = [
            {
                "fp": fp,
                "label": label,
                "connected": fp in sessions,
                "addr": sessions[fp].addr[0] if fp in sessions else None,
            }
            for fp, label in trusted.items()
        ]
        journal_alive = bool(self.journal_proc is not None and self.journal_proc.poll() is None)
        doc = {
            "pid": os.getpid(),
            "enabled": self.cfg["enabled"],
            "role": self.cfg["role"],
            "effectiveRole": self.effective_role,
            "clipboardBound": self.sock is not None,
            "clipboardBind": ("%s:%d" % self.bound_addr) if self.bound_addr else None,
            "clipboardError": self.clip_last_err,
            "journalRunning": journal_alive,
            "announceRunning": bool(self.announcer.proc is not None and self.announcer.proc.poll() is None),
            "guardActive": bool(self.guard_wanted() and (journal_alive or self._desired_journal_cmd() is None)),
            "peers": peers,
            "lastIn": self.last_in,
            "lastOut": self.last_out,
            "lastFileIn": self.last_file_in,
            "pointer": self.cfg.get("pointer", True),
            "clipboard": self.cfg.get("clipboard", True),
            "files": self.cfg.get("files", False),
            "fileReceiveDir": default_receive_dir(self.cfg),
            "locked": self.is_locked(),
        }
        status_file = (
            os.path.join(self.rt_dir, "muda-shared-input.json")
            if self.rt_dir
            else shared_input.companion_status_path()
        )
        try:
            shared_input.write_atomic(status_file, json.dumps(doc, separators=(",", ":")))
        except OSError:
            pass

    # ---- event loop
    def setup(self):
        self.sel = selectors.DefaultSelector()
        self.wake_r, self.wake_w = socket.socketpair()
        self.wake_r.setblocking(False)
        self.wake_w.setblocking(False)
        self.sel.register(self.wake_r, selectors.EVENT_READ, "wake")
        for sig, attr in EARLY_SIGNALS.items():
            if sig in EARLY_PENDING:
                setattr(self, attr, True)
        EARLY_PENDING.clear()

        if self.guard_wanted():
            self.guard.startup_cleanup()
        now = time.monotonic()
        self._sync_subsystems(now)
        self._inspect_current_lan_mouse_log(now)
        self.write_status()

    def shutdown(self):
        now = time.monotonic()
        self._close_clipboard()
        self._close_journal()
        self._close_hypr_watch()
        self.announcer.stop()
        if self.guard.captured or self.guard.owed() or not self.guard.dry:
            self.guard.reset(now)
        if self.sel is not None:
            if self.wake_r is not None:
                try:
                    self.sel.unregister(self.wake_r)
                except (KeyError, ValueError):
                    pass
            self.sel.close()
            self.sel = None
        for s in (self.wake_r, self.wake_w):
            if s is not None:
                s.close()
        self.wake_r = self.wake_w = None

    def next_timeout(self, now):
        """Compute exact seconds until the next scheduled deadline, or None to block indefinitely."""
        deadlines = []
        if self.ident is None and self.ident_retry_at is not None and (self.clipboard_wanted() or self.announce_wanted()):
            deadlines.append(max(0.0, self.ident_retry_at - now))
        if self.clip_retry_at is not None and self.clipboard_wanted():
            deadlines.append(max(0.0, self.clip_retry_at - now))
        if self.journal_proc is None and self.journal_retry_at is not None and self._desired_journal_cmd():
            deadlines.append(max(0.0, self.journal_retry_at - now))
        if self.engine is not None:
            dl = self.engine.next_deadline(now)
            if dl is not None:
                deadlines.append(dl)
            if self._unconnected_targets():
                if self.next_probe is None:
                    deadlines.append(0.0)
                else:
                    deadlines.append(max(0.0, self.next_probe - now))
        if self.cfg["enabled"]:
            rdl = self.reviver.next_deadline(now)
            if rdl is not None:
                deadlines.append(rdl)
        if self.guard_wanted():
            gdl = self.guard.next_deadline(now)
            if gdl is not None:
                deadlines.append(gdl)
        if self.announce_wanted():
            adl = self.announcer.next_deadline(now)
            if adl is not None:
                deadlines.append(adl)
        return min(deadlines) if deadlines else None

    def step(self, max_wait=None):
        """Run one iteration of the event loop. Blocks in selectors.select(None) when completely idle."""
        now = time.monotonic()
        before_sessions = set(self.engine.sessions) if self.engine is not None else set()
        timeout = self.next_timeout(now)
        if max_wait is not None:
            timeout = max_wait if timeout is None else min(timeout, max_wait)

        events = self.sel.select(timeout)
        now = time.monotonic()
        for key, _ in events:
            tag = key.data
            if tag == "wake":
                try:
                    self.wake_r.recv(256)
                except OSError:
                    pass
            elif tag == "hypr":
                if self.hypr_watcher.drain():
                    self.hypr_watcher.refresh(self._effective_runtime_dir(), self._effective_hypr_dir())
                    self.reviver.check_session(now)
            elif tag == "udp" and self.sock is not None and self.engine is not None:
                for _ in range(256):
                    try:
                        pkt, addr = self.sock.recvfrom(2048)
                    except (BlockingIOError, OSError):
                        break
                    self.engine.datagram(pkt, addr, now)
            elif tag == "clip" and self.watch is not None:
                line = self.watch.stdout.readline()
                if not line:
                    self._stop_watch()
                    self._schedule_clip_retry(now, "wl-paste watcher exited")
                elif self.skip_first_watch:
                    self.skip_first_watch = False
                else:
                    self.notify_local_copy(now)
            elif tag == "journal" and self.journal_proc is not None:
                try:
                    chunk = os.read(self.journal_proc.stdout.fileno(), 65536)
                except (BlockingIOError, OSError):
                    chunk = b""
                if not chunk:
                    self._on_journal_eof(now)
                else:
                    if self.journal_opened_at is not None and now - self.journal_opened_at >= JOURNAL_STABLE_S:
                        self.journal_backoff = PROBE_INITIAL
                    self.journal_buf += chunk
                    batch = []
                    while b"\n" in self.journal_buf:
                        ln, self.journal_buf = self.journal_buf.split(b"\n", 1)
                        batch.append(ln.decode("utf-8", "replace"))
                    if batch:
                        self.feed_journal_lines(batch, now)

        now = time.monotonic()
        if self.stopping:
            return 0
        if self.reset_requested:
            self.reset_requested = False
            self.guard.reset(now)
        if self.reload_requested:
            self.reload_requested = False
            self.ident_retry_at = None
            self.ident_backoff = PROBE_INITIAL
            self.clip_retry_at = None
            self.clip_open_backoff = PROBE_INITIAL
            self.journal_retry_at = None
            self.journal_backoff = PROBE_INITIAL
            self.reload_config(now)
        if self.wake_requested:
            self.wake_requested = False
            self.probe_backoff = PROBE_INITIAL
            self.ident_retry_at = None
            self.ident_backoff = PROBE_INITIAL
            self.clip_retry_at = None
            self.clip_open_backoff = PROBE_INITIAL
            self.journal_retry_at = None
            self.journal_backoff = PROBE_INITIAL
            self._sync_subsystems(now)
            if self.engine is not None:
                self._probe_unconnected(now)
            self.reviver.force_wake(now)

        need_sync = (
            (self.ident is None and self.ident_retry_at is not None and now >= self.ident_retry_at)
            or (self.clip_retry_at is not None and now >= self.clip_retry_at)
            or (self.journal_proc is None and self.journal_retry_at is not None and now >= self.journal_retry_at)
        )
        if need_sync:
            self._sync_subsystems(now)
            self.write_status()

        if self.engine is not None:
            dropped = self.engine.tick(now)
            if dropped:
                self.probe_backoff = PROBE_INITIAL
            if self._unconnected_targets():
                if self.next_probe is None or now >= self.next_probe:
                    self._probe_unconnected(now)
            else:
                self.next_probe = None
                self.probe_backoff = PROBE_INITIAL
            if set(self.engine.sessions) != before_sessions:
                self.write_status()

        if self.cfg["enabled"]:
            if self.reviver.tick(now) == "restart":
                comp = self._query_compositor()
                self.env = wayland_env(
                    runtime=self._effective_runtime_dir(),
                    comp_status=comp if comp.get("ok") else None,
                )
                if self.watch is not None:
                    self._stop_watch()
                    self._sync_watch(now)
                if self.guard.captured:
                    self.guard.end(now, "lan-mouse restarted")
        if self.guard_wanted():
            self.guard.tick(now)
        if self.announce_wanted() and self.ident is not None:
            self.announcer.sync(True, self.cfg["port"], self.ident.fp, now)
        return 0

    def run(self):
        self.setup()
        prev_wakeup = signal.set_wakeup_fd(self.wake_w.fileno(), warn_on_full_buffer=False)
        prev_handlers = {}
        handlers = {
            signal.SIGTERM: lambda *_: setattr(self, "stopping", True),
            signal.SIGINT: lambda *_: setattr(self, "stopping", True),
            signal.SIGHUP: lambda *_: setattr(self, "reload_requested", True),
            signal.SIGUSR1: lambda *_: setattr(self, "wake_requested", True),
            signal.SIGUSR2: lambda *_: setattr(self, "reset_requested", True),
            signal.SIGCHLD: lambda *_: None,
        }
        for sig, fn in handlers.items():
            prev_handlers[sig] = signal.getsignal(sig)
            signal.signal(sig, fn)
        _write_pid()
        rc = 0
        try:
            while not self.stopping:
                rc = self.step()
        finally:
            _clear_pid()
            signal.set_wakeup_fd(prev_wakeup)
            for sig, prev in prev_handlers.items():
                signal.signal(sig, prev)
            self.shutdown()
        return rc


def _write_pid():
    try:
        shared_input.write_atomic(shared_input.companion_pid_path(), str(os.getpid()))
    except OSError:
        pass


def _clear_pid():
    path = shared_input.companion_pid_path()
    try:
        with open(path, "r", encoding="utf-8") as f:
            if f.read().strip() == str(os.getpid()):
                os.unlink(path)
    except OSError:
        pass


def do_status(cfg_path=None):
    cfg = shared_input.load_settings(cfg_path)
    live = None
    try:
        with open(shared_input.companion_status_path(), "r", encoding="utf-8") as f:
            d = json.load(f)
            if isinstance(d, dict):
                live = d
    except (OSError, ValueError):
        pass
    return {
        "enabled": cfg["enabled"],
        "clipboard": cfg["clipboard"],
        "clipboardPort": cfg["clipboard_port"],
        "announce": cfg["announce"],
        "guard": cfg["guard"],
        "companion": live,
        "guardState": read_guard_state(),
    }


def do_reset():
    shared_input.signal_companion(signal.SIGUSR2)
    g = Guard(dry=False)
    g.reset()
    return 0 if g.current_submap() != SUBMAP else 1


def main(argv=None):
    args = list(sys.argv[1:] if argv is None else argv)
    cfg_path = None
    dry = False
    clean = []
    i = 0
    while i < len(args):
        if args[i] == "--config" and i + 1 < len(args):
            cfg_path = args[i + 1]
            i += 2
            continue
        if args[i] == "--dry-run":
            dry = True
            i += 1
            continue
        clean.append(args[i])
        i += 1

    cmd = clean[0] if clean else ""
    if cmd == "run":
        try:
            if not dry:
                comp = shared_input.compositor_status()
                if not comp["ok"]:
                    log("cannot start before compositor socket answers: %s" % comp["message"])
                    return 1
            return Companion(cfg_path=cfg_path, dry_guard=dry).run()
        except (shared_input.Invalid, RuntimeError, OSError) as e:
            log("cannot start: %s" % e)
            return 1
    if cmd == "status":
        print(json.dumps(do_status(cfg_path), separators=(",", ":")))
        return 0
    if cmd == "reset":
        return do_reset()

    sys.stderr.write((__doc__ or "").strip().splitlines()[0] + "\n")
    return 2


if __name__ == "__main__":
    sys.exit(main())
