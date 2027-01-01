# SPDX-License-Identifier: GPL-3.0-or-later
# From: modules/shared-input/companion.py, its part of this subject
"""clipsync1, the encrypted channel between two paired computers. An older Muda speaks it too: nothing here changes what is sent."""

import hashlib
import secrets
import struct

import config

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
SENDER_GAVE_UP = 2 * STALL
PING_EVERY = 20.0
DEAD_AFTER = 70.0
PROBE, M1, M2, M3, DATA = 1, 2, 3, 4, 0x10
F_PING, F_DATA, F_ACK = 0, 1, 2


def fp_bytes(fp):
    return bytes.fromhex(fp.replace(":", ""))


def bytes_fp(raw):
    h = raw.hex()
    return ":".join(h[i : i + 2] for i in range(0, 64, 2))


class Identity:
    """Certificate and ECDSA P-256 signing key loaded from lan-mouse.pem."""

    def __init__(self, key, der):
        self.key = key
        self.der = der
        self.fp = config.fp_of_der(der)

    @classmethod
    def load(cls, path=None):
        p = path or config.pem_path()
        config.ensure_private_mode(p)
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
        self.inc = {mid: st for mid, st in self.inc.items() if now - st["heard"] <= SENDER_GAVE_UP}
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
        st["heard"] = now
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
        if not pkt or not addr or not config.is_local_addr(addr[0]):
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
        fp = config.fp_of_der(der)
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
        fp = config.fp_of_der(der)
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
