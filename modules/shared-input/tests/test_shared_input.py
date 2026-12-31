#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Offline unittest suite for modules/shared-input (loopback 127.0.0.1 and temporary directories only)."""

import datetime
import io
import ipaddress
import json
import os
import socket
import struct
import sys
import tempfile
import threading
import time
import tomllib
import unittest
from contextlib import redirect_stderr

MOD_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REPO_ROOT = os.path.dirname(os.path.dirname(MOD_DIR))
PROFILES_DIR = os.path.join(REPO_ROOT, "shell", "profiles")
if MOD_DIR not in sys.path:
    sys.path.insert(0, MOD_DIR)
if PROFILES_DIR not in sys.path:
    sys.path.insert(0, PROFILES_DIR)

import alive  # noqa: E402
import announce  # noqa: E402
import channel  # noqa: E402
import clip  # noqa: E402
import companion  # noqa: E402
import compositor  # noqa: E402
import config  # noqa: E402
import held  # noqa: E402
import pairing  # noqa: E402
import shared_input  # noqa: E402
import units  # noqa: E402
import wire  # noqa: E402
import modules_engine  # noqa: E402

if wire.HAVE_CRYPTO:
    from cryptography import x509
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import ec, ed25519
    from cryptography.x509.oid import NameOID


DOC_NETWORKS = (
    ipaddress.ip_network("192.0.2.0/24"),
    ipaddress.ip_network("198.51.100.0/24"),
    ipaddress.ip_network("203.0.113.0/24"),
    ipaddress.ip_network("2001:db8::/32"),
)

FP_A = "11:" * 31 + "11"
FP_B = "22:" * 31 + "22"


def generate_lan_mouse_pem(path, cn="muda-test"):
    """Write a self-signed ECDSA P-256 cert + key using lan-mouse's PRIVATE_KEY header quirk."""
    key = ec.generate_private_key(ec.SECP256R1())
    subject = issuer = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, cn)])
    cert = (
        x509.CertificateBuilder()
        .subject_name(subject)
        .issuer_name(issuer)
        .public_key(key.public_key())
        .serial_number(x509.random_serial_number())
        .not_valid_before(datetime.datetime(2025, 1, 1, tzinfo=datetime.timezone.utc))
        .not_valid_after(datetime.datetime(2035, 1, 1, tzinfo=datetime.timezone.utc))
        .sign(key, hashes.SHA256())
    )
    cert_pem = cert.public_bytes(serialization.Encoding.PEM)
    key_pem = key.private_bytes(
        serialization.Encoding.PEM,
        serialization.PrivateFormat.PKCS8,
        serialization.NoEncryption(),
    ).replace(b"PRIVATE KEY", b"PRIVATE_KEY")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(cert_pem + key_pem)
    return config.fingerprint(path)


def allocate_loopback_udp_ports(count):
    socks = []
    ports = []
    try:
        for _ in range(count):
            s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
            s.bind(("127.0.0.1", 0))
            socks.append(s)
            ports.append(s.getsockname()[1])
    finally:
        for s in socks:
            s.close()
    return ports


class TempEnvTestCase(unittest.TestCase):
    """Isolates every test to a temporary directory and restores os.environ afterwards."""

    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.root = self._tmp.name
        self._saved_env = dict(os.environ)
        os.environ["HOME"] = os.path.join(self.root, "home")
        os.environ["XDG_CONFIG_HOME"] = os.path.join(self.root, "config")
        os.environ["XDG_RUNTIME_DIR"] = os.path.join(self.root, "run")
        os.environ["MUDA_SHARED_INPUT_CONFIG"] = os.path.join(self.root, "config", "muda", "shared-input.toml")
        os.environ["SHARED_INPUT_LAN_MOUSE_BIN"] = os.path.join(self.root, "nonexistent-lan-mouse")
        os.environ["SHARED_INPUT_HAS_BATTERY"] = "0"
        os.environ["PATH"] = os.path.join(self.root, "empty-bin")
        for var in (
            "HYPRLAND_INSTANCE_SIGNATURE",
            "WAYLAND_DISPLAY",
            "DISPLAY",
            "XDG_SESSION_TYPE",
            "SHARED_INPUT_HYPR_DIR",
            "SHARED_INPUT_COMPOSITOR_TIMEOUT",
            "MUDA_USER_DIR",
            "MUDA_STATE_DIR",
            "MUDA_MODULES_ROOT",
            "MUDA_REPO_ROOT",
        ):
            os.environ.pop(var, None)
        os.makedirs(os.environ["XDG_CONFIG_HOME"], exist_ok=True)
        os.makedirs(os.environ["XDG_RUNTIME_DIR"], exist_ok=True)
        os.makedirs(os.environ["PATH"], exist_ok=True)
        lock_state = os.path.join(os.environ["XDG_RUNTIME_DIR"], "test-lock-state")
        with open(lock_state, "w", encoding="utf-8") as fh:
            fh.write("0\n")
        os.environ["MUDA_SHARED_INPUT_LOCK_FILE"] = lock_state

    def tearDown(self):
        os.environ.clear()
        os.environ.update(self._saved_env)
        self._tmp.cleanup()


class TestConfigAndWriter(TempEnvTestCase):
    def test_example_config_parses_and_uses_documentation_addresses(self):
        example_path = os.path.join(MOD_DIR, "config.example.toml")
        with open(example_path, "rb") as f:
            raw = tomllib.load(f)
        cfg = config.validate(raw)
        self.assertFalse(cfg["enabled"], "module must be disabled by default in config.example.toml")
        self.assertTrue(cfg["peers"], "config.example.toml must demonstrate at least one pinned peer")
        for peer in cfg["peers"]:
            self.assertNotIn("host", peer)
            self.assertNotIn("hostname", peer)
            self.assertTrue(peer["confirmed"])
            for ip_text in peer["ips"]:
                addr = ipaddress.ip_address(ip_text)
                self.assertTrue(
                    any(addr in net for net in DOC_NETWORKS),
                    "peer IP %s in config.example.toml is not an RFC 5737 / RFC 3849 documentation address" % ip_text,
                )

    def test_refuses_hostnames_for_outgoing_peers(self):
        for bad_peer in (
            {"position": "right", "host": "workstation.local", "ips": ["192.0.2.10"], "fingerprint": FP_A, "confirmed": True},
            {"position": "right", "hostname": "workstation", "ips": ["192.0.2.10"], "fingerprint": FP_A, "confirmed": True},
            {"position": "right", "ips": ["workstation.local"], "fingerprint": FP_A, "confirmed": True},
            {"position": "right", "ips": ["0.0.0.0"], "fingerprint": FP_A, "confirmed": True},
            {"position": "right", "ips": ["224.0.0.1"], "fingerprint": FP_A, "confirmed": True},
        ):
            with self.assertRaises(config.Invalid):
                config.validate({"enabled": True, "peers": [bad_peer]})

        with self.assertRaises(config.Invalid):
            pairing.peer_add("workstation.local", fp=FP_A, discovered=[])

    def test_requires_confirmed_fingerprints_and_checks_discovery_mismatch(self):
        for bad_peer in (
            {"position": "right", "ips": ["192.0.2.10"], "confirmed": True},
            {"position": "right", "ips": ["192.0.2.10"], "fingerprint": "aa:bb", "confirmed": True},
            {"position": "right", "ips": ["192.0.2.10"], "fingerprint": FP_A, "confirmed": False},
            {"position": "right", "ips": ["192.0.2.10"], "fingerprint": FP_A},
        ):
            with self.assertRaises(config.Invalid):
                config.validate({"enabled": True, "peers": [bad_peer]})

        with self.assertRaises(config.Invalid):
            pairing.peer_add("192.0.2.10", fp=None, discovered=[])

        # Spoofed mDNS announcement claiming a different fingerprint on the same IP must be rejected.
        spoofed = [{"label": "peer-spoof", "ips": ["192.0.2.10"], "port": 4242, "fingerprint": FP_B}]
        with self.assertRaises(config.Invalid):
            pairing.peer_add("192.0.2.10", fp=FP_A, discovered=spoofed)

        res, rc = pairing.peer_add("192.0.2.10,2001:db8::10", fp=FP_A, side="left", label="peer-a", discovered=[])
        self.assertEqual(rc, 0)
        self.assertTrue(res["ok"])
        loaded = config.load_settings()
        self.assertEqual(len(loaded["peers"]), 1)
        self.assertEqual(loaded["peers"][0]["ips"], ["192.0.2.10", "2001:db8::10"])
        self.assertTrue(loaded["peers"][0]["confirmed"])

        res_rm, rc_rm = pairing.peer_remove("192.0.2.10")
        self.assertEqual(rc_rm, 0)
        self.assertTrue(res_rm["ok"])
        self.assertEqual(config.load_settings()["peers"], [])

    def test_lan_mouse_render_roles_and_enabled_gate(self):
        base = {
            "enabled": True,
            "role": "both",
            "port": 4242,
            "capture_backend": "portal",
            "peers": [
                {
                    "label": "peer-a",
                    "position": "right",
                    "ips": ["192.0.2.10"],
                    "port": 4243,
                    "fingerprint": FP_A,
                    "confirmed": True,
                }
            ],
        }

        parsed_both = tomllib.loads(config.render_lan_mouse_config(base))
        self.assertEqual(parsed_both["capture_backend"], "input-capture-portal")
        self.assertEqual(parsed_both["authorized_fingerprints"], {FP_A: "peer-a"})
        self.assertEqual(len(parsed_both["clients"]), 1)
        self.assertNotIn("hostname", parsed_both["clients"][0])
        self.assertEqual(parsed_both["clients"][0]["ips"], ["192.0.2.10"])
        self.assertEqual(parsed_both["clients"][0]["port"], 4243)

        # Give-only authorizes nobody incoming.
        parsed_give = tomllib.loads(config.render_lan_mouse_config(dict(base, role="give")))
        self.assertEqual(parsed_give["authorized_fingerprints"], {})
        self.assertEqual(len(parsed_give["clients"]), 1)

        # Receive-only creates no outgoing [[clients]].
        parsed_recv = tomllib.loads(config.render_lan_mouse_config(dict(base, role="receive")))
        self.assertEqual(parsed_recv["authorized_fingerprints"], {FP_A: "peer-a"})
        self.assertNotIn("clients", parsed_recv)

        # Auto resolves from battery presence.
        os.environ["SHARED_INPUT_HAS_BATTERY"] = "1"
        self.assertEqual(config.effective_role("auto"), "give")
        os.environ["SHARED_INPUT_HAS_BATTERY"] = "0"
        self.assertEqual(config.effective_role("auto"), "receive")

        # Disabled module emits neither authorized fingerprints nor clients, and is-enabled exits 1.
        disabled_cfg = dict(base, enabled=False)
        units.do_set(disabled_cfg, restart=False)
        self.assertEqual(shared_input.main(["is-enabled"]), 1)
        parsed_off = config.read_lan_mouse_config()
        self.assertEqual(parsed_off.get("authorized_fingerprints"), {})
        self.assertNotIn("clients", parsed_off)

    def test_sync_preserves_release_bind_and_leaves_unmanaged_file_alone(self):
        cfg = {
            "enabled": True,
            "role": "both",
            "peers": [{"position": "left", "ips": ["192.0.2.11"], "fingerprint": FP_A, "confirmed": True}],
        }
        config.write_atomic(config.module_config_path(), config.render_module_config(cfg))

        # Hand-written config without muda header is left untouched by sync.
        hand_written = 'port = 9999\n[authorized_fingerprints]\n'
        config.write_atomic(config.lan_mouse_config_path(), hand_written)
        res, _ = units.do_sync()
        self.assertFalse(res["changed"])
        with open(config.lan_mouse_config_path(), "r", encoding="utf-8") as f:
            self.assertEqual(f.read(), hand_written)

        # Managed config with release_bind preserves release_bind across sync.
        managed = config.GENERATED_HEADER + '\nport = 4242\nrelease_bind = ["KeyLeftCtrl", "KeyEscape"]\n[authorized_fingerprints]\n'
        config.write_atomic(config.lan_mouse_config_path(), managed)
        res2, _ = units.do_sync()
        self.assertTrue(res2["changed"])
        parsed = config.read_lan_mouse_config()
        self.assertEqual(parsed["release_bind"], ["KeyLeftCtrl", "KeyEscape"])
        self.assertEqual(parsed["authorized_fingerprints"], {FP_A: ""})

    def test_item3_refuses_overwriting_unmanaged_lan_mouse_config(self):
        hand_written = 'port = 9999\n[[clients]]\nhostname = "manual-peer"\nposition = "left"\n'
        config.write_atomic(config.lan_mouse_config_path(), hand_written)
        valid_settings = {
            "enabled": True,
            "role": "both",
            "peers": [{"position": "right", "ips": ["192.0.2.10"], "fingerprint": FP_A, "confirmed": True}],
        }
        config.write_atomic(config.module_config_path(), config.render_module_config(valid_settings))

        # apply, set, peer add, and on must all refuse to clobber the unmanaged lan-mouse/config.toml.
        res_apply, rc_apply = units.do_apply(restart=False)
        self.assertFalse(res_apply["ok"])
        self.assertNotEqual(rc_apply, 0)

        res_set, rc_set = units.do_set(valid_settings, restart=False)
        self.assertFalse(res_set["ok"])
        self.assertNotEqual(rc_set, 0)

        res_add, rc_add = pairing.peer_add("192.0.2.20", fp=FP_B, discovered=[])
        self.assertFalse(res_add["ok"])
        self.assertNotEqual(rc_add, 0)

        # Make fake lan-mouse + systemctl binaries so do_on reaches the config check rather than failing earlier.
        for tool in ("lan-mouse", "systemctl"):
            p = os.path.join(os.environ["PATH"], tool)
            with open(p, "w", encoding="utf-8") as f:
                f.write("#!/bin/sh\nexit 0\n")
            os.chmod(p, 0o755)
        res_on, rc_on = units.do_on()
        self.assertFalse(res_on["ok"])
        self.assertNotEqual(rc_on, 0)

        with open(config.lan_mouse_config_path(), "r", encoding="utf-8") as f:
            self.assertEqual(f.read(), hand_written)

    def test_item4_off_always_stops_unit_when_config_invalid_without_rewriting(self):
        bad_toml = 'enabled = true\nbogus_unknown_key = 123\n'
        mpath = config.module_config_path()
        config.write_atomic(mpath, bad_toml)

        log_file = os.path.join(self.root, "systemctl.log")
        sc_bin = os.path.join(os.environ["PATH"], "systemctl")
        with open(sc_bin, "w", encoding="utf-8") as f:
            f.write('#!/bin/sh\nprintf "%s\\n" "$*" >> "' + log_file + '"\nexit 0\n')
        os.chmod(sc_bin, 0o755)

        res, rc = units.do_off()
        self.assertEqual(rc, 0)
        self.assertTrue(res["ok"])
        self.assertIn("configError", res)
        self.assertIn(mpath, res["message"])

        with open(log_file, "r", encoding="utf-8") as f:
            self.assertIn("--user disable --now muda-lan-mouse.service", f.read())
        with open(mpath, "r", encoding="utf-8") as f:
            self.assertEqual(f.read(), bad_toml, "off must not rewrite an invalid shared-input.toml")

    def test_item5_sync_exits_nonzero_when_write_fails_while_enabled(self):
        peer = {"position": "right", "ips": ["192.0.2.10"], "fingerprint": FP_A, "confirmed": True}
        # Start with role = "both" written to lan-mouse/config.toml.
        units.do_set({"enabled": True, "role": "both", "peers": [peer]}, restart=False)
        # Change shared-input.toml to role = "give" while lan-mouse directory becomes read-only.
        config.write_atomic(
            config.module_config_path(),
            config.render_module_config({"enabled": True, "role": "give", "peers": [peer]}),
        )
        if os.geteuid() != 0:
            lm_dir = config.lan_mouse_dir()
            os.chmod(lm_dir, 0o500)
            try:
                res, rc = units.do_sync()
                self.assertFalse(res["ok"])
                self.assertNotEqual(rc, 0, "ExecStartPre sync must exit non-zero when write fails while enabled")
            finally:
                os.chmod(lm_dir, 0o700)

        # Invalid shared-input.toml must also make sync exit non-zero.
        config.write_atomic(config.module_config_path(), "enabled = true\nbad_key = 1\n")
        res_bad, rc_bad = units.do_sync()
        self.assertFalse(res_bad["ok"])
        self.assertNotEqual(rc_bad, 0)

    def test_item10_apply_rejects_json_argument(self):
        self.assertEqual(shared_input.main(["apply", "{}"]), 2)

    def test_parse_browse_strips_hostnames_and_loopback(self):
        sample = "\n".join(
            [
                "=;wlan0;IPv4;muda-11111111;_muda-input._udp;local;secret-host.local;192.0.2.25;4242;\"fp=" + FP_A + "\" \"v=1\"",
                "=;lo;IPv4;muda-loop;_muda-input._udp;local;localhost;127.0.0.1;4242;\"fp=" + FP_B + "\" \"v=1\"",
            ]
        )
        peers = pairing.parse_browse(sample, own_fp=None)
        self.assertEqual(len(peers), 1)
        self.assertEqual(peers[0]["ips"], ["192.0.2.25"])
        self.assertEqual(peers[0]["fingerprint"], FP_A)
        self.assertNotIn("host", peers[0])
        self.assertNotIn("hostname", peers[0])


@unittest.skipUnless(wire.HAVE_CRYPTO, "python-cryptography is required")
class TestClipboardProtocol(TempEnvTestCase):
    def setUp(self):
        super().setUp()
        self.pem_a = os.path.join(self.root, "a.pem")
        self.pem_b = os.path.join(self.root, "b.pem")
        self.pem_u = os.path.join(self.root, "untrusted.pem")
        self.fp_a = generate_lan_mouse_pem(self.pem_a, "node-a")
        self.fp_b = generate_lan_mouse_pem(self.pem_b, "node-b")
        self.fp_u = generate_lan_mouse_pem(self.pem_u, "node-u")
        self.id_a = wire.Identity.load(self.pem_a)
        self.id_b = wire.Identity.load(self.pem_b)
        self.id_u = wire.Identity.load(self.pem_u)
        self.assertEqual(self.id_a.fp, self.fp_a)
        self.assertEqual(self.id_b.fp, self.fp_b)

    def test_handshake_chunked_transfer_and_packet_loss_recovery(self):
        on_the_way = []
        got_a, got_b = [], []
        addr_a = ("127.0.0.1", 47011)
        addr_b = ("127.0.0.1", 47012)

        eng_a = wire.Engine(
            self.id_a,
            {self.fp_b: "b"},
            lambda pkt, dst: on_the_way.append(("a", pkt, addr_a, dst)),
            lambda fp, blob: got_a.append((fp, clip.unpack_message(blob))),
        )
        eng_b = wire.Engine(
            self.id_b,
            {self.fp_a: "a"},
            lambda pkt, dst: on_the_way.append(("b", pkt, addr_b, dst)),
            lambda fp, blob: got_b.append((fp, clip.unpack_message(blob))),
        )

        def pump(now, drop_once=None):
            dropped = False
            while on_the_way:
                _sender, pkt, src, dst = on_the_way.pop(0)
                if drop_once is not None and not dropped and drop_once(pkt):
                    dropped = True
                    continue
                target = eng_b if dst == addr_b else eng_a
                target.datagram(pkt, src, now)

        now = 10.0
        on_the_way.append(("a", eng_a.probe_packet(), addr_a, addr_b))
        pump(now)
        self.assertIn(self.fp_b, eng_a.sessions)
        self.assertIn(self.fp_a, eng_b.sessions)

        # Multi-chunk image transfer (~45 KiB > 40 chunks) with one dropped DATA packet recovered by RTO + SACK.
        payload = os.urandom(45000)
        eng_a.broadcast(clip.pack_message("image/png", payload), now)
        pump(now, drop_once=lambda p: p[0] == wire.DATA and len(p) > 200)
        self.assertEqual(got_b, [])
        now += wire.RTO + 0.1
        eng_a.tick(now)
        pump(now)
        self.assertEqual(len(got_b), 1)
        self.assertEqual(got_b[0], (self.fp_a, ("image/png", payload)))

    def test_large_10mib_sack_transfer_is_linear_time(self):
        on_the_way = []
        got_b = []
        addr_a = ("127.0.0.1", 47031)
        addr_b = ("127.0.0.1", 47032)

        eng_a = wire.Engine(
            self.id_a,
            {self.fp_b: "b"},
            lambda pkt, dst: on_the_way.append(("a", pkt, addr_a, dst)),
            lambda *_a: None,
        )
        eng_b = wire.Engine(
            self.id_b,
            {self.fp_a: "a"},
            lambda pkt, dst: on_the_way.append(("b", pkt, addr_b, dst)),
            lambda fp, blob: got_b.append((fp, clip.unpack_message(blob))),
        )

        def pump(now):
            while on_the_way:
                _s, pkt, src, dst = on_the_way.pop(0)
                (eng_b if dst == addr_b else eng_a).datagram(pkt, src, now)

        now = 1.0
        on_the_way.append(("a", eng_a.probe_packet(), addr_a, addr_b))
        pump(now)

        big = b"x" * wire.MAX_BYTES
        t0 = time.monotonic()
        eng_a.broadcast(clip.pack_message("image/png", big), now)
        while not got_b:
            pump(now)
            if not got_b:
                now += wire.RTO
                eng_a.tick(now)
        elapsed = time.monotonic() - t0
        self.assertEqual(len(got_b), 1)
        self.assertEqual(len(got_b[0][1][1]), wire.MAX_BYTES)
        self.assertLess(elapsed, 4.0, "10 MiB transfer took %.2f s (expected O(N) SACK tracking)" % elapsed)

    def test_untrusted_peer_tampering_and_replay_rejected(self):
        on_the_way = []
        got_b = []
        addr_a = ("127.0.0.1", 47021)
        addr_b = ("127.0.0.1", 47022)
        addr_u = ("127.0.0.1", 47023)

        eng_u = wire.Engine(
            self.id_u,
            {self.fp_b: "b"},
            lambda pkt, dst: on_the_way.append((pkt, addr_u, dst)),
            lambda *_a: None,
        )
        eng_b = wire.Engine(
            self.id_b,
            {self.fp_a: "a"},
            lambda pkt, dst: on_the_way.append((pkt, addr_b, dst)),
            lambda fp, blob: got_b.append((fp, blob)),
        )

        # Untrusted probe and M1 must produce zero outgoing packets from eng_b.
        eng_b.datagram(eng_u.probe_packet(), addr_u, 1.0)
        eng_u.start_handshake(self.fp_b, addr_b, 1.0)
        m1_u, _, _ = on_the_way.pop(0)
        eng_b.datagram(m1_u, addr_u, 1.0)
        self.assertEqual(on_the_way, [])
        self.assertEqual(eng_b.sessions, {})

        # Public global IP datagrams are ignored even if carrying a trusted fingerprint.
        eng_b.datagram(bytes([wire.PROBE]) + wire.fp_bytes(self.fp_a), ("8.8.8.8", 47001), 2.0)
        self.assertEqual(on_the_way, [])

        # Establish valid session between A and B, then test AEAD tampering and replay rejection.
        sent_a = []
        eng_a = wire.Engine(
            self.id_a,
            {self.fp_b: "b"},
            lambda pkt, dst: sent_a.append((pkt, dst)),
            lambda *_a: None,
        )
        eng_b.datagram(eng_a.probe_packet(), addr_a, 3.0)
        while on_the_way or sent_a:
            while on_the_way:
                pkt, src, _dst = on_the_way.pop(0)
                eng_a.datagram(pkt, src, 3.0)
            while sent_a:
                pkt, _dst = sent_a.pop(0)
                eng_b.datagram(pkt, addr_a, 3.0)

        eng_a.broadcast(clip.pack_message("text/plain", b"secret"), 4.0)
        data_pkt, _ = sent_a.pop(0)

        # Tampered ciphertext byte must fail ChaCha20-Poly1305 authentication.
        tampered = data_pkt[:-1] + bytes([data_pkt[-1] ^ 0xFF])
        self.assertFalse(eng_b.sessions[self.fp_a].receive(tampered, 4.0))
        self.assertEqual(got_b, [])

        # Original packet succeeds once, and exact replay fails.
        self.assertTrue(eng_b.sessions[self.fp_a].receive(data_pkt, 4.0))
        self.assertEqual(len(got_b), 1)
        self.assertFalse(eng_b.sessions[self.fp_a].receive(data_pkt, 4.1))
        self.assertEqual(len(got_b), 1)

        # Counter older than high - 4096 anti-replay window is rejected even if unseen.
        sess = eng_b.sessions[self.fp_a]
        sess.high = 5000
        old_ctr = struct.pack(">Q", 100)
        fake_old = bytes([wire.DATA]) + sess.sid + old_ctr + b"\x00" * 20
        self.assertFalse(sess.receive(fake_old, 5.0))

    def test_password_manager_clipboard_types_never_sent_and_echo_guard(self):
        for types in (
            ["text/plain;charset=utf-8", "x-kde-passwordmanagerhint"],
            ["UTF8_STRING", "x-kde-passwordmanager", "text/plain"],
            ["sensitive", "text/plain"],
            ["application/x-passwordmanager-item", "text/plain"],
        ):
            self.assertEqual(clip.classify(types), "skip")

        self.assertEqual(clip.classify(["TIMESTAMP", "text/plain;charset=utf-8"]), ("text", "text/plain;charset=utf-8"))
        self.assertEqual(clip.classify(["TARGETS", "image/png"]), ("image", "image/png"))
        self.assertIsNone(clip.classify(["application/pdf"]))

        echo = clip.Echo()
        h1 = clip.content_hash("text/plain", b"alpha")
        h2 = clip.content_hash("text/plain", b"beta")
        echo.was_set(h1)
        self.assertFalse(echo.should_send(h1))
        self.assertTrue(echo.should_send(h2))
        echo.sent(h2)
        self.assertFalse(echo.should_send(h2))
        self.assertTrue(echo.should_send(h1))


@unittest.skipUnless(wire.HAVE_CRYPTO, "python-cryptography is required")
class TestCompanionLoopback(TempEnvTestCase):
    def setUp(self):
        super().setUp()
        self.pem_a = os.path.join(self.root, "node_a", "lan-mouse.pem")
        self.pem_b = os.path.join(self.root, "node_b", "lan-mouse.pem")
        self.fp_a = generate_lan_mouse_pem(self.pem_a, "node-a")
        self.fp_b = generate_lan_mouse_pem(self.pem_b, "node-b")
        self.rt_a = os.path.join(self.root, "node_a", "run")
        self.rt_b = os.path.join(self.root, "node_b", "run")
        os.makedirs(self.rt_a, exist_ok=True)
        os.makedirs(self.rt_b, exist_ok=True)
        self.cfg_a = os.path.join(self.root, "node_a", "shared-input.toml")
        self.cfg_b = os.path.join(self.root, "node_b", "shared-input.toml")

    def _write_cfg(self, path, settings):
        config.write_atomic(path, config.render_module_config(settings))

    def test_bind_only_when_enabled_and_idle_wakeups(self):
        port_a, port_b = allocate_loopback_udp_ports(2)
        peer_entry = {
            "position": "right",
            "ips": ["127.0.0.1", "::1"],
            "port": 4242,
            "clipboard_port": port_b,
            "fingerprint": self.fp_b,
            "confirmed": True,
        }

        # 1. Module disabled: no socket bound, no timers scheduled.
        self._write_cfg(self.cfg_a, {"enabled": False, "clipboard": True, "clipboard_port": port_a, "peers": [peer_entry]})
        comp = companion.Companion(
            cfg_path=self.cfg_a,
            pem_path=self.pem_a,
            runtime_dir=self.rt_a,
            dry_guard=True,
            read_clipboard_fn=lambda: None,
            write_clipboard_fn=lambda *_a: None,
            journal_cmd=None,
            revive_grace=-1,
        )
        comp.setup()
        try:
            self.assertIsNone(comp.channel.sock)
            self.assertIsNone(comp.next_timeout(100.0))

            # 2. Module enabled, clipboard disabled: still no UDP socket bound, zero periodic timers while idle.
            self._write_cfg(
                self.cfg_a,
                {"enabled": True, "clipboard": False, "clipboard_port": port_a, "guard": True, "peers": [peer_entry]},
            )
            comp.reload_config()
            self.assertIsNone(comp.channel.sock)
            self.assertIsNone(comp.next_timeout(100.0))

            # 3. Clipboard enabled with loopback peer: binds 127.0.0.1 (not 0.0.0.0) and uses exponential backoff offline.
            self._write_cfg(
                self.cfg_a,
                {"enabled": True, "clipboard": True, "clipboard_port": port_a, "guard": True, "peers": [peer_entry]},
            )
            comp.reload_config(now=100.0)
            self.assertIsNotNone(comp.channel.sock)
            self.assertEqual(comp.channel.bound, ("127.0.0.1", port_a))

            d1 = comp.next_timeout(100.0)
            self.assertAlmostEqual(d1, config.PROBE_INITIAL, places=2)
            comp.channel.probe(100.0 + d1)
            d2 = comp.next_timeout(100.0 + d1)
            self.assertAlmostEqual(d2, config.PROBE_INITIAL * 2.0, places=2)
            comp.channel.probe(100.0 + d1 + d2)
            d3 = comp.next_timeout(100.0 + d1 + d2)
            self.assertAlmostEqual(d3, config.PROBE_INITIAL * 4.0, places=2)

            # 4. Reload back to clipboard = false unbinds the socket immediately.
            self._write_cfg(
                self.cfg_a,
                {"enabled": True, "clipboard": False, "clipboard_port": port_a, "guard": True, "peers": [peer_entry]},
            )
            comp.reload_config(now=200.0)
            self.assertIsNone(comp.channel.sock)
            self.assertIsNone(comp.next_timeout(200.0))
        finally:
            comp.shutdown()

    def test_loopback_end_to_end_give_only_refuses_incoming_and_reload_keeps_session(self):
        port_a, port_b = allocate_loopback_udp_ports(2)
        clip_a = [None]
        clip_b = [None]
        pasted_a = []
        pasted_b = []

        # A starts as give-only; B starts as receive-only.
        self._write_cfg(
            self.cfg_a,
            {
                "enabled": True,
                "role": "give",
                "clipboard": True,
                "clipboard_port": port_a,
                "guard": False,
                "peers": [
                    {
                        "label": "b",
                        "position": "right",
                        "ips": ["127.0.0.1"],
                        "clipboard_port": port_b,
                        "fingerprint": self.fp_b,
                        "confirmed": True,
                    }
                ],
            },
        )
        self._write_cfg(
            self.cfg_b,
            {
                "enabled": True,
                "role": "receive",
                "clipboard": True,
                "clipboard_port": port_b,
                "guard": False,
                "peers": [
                    {
                        "label": "a",
                        "position": "left",
                        "ips": ["127.0.0.1"],
                        "clipboard_port": port_a,
                        "fingerprint": self.fp_a,
                        "confirmed": True,
                    }
                ],
            },
        )

        comp_a = companion.Companion(
            cfg_path=self.cfg_a,
            pem_path=self.pem_a,
            runtime_dir=self.rt_a,
            dry_guard=True,
            read_clipboard_fn=lambda: clip_a[0],
            write_clipboard_fn=lambda m, d: pasted_a.append((m, d)),
            journal_cmd=None,
            revive_grace=-1,
        )
        comp_b = companion.Companion(
            cfg_path=self.cfg_b,
            pem_path=self.pem_b,
            runtime_dir=self.rt_b,
            dry_guard=True,
            read_clipboard_fn=lambda: clip_b[0],
            write_clipboard_fn=lambda m, d: pasted_b.append((m, d)),
            journal_cmd=None,
            revive_grace=-1,
        )
        comp_a.setup()
        comp_b.setup()
        try:
            for _ in range(12):
                comp_a.step(max_wait=0.005)
                comp_b.step(max_wait=0.005)
                if self.fp_b in comp_a.channel.engine.sessions and self.fp_a in comp_b.channel.engine.sessions:
                    if comp_a.channel.engine.sessions[self.fp_b].confirmed and comp_b.channel.engine.sessions[self.fp_a].confirmed:
                        break

            self.assertIn(self.fp_b, comp_a.channel.engine.sessions)
            self.assertIn(self.fp_a, comp_b.channel.engine.sessions)
            sid_before = comp_a.channel.engine.sessions[self.fp_b].sid

            # A (give) -> B (receive) succeeds over loopback UDP.
            clip_a[0] = ("text/plain", b"from-giver")
            self.assertTrue(comp_a.channel.copied(time.monotonic()))
            for _ in range(6):
                comp_b.step(max_wait=0.005)
                comp_a.step(max_wait=0.005)
            self.assertEqual(pasted_b, [("text/plain", b"from-giver")])

            # Item 6: B (role = "receive") must NOT send local clipboard contents at all.
            self.assertIsNone(comp_b.channel.watch)
            clip_b[0] = ("text/plain", b"secret-on-receiver")
            self.assertFalse(comp_b.channel.copied(time.monotonic()), "receive-only role must not broadcast local clipboard")
            for _ in range(4):
                comp_a.step(max_wait=0.005)
                comp_b.step(max_wait=0.005)
            self.assertEqual(pasted_a, [])

            # Reload B to role = "both" so B transmits over UDP, while A is still role = "give":
            # A (give) MUST refuse incoming clipboard packets on arrival.
            cfg_b_both = config.load_settings(self.cfg_b)
            cfg_b_both["role"] = "both"
            self._write_cfg(self.cfg_b, cfg_b_both)
            self.assertTrue(comp_b.reload_config())

            clip_b[0] = ("text/plain", b"injected-while-a-is-give")
            self.assertTrue(comp_b.channel.copied(time.monotonic()))
            for _ in range(6):
                comp_a.step(max_wait=0.005)
                comp_b.step(max_wait=0.005)
            self.assertEqual(pasted_a, [], "give-only machine must refuse incoming clipboard data")

            # Reload A in-place to role = "both": session stays alive (same sid) and B -> A now works.
            cfg_a_both = config.load_settings(self.cfg_a)
            cfg_a_both["role"] = "both"
            self._write_cfg(self.cfg_a, cfg_a_both)
            self.assertTrue(comp_a.reload_config())
            self.assertEqual(comp_a.channel.engine.sessions[self.fp_b].sid, sid_before)

            clip_b[0] = ("text/plain", b"allowed-after-reload")
            self.assertTrue(comp_b.channel.copied(time.monotonic()))
            for _ in range(6):
                comp_a.step(max_wait=0.005)
                comp_b.step(max_wait=0.005)
            self.assertEqual(pasted_a, [("text/plain", b"allowed-after-reload")])
        finally:
            comp_a.shutdown()
            comp_b.shutdown()

    def test_item1_read_clipboard_timeout_and_post_read_password_recheck(self):
        os.environ["SHARED_INPUT_CLIP_TIMEOUT"] = "0.2"
        mode_file = os.path.join(self.root, "wl_mode.txt")
        count_file = os.path.join(self.root, "wl_count.txt")
        wl_paste = os.path.join(os.environ["PATH"], "wl-paste")
        script = "\n".join(
            [
                "#!" + sys.executable,
                "import os, sys, time",
                "mode = open(" + repr(mode_file) + ").read().strip()",
                "if '--list-types' in sys.argv:",
                "    n = int(open(" + repr(count_file) + ").read()) if os.path.exists(" + repr(count_file) + ") else 0",
                "    open(" + repr(count_file) + ", 'w').write(str(n + 1))",
                "    if mode == 'flip' and n >= 1:",
                "        sys.stdout.write('text/plain\\nx-kde-passwordmanagerhint\\n')",
                "    else:",
                "        sys.stdout.write('text/plain\\n')",
                "    sys.exit(0)",
                "if mode == 'hang':",
                "    time.sleep(10)",
                "sys.stdout.write('clipboard-payload')",
            ]
        )
        with open(wl_paste, "w", encoding="utf-8") as f:
            f.write(script + "\n")
        os.chmod(wl_paste, 0o755)

        self._write_cfg(self.cfg_a, {"enabled": False})
        comp = companion.Companion(
            cfg_path=self.cfg_a,
            pem_path=self.pem_a,
            runtime_dir=self.rt_a,
            dry_guard=True,
            journal_cmd=None,
            revive_grace=-1,
        )

        # 1a. Hanging clipboard owner must time out quickly without blocking the daemon.
        with open(mode_file, "w", encoding="utf-8") as f:
            f.write("hang")
        t0 = time.monotonic()
        self.assertIsNone(channel.read_clipboard(comp.cfg, comp.channel.env))
        self.assertLess(time.monotonic() - t0, 1.5)

        # 1b. Clipboard changing to a password manager entry between first --list-types and completion is dropped.
        if os.path.exists(count_file):
            os.unlink(count_file)
        with open(mode_file, "w", encoding="utf-8") as f:
            f.write("flip")
        self.assertIsNone(channel.read_clipboard(comp.cfg, comp.channel.env))

        # 1c. Stable non-sensitive clipboard succeeds.
        if os.path.exists(count_file):
            os.unlink(count_file)
        with open(mode_file, "w", encoding="utf-8") as f:
            f.write("ok")
        self.assertEqual(channel.read_clipboard(comp.cfg, comp.channel.env), ("text/plain", b"clipboard-payload"))

    def test_item2_clipboard_failure_keeps_guard_and_revive_up_and_retries(self):
        port_a, port_b = allocate_loopback_udp_ports(2)
        peer = {
            "position": "right",
            "ips": ["127.0.0.1"],
            "clipboard_port": port_b,
            "fingerprint": self.fp_b,
            "confirmed": True,
        }
        self._write_cfg(
            self.cfg_a,
            {"enabled": True, "role": "both", "clipboard": True, "clipboard_port": port_a, "guard": True, "peers": [peer]},
        )

        # Case 2a: wl-clipboard missing in empty PATH -> setup() must NOT raise, guard still works.
        comp_missing = companion.Companion(
            cfg_path=self.cfg_a,
            pem_path=self.pem_a,
            runtime_dir=self.rt_a,
            dry_guard=True,
            journal_cmd=None,
            revive_grace=-1,
        )
        comp_missing.setup()
        try:
            self.assertIsNone(comp_missing.channel.sock)
            self.assertIsNotNone(comp_missing.channel.again.due)
            comp_missing.feed_journal_lines(["lan_mouse::service] entering client 0 ..."], time.monotonic())
            self.assertTrue(comp_missing.guard.captured)
        finally:
            comp_missing.shutdown()

        # Case 2b: UDP port already taken -> setup() logs and backs off; freeing the port recovers on retry.
        blocker = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        blocker.bind(("127.0.0.1", port_a))
        comp_busy = companion.Companion(
            cfg_path=self.cfg_a,
            pem_path=self.pem_a,
            runtime_dir=self.rt_a,
            dry_guard=True,
            read_clipboard_fn=lambda: None,
            write_clipboard_fn=lambda *_a: None,
            journal_cmd=None,
            revive_grace=-1,
        )
        try:
            comp_busy.setup()
            self.assertIsNone(comp_busy.channel.sock)
            self.assertIsNotNone(comp_busy.channel.again.due)
            comp_busy.feed_journal_lines(["lan_mouse::service] entering client 0 ..."], time.monotonic())
            self.assertTrue(comp_busy.guard.captured)

            blocker.close()
            blocker = None
            comp_busy.sync(comp_busy.channel.again.due + 0.01)
            self.assertIsNotNone(comp_busy.channel.sock)
            self.assertEqual(comp_busy.channel.bound, ("127.0.0.1", port_a))
        finally:
            if blocker is not None:
                blocker.close()
            comp_busy.shutdown()

    def test_damaged_or_unsupported_pem_logs_once_keeps_guard_up_and_recovers(self):
        port_a, port_b = allocate_loopback_udp_ports(2)
        bad_pem = os.path.join(self.root, "node_a", "damaged.pem")
        with open(bad_pem, "wb") as f:
            f.write(b"-----BEGIN CERTIFICATE-----\nhalf-written-corrupt")

        peer = {
            "position": "right",
            "ips": ["127.0.0.1"],
            "clipboard_port": port_b,
            "fingerprint": self.fp_b,
            "confirmed": True,
        }
        self._write_cfg(
            self.cfg_a,
            {"enabled": True, "role": "both", "clipboard": True, "clipboard_port": port_a, "guard": True, "peers": [peer]},
        )

        comp = companion.Companion(
            cfg_path=self.cfg_a,
            pem_path=bad_pem,
            runtime_dir=self.rt_a,
            dry_guard=True,
            read_clipboard_fn=lambda: None,
            write_clipboard_fn=lambda *_a: None,
            journal_cmd=None,
            revive_grace=-1,
        )
        err_buf = io.StringIO()
        try:
            with redirect_stderr(err_buf):
                comp.setup()
                self.assertIsNone(comp.key.ident)
                self.assertIsNone(comp.channel.sock)
                self.assertIsNotNone(comp.key.again.due)

                # Guard continues working while lan-mouse.pem is damaged.
                comp.feed_journal_lines(["lan_mouse::service] entering client 0 ..."], time.monotonic())
                self.assertTrue(comp.guard.captured)

                # Second retry with the same damaged PEM backs off further without repeating the log line.
                t1 = comp.key.again.due + 0.01
                comp.sync(t1)
                pem_logs = [ln for ln in err_buf.getvalue().splitlines() if "cannot load lan-mouse.pem" in ln]
                self.assertEqual(len(pem_logs), 1)
                self.assertGreater(comp.key.again.due - t1, config.PROBE_INITIAL)

                # Replace with an unsupported (Ed25519) key: caught as UnsupportedAlgorithm, guard stays up.
                ed_key = ed25519.Ed25519PrivateKey.generate()
                ed_pem = ed_key.private_bytes(
                    serialization.Encoding.PEM,
                    serialization.PrivateFormat.PKCS8,
                    serialization.NoEncryption(),
                )
                with open(bad_pem, "wb") as f:
                    f.write(ed_pem)
                t2 = comp.key.again.due + 0.01
                comp.sync(t2)
                self.assertIsNone(comp.key.ident)
                self.assertIsNone(comp.channel.sock)
                self.assertTrue(comp.guard.captured)
                pem_logs_after_ed = [ln for ln in err_buf.getvalue().splitlines() if "cannot load lan-mouse.pem" in ln]
                self.assertEqual(len(pem_logs_after_ed), 2)

                # Replace with a valid ECDSA P-256 lan-mouse.pem -> recovers and binds UDP on next backoff tick.
                valid_fp = generate_lan_mouse_pem(bad_pem, "recovered")
                t3 = comp.key.again.due + 0.01
                comp.sync(t3)
                self.assertIsNotNone(comp.key.ident)
                self.assertEqual(comp.key.ident.fp, valid_fp)
                self.assertIsNotNone(comp.channel.sock)
                self.assertIsNone(comp.key.again.due)
        finally:
            comp.shutdown()


class TestGuardAndRevive(TempEnvTestCase):
    def test_eviocgkey_bitmap_decoder_excludes_mouse_buttons(self):
        size = held.KEY_MAX // 8 + 1
        buf = bytearray(size)
        # Set KEY_LEFTCTRL (29), KEY_LEFTSHIFT (42), KEY_LEFTMETA (125), and BTN_LEFT (0x110 = 272).
        for code in (29, 42, 125, 0x110):
            buf[code // 8] |= 1 << (code % 8)
        self.assertEqual(held.codes_in_bitmap(buf), [29, 42, 125])

    def test_guard_releases_held_keys_manages_submap_nudges_barrier_and_idles(self):
        held_file = os.path.join(self.root, "held.txt")
        with open(held_file, "w", encoding="utf-8") as f:
            f.write("29 125\n")
        os.environ["SHARED_INPUT_GUARD_HELD"] = held_file

        state = {"submap": "custom_mode", "cursor": "1919, 540", "pid": "4321"}
        dispatched = []
        monitors_json = json.dumps(
            [
                None,
                {"name": "OFF-1", "disabled": True, "x": 0, "y": 0, "width": 1920, "height": 1080, "scale": 1},
                {"name": "DP-1", "x": 0, "y": 0, "width": 3840, "height": 2160, "scale": 2.0, "transform": 0},
            ]
        )

        def fake_sh(cmd, timeout=3):
            if cmd == ["hyprctl", "submap"]:
                return 0, state["submap"] + "\n"
            if cmd == ["hyprctl", "cursorpos"]:
                return 0, state["cursor"] + "\n"
            if cmd == ["hyprctl", "monitors", "-j"]:
                return 0, monitors_json
            if cmd[:3] == ["systemctl", "--user", "show"]:
                return 0, state["pid"] + "\n"
            if cmd[:2] == ["hyprctl", "dispatch"]:
                expr = cmd[2]
                dispatched.append(expr)
                if expr.startswith("hl.dsp.submap("):
                    if '"sharedinput"' in expr:
                        state["submap"] = "sharedinput"
                    elif '"custom_mode"' in expr:
                        state["submap"] = "custom_mode"
                    elif '"reset"' in expr:
                        state["submap"] = "default"
                return 0, "ok\n"
            return 1, ""

        state_file = os.path.join(self.root, "guard.json")
        guard = held.Guard(dry=False, sh_fn=fake_sh, boot_ahead_fn=lambda: 0.0, state_file=state_file)

        # Idle before capture: zero scheduled wakeups.
        self.assertIsNone(guard.next_deadline(10.0))

        # Feed portal barrier setup + activation line.
        guard.lines(
            [
                "[input-capture] New SetPointerBarriers request",
                "forwarding barrier 1 as logical coords [1920, 0] [1920, 1080]",
                "[input-capture] activate, activationId 7",
            ],
            now=10.0,
        )
        self.assertTrue(guard.captured)
        self.assertEqual(state["submap"], "sharedinput")
        # evdev 29 -> XKB code:37, evdev 125 -> XKB code:133
        self.assertIn('hl.dsp.send_key_state({ mods = "", key = "code:37", state = "up" })', dispatched)
        self.assertIn('hl.dsp.send_key_state({ mods = "", key = "code:133", state = "up" })', dispatched)

        # Release capture: restores previous submap ("custom_mode") and schedules one-shot barrier nudge.
        guard.lines(["[input-capture] New Release request"], now=11.0)
        self.assertFalse(guard.captured)
        self.assertEqual(state["submap"], "custom_mode")
        self.assertIsNotNone(guard.next_deadline(11.0))

        guard.tick(11.0 + held.NUDGE_DELAY + 0.01)
        self.assertIn("hl.dsp.cursor.move({ x = 1896, y = 540 })", dispatched)
        # Back to completely idle: next_deadline is None.
        self.assertIsNone(guard.next_deadline(12.0))

        # Bounce right after remote peer enters this device is ignored.
        guard.lines(["lan_mouse::emulation] releasing capture: 192.0.2.10:4242 entered this device"], now=20.0)
        guard.lines(["[input-capture] activate, activationId 8"], now=20.2)
        self.assertFalse(guard.captured)
        guard.lines(["[input-capture] New Release request"], now=20.25)
        self.assertEqual(guard.bounces, 1)

    def test_reviver_backoff_reenable_restart_and_portal_cycle(self):
        portal_up = [False]
        enable_ok = [True]
        calls = []

        def fake_sh(cmd, timeout=10):
            calls.append(list(cmd))
            if cmd[:2] == ["busctl", "--user"]:
                return (0 if portal_up[0] else 1), ""
            if cmd == ["lan-mouse", "cli", "enable-capture"]:
                return (0 if enable_ok[0] else 1), ""
            if cmd == ["lan-mouse", "cli", "list"]:
                return 0, "id 0: 192.0.2.10:4242 (right) active: true, ips: [192.0.2.10]\n"
            if cmd[:3] == ["lan-mouse", "cli", "deactivate"]:
                return 0, ""
            if cmd[:3] == ["lan-mouse", "cli", "activate"]:
                return 0, ""
            if cmd[:2] == ["systemctl", "--user"]:
                return 0, ""
            return 1, ""

        rev = alive.Reviver(
            now=0.0,
            settle=20.0,
            backoff=5.0,
            backoff_max=60.0,
            portal_settle=3.0,
            pause=1.0,
            grace=-1,
            sh_fn=fake_sh,
            disabled_fn=lambda: set(),
        )
        self.assertIsNone(rev.next_deadline(0.0))

        # Capture exits while portal is down -> exponential backoff 5 s, 10 s.
        rev.line("lan_mouse: input capture exited: broken pipe", now=10.0)
        rev.tick(10.0)
        self.assertAlmostEqual(rev.next_deadline(10.0), 5.0)
        rev.tick(15.0)
        self.assertAlmostEqual(rev.next_deadline(15.0), 10.0)

        # Portal comes back -> gentle enable-capture succeeds and idle deadline returns to None.
        portal_up[0] = True
        rev.tick(25.0)
        self.assertIn(["lan-mouse", "cli", "enable-capture"], calls)
        self.assertIsNone(rev.next_deadline(25.0))

        # Immediate second exit within settle window restarts muda-lan-mouse.service.
        rev.line("lan_mouse: input capture exited: broken pipe", now=30.0)
        rev.tick(35.0)
        self.assertIn(["systemctl", "--user", "--no-block", "restart", "muda-lan-mouse.service"], calls)
        self.assertIsNone(rev.next_deadline(35.0))

        # Portal restart cycles active client non-blockingly (deactivate -> 1 s pause -> activate -> idle None).
        calls.clear()
        rev.line("[input-capture] init successful", now=50.0)
        self.assertAlmostEqual(rev.next_deadline(50.0), 3.0)
        rev.tick(53.0)
        self.assertIn(["lan-mouse", "cli", "deactivate", "0"], calls)
        self.assertNotIn(["lan-mouse", "cli", "activate", "0"], calls)
        self.assertAlmostEqual(rev.next_deadline(53.0), 1.0)
        rev.tick(54.0)
        self.assertIn(["lan-mouse", "cli", "activate", "0"], calls)
        self.assertIsNone(rev.next_deadline(54.0))

    def test_disabled_parts_reads_temp_unix_socket(self):
        sock_path = os.path.join(self.root, "lm.sock")
        srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        srv.bind(sock_path)
        srv.listen(1)

        def serve_once():
            conn, _ = srv.accept()
            try:
                conn.sendall(b'{"CaptureStatus":"Disabled"}\n{"EmulationStatus":"Enabled"}\n')
            finally:
                conn.close()

        t = threading.Thread(target=serve_once, daemon=True)
        t.start()
        try:
            self.assertEqual(alive.disabled_parts(sock_path=sock_path, wait=1.0), {"capture"})
            t.join(timeout=1.0)
        finally:
            srv.close()
        # Closed / missing socket returns empty set cleanly without raising.
        self.assertEqual(alive.disabled_parts(sock_path=sock_path + ".missing", wait=0.1), set())

    def test_announcer_uses_neutral_fp_label_and_exponential_backoff_without_polling(self):
        spawned = []

        class FakeProc:
            def __init__(self, cmd):
                self.cmd = cmd
                self.dead = False

            def poll(self):
                return 1 if self.dead else None

            def terminate(self):
                self.dead = True

            def wait(self, timeout=None):
                return 0

            def kill(self):
                self.dead = True

        def fake_popen(cmd, **_kw):
            p = FakeProc(cmd)
            spawned.append(p)
            return p

        ann = announce.Announcer(popen_fn=fake_popen, have_fn=lambda name: name == "avahi-publish")
        self.assertEqual(ann.label_for(FP_A), "muda-11111111")

        # Disabled -> spawns nothing, deadline is None.
        ann.sync(False, 4242, FP_A, now=1.0)
        self.assertEqual(spawned, [])
        self.assertIsNone(ann.next_deadline(1.0))

        # Enabled -> spawns avahi-publish once, steady-state deadline is None (zero polling).
        ann.sync(True, 4242, FP_A, now=2.0)
        self.assertEqual(len(spawned), 1)
        self.assertEqual(
            spawned[0].cmd,
            ["avahi-publish", "-s", "muda-11111111", "_muda-input._udp", "4242", "fp=" + FP_A, "v=1"],
        )
        self.assertIsNone(ann.next_deadline(2.0))

        # Unexpected child exit schedules exponential backoff instead of tight respawning.
        spawned[0].dead = True
        ann.sync(True, 4242, FP_A, now=10.0)
        self.assertEqual(len(spawned), 1)
        self.assertAlmostEqual(ann.next_deadline(10.0), announce.ANNOUNCE_BACKOFF_INITIAL)
        ann.sync(True, 4242, FP_A, now=10.0 + announce.ANNOUNCE_BACKOFF_INITIAL)
        self.assertEqual(len(spawned), 2)
        self.assertIsNone(ann.next_deadline(16.0))
        ann.stop()
        self.assertTrue(spawned[1].dead)

    def test_item7_reviver_persists_restart_backoff_across_companion_restarts(self):
        state_file = os.path.join(self.root, "revive-state.json")
        restarts = []

        def fake_sh(cmd, timeout=10):
            if cmd[:2] == ["busctl", "--user"]:
                return 0, ""
            if cmd == ["lan-mouse", "cli", "enable-capture"]:
                return 0, ""
            if cmd[:2] == ["systemctl", "--user"]:
                restarts.append(now_box[0])
                return 0, ""
            return 1, ""

        def make_rev(t):
            return alive.Reviver(
                now=t,
                settle=20.0,
                backoff=5.0,
                backoff_max=60.0,
                restart_max=300.0,
                grace=-1,
                sh_fn=fake_sh,
                disabled_fn=lambda: set(),
                state_file=state_file,
            )

        # Simulate 600 s where capture drops 5 s after every start and 5 s after every gentle re-enable,
        # and each systemctl restart destroys the companion and creates a fresh Reviver instance.
        now_box = [0.0]
        rev = make_rev(0.0)
        next_drop = 5.0
        while now_box[0] < 600.0:
            t = now_box[0]
            if next_drop is not None and t >= next_drop:
                next_drop = None
                rev.line("lan_mouse: input capture exited", now=t)
            prev_restarts = len(restarts)
            prev_revived = rev.revived.get("capture")
            res = rev.tick(t)
            if res == "restart" or len(restarts) > prev_restarts:
                rev = make_rev(t)
                next_drop = t + 5.0
            elif rev.revived.get("capture") != prev_revived:
                next_drop = t + 5.0
            dl = rev.next_deadline(t)
            candidates = [x for x in (next_drop, (t + max(0.5, dl)) if dl is not None else None) if x is not None]
            now_box[0] = min(candidates) if candidates else (t + 5.0)

        self.assertLessEqual(len(restarts), 8, "expected exponential backoff across restarts, got %d" % len(restarts))
        self.assertGreaterEqual(len(restarts), 5)
        with open(state_file, "r", encoding="utf-8") as f:
            saved = json.load(f)
        self.assertEqual(saved["restart_delay"], 300.0)

    def test_item8_announcer_immediate_exit_backs_off_until_stable(self):
        spawned = []

        class ShortProc:
            def __init__(self, alive):
                self.dead = not alive

            def poll(self):
                return 1 if self.dead else None

            def terminate(self):
                self.dead = True

            def wait(self, timeout=None):
                return 0

            def kill(self):
                self.dead = True

        stay_alive = [False]

        def fake_popen(cmd, **_kw):
            p = ShortProc(alive=stay_alive[0])
            spawned.append(p)
            return p

        ann = announce.Announcer(
            popen_fn=fake_popen,
            have_fn=lambda name: name == "avahi-publish",
            stable_s=60.0,
        )
        t = 0.0
        while t <= 600.0:
            ann.sync(True, 4242, FP_A, now=t)
            if ann.proc is not None and not stay_alive[0]:
                ann.proc.dead = True
                t += 0.1
                ann.sync(True, 4242, FP_A, now=t)
            dl = ann.next_deadline(t)
            t += dl if dl is not None and dl > 0 else 1.0

        self.assertLessEqual(len(spawned), 8, "immediate exit must back off exponentially, got %d spawns" % len(spawned))
        self.assertEqual(ann.again.delay, announce.ANNOUNCE_BACKOFF_MAX)

        # Once avahi-publish stays alive past stable_s (60 s), backoff resets to initial (5 s).
        stay_alive[0] = True
        ann.sync(True, 4242, FP_A, now=1000.0)
        ann.sync(True, 4242, FP_A, now=1065.0)
        self.assertEqual(ann.again.delay, announce.ANNOUNCE_BACKOFF_INITIAL)
        ann.stop()

    def test_item9_journal_eof_resets_captured_guard_and_reopens_with_backoff(self):
        run_counter = os.path.join(self.root, "jcount.txt")
        fake_journal = os.path.join(self.root, "fake_journal.py")
        with open(fake_journal, "w", encoding="utf-8") as f:
            f.write(
                "\n".join(
                    [
                        "#!" + sys.executable,
                        "import os, sys, time",
                        "p = " + repr(run_counter),
                        "n = int(open(p).read()) if os.path.exists(p) else 0",
                        "open(p, 'w').write(str(n + 1))",
                        "if n == 0:",
                        "    sys.stdout.write('lan_mouse::service] entering client 0 ...\\n')",
                        "    sys.stdout.flush()",
                        "    sys.exit(0)",
                        "time.sleep(30)",
                    ]
                )
                + "\n"
            )
        os.chmod(fake_journal, 0o755)

        cfg_path = os.path.join(self.root, "j.toml")
        rt_dir = os.path.join(self.root, "jrun")
        os.makedirs(rt_dir, exist_ok=True)
        peer = {"position": "right", "ips": ["127.0.0.1"], "fingerprint": FP_A, "confirmed": True}
        config.write_atomic(
            cfg_path,
            config.render_module_config({"enabled": True, "clipboard": False, "guard": True, "peers": [peer]}),
        )

        submap = ["default"]
        submap_history = []

        def fake_guard_sh(cmd, timeout=3):
            if cmd == ["hyprctl", "submap"]:
                return 0, submap[0] + "\n"
            if cmd[:2] == ["hyprctl", "dispatch"] and "hl.dsp.submap(" in cmd[2]:
                if '"sharedinput"' in cmd[2]:
                    submap[0] = "sharedinput"
                    submap_history.append("sharedinput")
                else:
                    submap[0] = "default"
                    submap_history.append("reset")
                return 0, "ok\n"
            if cmd[:3] == ["systemctl", "--user", "show"]:
                return 0, "1234\n"
            return 0, ""

        comp = companion.Companion(
            cfg_path=cfg_path,
            runtime_dir=rt_dir,
            dry_guard=False,
            journal_cmd=[sys.executable, fake_journal],
            revive_grace=-1,
            guard_sh_fn=fake_guard_sh,
            guard_held_fn=lambda: [],
        )
        comp.journal.again.delay = 0.05
        comp.setup()
        try:
            # Drain run #1 output (entering client 0) and subsequent EOF.
            for _ in range(25):
                comp.step(max_wait=0.1)
                if comp.journal.proc is None:
                    break

            self.assertIsNone(comp.journal.proc)
            self.assertEqual(submap_history, ["sharedinput", "reset"])
            self.assertFalse(comp.guard.captured, "guard must reset capture when journal stream ends")
            self.assertEqual(submap[0], "default", "sharedinput submap must be left on journal EOF")
            self.assertIsNotNone(comp.journal.again.due)

            with open(os.path.join(rt_dir, "muda-shared-input.json"), "r", encoding="utf-8") as f:
                st_down = json.load(f)
            self.assertFalse(st_down["guardActive"])

            # Wait past the short backoff so step() reopens journalctl (run #2 stays alive).
            time.sleep(0.08)
            comp.step(max_wait=0.05)
            self.assertIsNotNone(comp.journal.proc)
            with open(os.path.join(rt_dir, "muda-shared-input.json"), "r", encoding="utf-8") as f:
                st_up = json.load(f)
            self.assertTrue(st_up["guardActive"])
        finally:
            comp.shutdown()


class FakeHyprCompositor:
    """Fake Hyprland .socket.sock Unix domain server supporting answering, hung, and crashed states."""

    def __init__(self, runtime_dir, signature, mode="answer"):
        self.runtime_dir = runtime_dir
        self.signature = signature
        self.mode = mode  # "answer" | "hang"
        self.sock_dir = os.path.join(runtime_dir, "hypr", signature)
        self.sock_path = os.path.join(self.sock_dir, ".socket.sock")
        self._srv = None
        self._thread = None
        self._stopping = False

    def start(self):
        os.makedirs(self.sock_dir, exist_ok=True)
        if os.path.exists(self.sock_path):
            os.unlink(self.sock_path)
        srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        srv.bind(self.sock_path)
        srv.listen(8)
        srv.settimeout(0.1)
        self._srv = srv
        self._stopping = False
        self._thread = threading.Thread(target=self._run, daemon=True)
        self._thread.start()
        return self

    def _run(self):
        while not self._stopping:
            try:
                conn, _ = self._srv.accept()
            except socket.timeout:
                continue
            except OSError:
                break
            try:
                conn.settimeout(0.5)
                try:
                    _req = conn.recv(128)
                except OSError:
                    pass
                if self.mode == "hang":
                    deadline = time.monotonic() + 1.0
                    while not self._stopping and time.monotonic() < deadline:
                        time.sleep(0.02)
                else:
                    conn.sendall(('{"instance":"%s"}\n' % self.signature).encode("utf-8"))
            except OSError:
                pass
            finally:
                try:
                    conn.close()
                except OSError:
                    pass

    def stop(self, leave_stale_file=False):
        self._stopping = True
        if self._srv is not None:
            try:
                self._srv.close()
            except OSError:
                pass
            self._srv = None
        if self._thread is not None:
            self._thread.join(timeout=1.0)
            self._thread = None
        if not leave_stale_file and os.path.exists(self.sock_path):
            try:
                os.unlink(self.sock_path)
            except OSError:
                pass


def install_standin_systemctl(bin_dir, state_file):
    """Install a stateful stand-in `systemctl` plus dummy `lan-mouse` and `wl-paste` binaries in bin_dir."""
    real_sys_path = os.environ.get("PATH", "")
    # Symlink bash and python3 from standard locations so hook scripts run cleanly with isolated PATH.
    for tool, candidates in (
        ("python3", [sys.executable, "/usr/bin/python3"]),
        ("bash", ["/usr/bin/bash", "/bin/bash"]),
    ):
        dst = os.path.join(bin_dir, tool)
        if not os.path.exists(dst):
            src = next((c for c in candidates if c and os.path.exists(c)), None)
            if src:
                os.symlink(src, dst)

    for dummy in ("lan-mouse", "wl-paste"):
        p = os.path.join(bin_dir, dummy)
        with open(p, "w", encoding="utf-8") as f:
            f.write("#!/usr/bin/bash\nexit 0\n")
        os.chmod(p, 0o755)

    sc_path = os.path.join(bin_dir, "systemctl")
    script = "\n".join(
        [
            "#!" + sys.executable,
            "import json, os, sys",
            "STATE = " + repr(state_file),
            "if os.path.exists(STATE):",
            "    st = json.load(open(STATE, 'r', encoding='utf-8'))",
            "else:",
            "    st = {'enabled': {}, 'active': {}, 'restarts': 0, 'stuck_active': False, 'env': {}, 'log': []}",
            "args = [a for a in sys.argv[1:] if a not in ('--user', '--no-block')]",
            "st['log'].append(args)",
            "cmd = args[0] if args else ''",
            "rest = args[1:]",
            "now_flag = '--now' in rest",
            "units = [x for x in rest if not x.startswith('-')]",
            "unit = units[0] if units else ''",
            "rc = 0",
            "if cmd == 'show-environment':",
            "    for k, v in sorted((st.get('env') or {}).items()):",
            "        sys.stdout.write(f'{k}={v}\\n')",
            "elif cmd == 'is-enabled':",
            "    rc = 0 if st['enabled'].get(unit) else 1",
            "elif cmd == 'is-active':",
            "    rc = 0 if st['active'].get(unit) else 3",
            "elif cmd == 'enable':",
            "    if st.get('fail_enable'):",
            "        sys.stderr.write('simulated enable failure\\n')",
            "        rc = 1",
            "    else:",
            "        st['enabled'][unit] = True",
            "        if now_flag:",
            "            st['active'][unit] = True",
            "            if unit == 'muda-lan-mouse.service':",
            "                st['active']['muda-shared-input.service'] = True",
            "elif cmd == 'disable':",
            "    if not st.get('stuck_active'):",
            "        st['enabled'][unit] = False",
            "        if now_flag:",
            "            st['active'][unit] = False",
            "            if unit == 'muda-lan-mouse.service':",
            "                st['active']['muda-shared-input.service'] = False",
            "elif cmd == 'start':",
            "    st['active'][unit] = True",
            "elif cmd == 'stop':",
            "    if not st.get('stuck_active'):",
            "        st['active'][unit] = False",
            "elif cmd == 'restart':",
            "    st['active'][unit] = True",
            "    st['restarts'] = int(st.get('restarts', 0)) + 1",
            "with open(STATE, 'w', encoding='utf-8') as fh:",
            "    json.dump(st, fh)",
            "sys.exit(rc)",
        ]
    )
    with open(sc_path, "w", encoding="utf-8") as f:
        f.write(script + "\n")
    os.chmod(sc_path, 0o755)
    _ = real_sys_path
    return sc_path


class TestModuleLifecycleWithStandInSystemctl(TempEnvTestCase):
    """End-to-end test of modules/shared-input under shell/profiles/modules_engine.py with stand-in systemctl."""

    def setUp(self):
        super().setUp()
        self.sc_state = os.path.join(self.root, "systemctl-state.json")
        self.bin_dir = os.environ["PATH"]
        install_standin_systemctl(self.bin_dir, self.sc_state)
        os.environ["MUDA_REPO_ROOT"] = REPO_ROOT
        os.environ["MUDA_MODULES_ROOT"] = os.path.join(REPO_ROOT, "modules")
        os.environ["MUDA_USER_DIR"] = os.path.join(self.root, "config", "muda")
        os.environ["MUDA_STATE_DIR"] = os.path.join(self.root, "state", "muda")
        os.environ["HYPRLAND_INSTANCE_SIGNATURE"] = "sig_mod_1"
        os.environ["XDG_SESSION_TYPE"] = "wayland"
        os.environ["SHARED_INPUT_COMPOSITOR_TIMEOUT"] = "0.2"
        self.fake_comp = FakeHyprCompositor(os.environ["XDG_RUNTIME_DIR"], "sig_mod_1").start()

    def tearDown(self):
        self.fake_comp.stop()
        super().tearDown()

    def _read_sc(self):
        if not os.path.exists(self.sc_state):
            return {"enabled": {}, "active": {}, "restarts": 0, "log": []}
        with open(self.sc_state, "r", encoding="utf-8") as f:
            return json.load(f)

    def _write_sc(self, doc):
        with open(self.sc_state, "w", encoding="utf-8") as f:
            json.dump(doc, f)

    def _module_entry(self, run_checks=True):
        state, warnings = modules_engine.load_state(quarantine=False)
        mods, _notices = modules_engine.build_module_list(state, warnings, run_checks=run_checks)
        return next(m for m in mods if m["name"] == "shared-input")

    def test_manifest_needs_enable_settings_sync_check_and_verified_undo(self):
        # 1. Missing wl-paste / lan-mouse marks needs missing and blocks enable.
        wl_bin = os.path.join(self.bin_dir, "wl-paste")
        os.unlink(wl_bin)
        entry_missing = self._module_entry(run_checks=False)
        self.assertEqual(entry_missing["state"], "off")
        self.assertIn("wl-paste", entry_missing["missingNeeds"])
        res_need = modules_engine.cmd_enable("shared-input", False, modules_engine.Worn("windows", "dark", {}))
        self.assertFalse(res_need["ok"])
        self.assertIn("wl-paste", res_need["error"])

        # Restore wl-paste binary.
        with open(wl_bin, "w", encoding="utf-8") as f:
            f.write("#!/usr/bin/bash\nexit 0\n")
        os.chmod(wl_bin, 0o755)

        # 2. Enable with no confirmed peer fails with clear reason and leaves units off.
        res_nopeer = modules_engine.cmd_enable("shared-input", False, modules_engine.Worn("windows", "dark", {}))
        self.assertFalse(res_nopeer["ok"])
        self.assertIn("no confirmed peer", res_nopeer["error"])
        self.assertFalse(self._read_sc()["active"].get("muda-lan-mouse.service", False))
        self.assertEqual(self._module_entry(run_checks=True)["state"], "off")

        # 3. Configure one confirmed peer -> enable succeeds, installs & starts our own units, and check passes.
        peer = {
            "label": "desk",
            "position": "right",
            "ips": ["192.0.2.10"],
            "port": 4242,
            "fingerprint": FP_A,
            "confirmed": True,
        }
        units.do_set({"enabled": False, "role": "both", "peers": [peer]}, restart=False)
        res_en = modules_engine.cmd_enable("shared-input", False, modules_engine.Worn("windows", "dark", {}))
        self.assertTrue(res_en["ok"], res_en)
        self.assertTrue(units.units_installed())
        self.assertTrue(self._read_sc()["active"].get("muda-lan-mouse.service"))
        self.assertTrue(self._read_sc()["active"].get("muda-shared-input.service"))
        self.assertEqual(self._module_entry(run_checks=True)["state"], "on")
        s_on = config.load_settings()
        self.assertTrue(s_on["enabled"])
        self.assertEqual(len(s_on["peers"]), 1)
        self.assertEqual(s_on["peers"][0]["fingerprint"], FP_A)

        # 4. Changing role ("both" -> "receive"), port, and clipboard via modules_engine updates
        # shared-input.toml AND lan-mouse/config.toml, preserves peers, and restarts running muda-lan-mouse!
        restarts_before = self._read_sc().get("restarts", 0)
        res_role = modules_engine.cmd_set_setting("shared-input", "role", "receive", modules_engine.Worn("windows", "dark", {}), "")
        self.assertTrue(res_role["ok"], res_role)
        res_port = modules_engine.cmd_set_setting("shared-input", "port", 4255, modules_engine.Worn("windows", "dark", {}), "")
        self.assertTrue(res_port["ok"], res_port)
        res_clip = modules_engine.cmd_set_setting("shared-input", "clipboard", False, modules_engine.Worn("windows", "dark", {}), "")
        self.assertTrue(res_clip["ok"], res_clip)

        self.assertGreater(self._read_sc().get("restarts", 0), restarts_before)
        s_recv = config.load_settings()
        self.assertEqual(s_recv["role"], "receive")
        self.assertEqual(s_recv["port"], 4255)
        self.assertFalse(s_recv["clipboard"])
        self.assertEqual(len(s_recv["peers"]), 1)
        lm_recv = config.read_lan_mouse_config()
        self.assertEqual(lm_recv["port"], 4255)
        self.assertEqual(lm_recv["authorized_fingerprints"], {FP_A: "desk"})
        self.assertNotIn("clients", lm_recv, "Receive only in Settings must remove outgoing [[clients]]")
        self.assertEqual(self._module_entry(run_checks=True)["state"], "on")

        # 5. check.sh detects real unit death while switch is on.
        sc = self._read_sc()
        sc["active"]["muda-lan-mouse.service"] = False
        self._write_sc(sc)
        broken_entry = self._module_entry(run_checks=True)
        self.assertEqual(broken_entry["state"], "broken")
        self.assertIn("muda-lan-mouse.service is not active", broken_entry["reason"])

        # Restore unit active, then simulate stuck unit that refuses to stop on undo.
        sc["active"]["muda-lan-mouse.service"] = True
        sc["active"]["muda-shared-input.service"] = True
        sc["stuck_active"] = True
        self._write_sc(sc)
        res_stuck = modules_engine.cmd_disable("shared-input", modules_engine.Worn("windows", "dark", {}))
        self.assertFalse(res_stuck["ok"], "disable must fail when a unit stays active")
        self.assertIn("still active", res_stuck["error"])

        # 6. Normal disable stops both units, removes our unit files, sets enabled = false, preserves peers, and check passes.
        sc["stuck_active"] = False
        self._write_sc(sc)
        res_dis = modules_engine.cmd_disable("shared-input", modules_engine.Worn("windows", "dark", {}))
        self.assertTrue(res_dis["ok"], res_dis)
        sc_after = self._read_sc()
        self.assertFalse(sc_after["active"].get("muda-lan-mouse.service", False))
        self.assertFalse(sc_after["active"].get("muda-shared-input.service", False))
        self.assertFalse(units.units_installed())
        s_off = config.load_settings()
        self.assertFalse(s_off["enabled"])
        self.assertEqual(len(s_off["peers"]), 1)
        self.assertEqual(self._module_entry(run_checks=True)["state"], "off")


class TestCompositorSocketAndX11Recovery(TempEnvTestCase):
    """Tests #10480 with fake compositor sockets and fake logs only (never touches live services)."""

    def setUp(self):
        super().setUp()
        self.sc_state = os.path.join(self.root, "systemctl-state.json")
        install_standin_systemctl(os.environ["PATH"], self.sc_state)
        os.environ["XDG_SESSION_TYPE"] = "wayland"
        os.environ["SHARED_INPUT_COMPOSITOR_TIMEOUT"] = "0.15"
        peer = {
            "label": "peer-a",
            "position": "right",
            "ips": ["127.0.0.1"],
            "fingerprint": FP_A,
            "confirmed": True,
        }
        config.write_atomic(
            config.module_config_path(),
            config.render_module_config({"enabled": False, "clipboard": False, "guard": False, "peers": [peer]}),
        )

    def test_refuses_start_until_current_session_compositor_socket_answers(self):
        os.environ["HYPRLAND_INSTANCE_SIGNATURE"] = "sig_boot"

        # 1. Missing socket -> check-compositor and do_on both refuse.
        st_missing, rc_missing = compositor.do_check_compositor()
        self.assertEqual(rc_missing, 1)
        self.assertFalse(st_missing["ok"])
        res_on1, rc_on1 = units.do_on(verify_active=True)
        self.assertEqual(rc_on1, 1)
        self.assertFalse(res_on1["ok"])

        # 2. Stale socket file left on disk after crash (ECONNREFUSED) -> still refused.
        comp = FakeHyprCompositor(os.environ["XDG_RUNTIME_DIR"], "sig_boot").start()
        comp.stop(leave_stale_file=True)
        self.assertTrue(os.path.exists(comp.sock_path))
        res_on2, rc_on2 = units.do_on(verify_active=True)
        self.assertEqual(rc_on2, 1)
        self.assertFalse(res_on2["ok"])

        # 3. Hung compositor accepting connection without replying -> still refused.
        hung = FakeHyprCompositor(os.environ["XDG_RUNTIME_DIR"], "sig_boot", mode="hang").start()
        try:
            res_on3, rc_on3 = units.do_on(verify_active=True)
            self.assertEqual(rc_on3, 1)
            self.assertFalse(res_on3["ok"])
        finally:
            hung.stop()

        # 4. Answering compositor socket -> check-compositor and do_on succeed.
        live = FakeHyprCompositor(os.environ["XDG_RUNTIME_DIR"], "sig_boot", mode="answer").start()
        try:
            st_ok, rc_ok = compositor.do_check_compositor()
            self.assertEqual(rc_ok, 0)
            self.assertTrue(st_ok["ok"])
            self.assertEqual(st_ok["signature"], "sig_boot")
            res_on4, rc_on4 = units.do_on(verify_active=True)
            self.assertEqual(rc_on4, 0, res_on4)
            self.assertTrue(res_on4["ok"])
        finally:
            live.stop()

    def test_restarts_when_x11_emulation_chosen_on_wayland_once_compositor_answers(self):
        os.environ["HYPRLAND_INSTANCE_SIGNATURE"] = "sig_wl"
        os.environ["SHARED_INPUT_REVIVE_BACKOFF"] = "0.05"
        os.environ["SHARED_INPUT_REVIVE_BACKOFF_MAX"] = "0.2"

        # Enable config while compositor is not answering yet (simulating post-crash boot race).
        cfg = config.load_settings()
        cfg["enabled"] = True
        config.write_atomic(config.module_config_path(), config.render_module_config(cfg))

        # Fake journal emits lan-mouse falling back to the X11 emulation backend.
        fake_log = os.path.join(self.root, "fake_x11_journal.py")
        phase_file = os.path.join(self.root, "journal_phase.txt")
        with open(phase_file, "w", encoding="utf-8") as f:
            f.write("x11")
        with open(fake_log, "w", encoding="utf-8") as f:
            f.write(
                "\n".join(
                    [
                        "#!" + sys.executable,
                        "import sys, time",
                        "p = " + repr(phase_file),
                        "sent = ''",
                        "while True:",
                        "    cur = open(p, 'r', encoding='utf-8').read().strip()",
                        "    if cur != sent:",
                        "        sent = cur",
                        "        if cur == 'x11':",
                        "            sys.stdout.write('lan_mouse::emulation] using emulation backend: X11\\n')",
                        "        elif cur == 'wayland':",
                        "            sys.stdout.write('Started lan-mouse\\nlan_mouse::emulation] using emulation backend: wlroots\\n')",
                        "        sys.stdout.flush()",
                        "    time.sleep(0.02)",
                    ]
                )
                + "\n"
            )
        os.chmod(fake_log, 0o755)

        restarts = []

        def fake_revive_sh(cmd, timeout=10):
            if cmd[:4] == ["systemctl", "--user", "--no-block", "restart"] and cmd[4] == "muda-lan-mouse.service":
                restarts.append(time.monotonic())
                return 0, ""
            return 0, ""

        comp = companion.Companion(
            cfg_path=config.module_config_path(),
            runtime_dir=os.environ["XDG_RUNTIME_DIR"],
            dry_guard=True,
            journal_cmd=[sys.executable, fake_log],
            revive_grace=-1,
            revive_sh_fn=fake_revive_sh,
        )
        comp.setup()
        try:
            # Drain the X11 backend log line while compositor socket is STILL missing:
            # Reviver must schedule recovery and wait rather than restarting into another X11 fallback!
            for _ in range(15):
                comp.step(max_wait=0.03)
                if comp.reviver.emulation_backend == "x11":
                    break
            self.assertEqual(comp.reviver.emulation_backend, "x11")
            self.assertEqual(restarts, [], "must not restart lan-mouse before compositor socket answers")

            # Now Hyprland's compositor socket comes online and answers: Reviver must restart lan-mouse!
            fake_hypr = FakeHyprCompositor(os.environ["XDG_RUNTIME_DIR"], "sig_wl").start()
            try:
                for _ in range(20):
                    comp.step(max_wait=0.04)
                    if restarts:
                        break
                self.assertEqual(len(restarts), 1)

                # Restarted lan-mouse now logs Wayland emulation backend -> recovery clears to idle (timeout None).
                with open(phase_file, "w", encoding="utf-8") as f:
                    f.write("wayland")
                for _ in range(15):
                    comp.step(max_wait=0.03)
                    if comp.reviver.emulation_backend == "wlroots":
                        break
                self.assertEqual(comp.reviver.emulation_backend, "wlroots")
                self.assertIsNone(comp.next_timeout(time.monotonic()))
            finally:
                fake_hypr.stop()
        finally:
            comp.shutdown()

    def test_restarts_automatically_when_hyprland_instance_signature_changes(self):
        os.environ["HYPRLAND_INSTANCE_SIGNATURE"] = "sig_old"
        os.environ["SHARED_INPUT_REVIVE_BACKOFF"] = "0.05"
        os.environ["SHARED_INPUT_REVIVE_BACKOFF_MAX"] = "0.2"

        cfg = config.load_settings()
        cfg["enabled"] = True
        config.write_atomic(config.module_config_path(), config.render_module_config(cfg))

        hypr_old = FakeHyprCompositor(os.environ["XDG_RUNTIME_DIR"], "sig_old").start()
        restarts = []

        def fake_revive_sh(cmd, timeout=10):
            if cmd[:4] == ["systemctl", "--user", "--no-block", "restart"] and cmd[4] == "muda-lan-mouse.service":
                restarts.append(cmd)
                return 0, ""
            return 0, ""

        comp = companion.Companion(
            cfg_path=config.module_config_path(),
            runtime_dir=os.environ["XDG_RUNTIME_DIR"],
            dry_guard=True,
            journal_cmd=None,
            revive_grace=-1,
            revive_sh_fn=fake_revive_sh,
        )
        comp.setup()
        hypr_new = None
        try:
            self.assertEqual(comp.reviver.session_signature, "sig_old")
            # Steady-state idle must have zero polling timers even while watching for signature changes.
            self.assertIsNone(comp.next_timeout(time.monotonic()))

            # Simulate Hyprland crashing (leaving stale sig_old/.socket.sock) and restarting as sig_new!
            hypr_old.stop(leave_stale_file=True)
            time.sleep(0.02)
            hypr_new = FakeHyprCompositor(os.environ["XDG_RUNTIME_DIR"], "sig_new").start()

            for _ in range(25):
                comp.step(max_wait=0.05)
                if restarts:
                    break

            self.assertEqual(len(restarts), 1, "expected automatic restart when HYPRLAND_INSTANCE_SIGNATURE changed")
            self.assertEqual(comp.reviver.session_signature, "sig_new")
            self.assertEqual(comp.channel.env.get("HYPRLAND_INSTANCE_SIGNATURE"), "sig_new")
            self.assertIsNone(comp.next_timeout(time.monotonic()))
        finally:
            comp.shutdown()
            hypr_old.stop()
            if hypr_new is not None:
                hypr_new.stop()


if __name__ == "__main__":
    unittest.main()
