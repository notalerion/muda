#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Security and contract tests for task 57 (shared-desk) and @review-hero #11585.

Uses loopback (127.0.0.1) sockets and temporary directories ONLY.
Never touches ~/.config, systemd user units, or the live desktop.
"""

import contextlib
import errno
import hashlib
import io
import json
import os
import pathlib
import socket
import stat
import subprocess
import sys
import tempfile
import time
import unittest
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
MOD_DIR = os.path.dirname(HERE)
REPO_ROOT = os.path.dirname(os.path.dirname(MOD_DIR))
if MOD_DIR not in sys.path:
    sys.path.insert(0, MOD_DIR)

import clip  # noqa: E402
import companion  # noqa: E402
import config  # noqa: E402
import pairing  # noqa: E402
import shared_input  # noqa: E402
import units  # noqa: E402

def _make_self_signed_pem(path):
    """Generate a throwaway ECDSA P-256 self-signed PEM in lan-mouse format."""
    from datetime import datetime, timedelta, timezone
    from cryptography import x509
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import ec

    key = ec.generate_private_key(ec.SECP256R1())
    subj = x509.Name([x509.NameAttribute(x509.oid.NameOID.COMMON_NAME, "muda-test")])
    now = datetime.now(timezone.utc)
    cert = (
        x509.CertificateBuilder()
        .subject_name(subj)
        .issuer_name(subj)
        .public_key(key.public_key())
        .serial_number(x509.random_serial_number())
        .not_valid_before(now - timedelta(minutes=5))
        .not_valid_after(now + timedelta(days=1))
        .sign(key, hashes.SHA256())
    )
    key_pem = key.private_bytes(
        serialization.Encoding.PEM,
        serialization.PrivateFormat.PKCS8,
        serialization.NoEncryption(),
    ).replace(b"PRIVATE KEY", b"PRIVATE_KEY")
    cert_pem = cert.public_bytes(serialization.Encoding.PEM)
    with open(path, "wb") as f:
        f.write(key_pem + cert_pem)
    return config.fingerprint(path)


def _free_udp_port():
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def _pump(a, b, rounds=40, step_wait=0.01):
    for _ in range(rounds):
        a.step(max_wait=step_wait)
        b.step(max_wait=step_wait)


class SharedDeskSecurityTests(unittest.TestCase):
    def setUp(self):
        self.td = tempfile.TemporaryDirectory(prefix="muda-sdesk-")
        self.base = pathlib.Path(self.td.name)
        self.old_env = dict(os.environ)
        os.environ["XDG_CONFIG_HOME"] = str(self.base / "cfg")
        os.environ["XDG_RUNTIME_DIR"] = str(self.base / "rt")
        os.environ["SHARED_INPUT_BIND"] = "127.0.0.1"
        os.environ["SHARED_INPUT_PROBE_INITIAL"] = "0.05"
        os.makedirs(self.base / "cfg" / "muda", exist_ok=True)
        os.makedirs(self.base / "cfg" / "lan-mouse", exist_ok=True)
        os.makedirs(self.base / "rt", exist_ok=True)
        self.lock_file = self.base / "lock-default"
        self.lock_file.write_text("0\n", encoding="utf-8")
        os.environ["MUDA_SHARED_INPUT_LOCK_FILE"] = str(self.lock_file)

        self.pem_a = str(self.base / "a.pem")
        self.pem_b = str(self.base / "b.pem")
        self.pem_c = str(self.base / "c.pem")
        self.fp_a = _make_self_signed_pem(self.pem_a)
        self.fp_b = _make_self_signed_pem(self.pem_b)
        self.fp_c = _make_self_signed_pem(self.pem_c)

    def tearDown(self):
        os.environ.clear()
        os.environ.update(self.old_env)
        self.td.cleanup()

    def _write_cfg(self, name, **kwargs):
        cfg = dict(config.DEFAULT_SETTINGS)
        cfg.update(kwargs)
        p = str(self.base / f"{name}.toml")
        config.write_atomic(p, config.render_module_config(cfg))
        return p

    def _pair_companions(self, cfg_a_overrides=None, cfg_b_overrides=None):
        port_a = _free_udp_port()
        port_b = _free_udp_port()
        recv_b = str(self.base / "recv-b")

        ca_opts = dict(
            enabled=True,
            pointer=True,
            clipboard=True,
            files=True,
            role="both",
            clipboard_port=port_a,
            file_receive_dir=str(self.base / "recv-a"),
            peers=[
                {
                    "label": "peer-b",
                    "position": "right",
                    "ips": ["127.0.0.1"],
                    "port": 4242,
                    "clipboard_port": port_b,
                    "fingerprint": self.fp_b,
                    "confirmed": True,
                }
            ],
        )
        cb_opts = dict(
            enabled=True,
            pointer=True,
            clipboard=True,
            files=True,
            role="both",
            clipboard_port=port_b,
            file_receive_dir=recv_b,
            peers=[
                {
                    "label": "peer-a",
                    "position": "left",
                    "ips": ["127.0.0.1"],
                    "port": 4242,
                    "clipboard_port": port_a,
                    "fingerprint": self.fp_a,
                    "confirmed": True,
                }
            ],
        )
        if cfg_a_overrides:
            ca_opts.update(cfg_a_overrides)
        if cfg_b_overrides:
            cb_opts.update(cfg_b_overrides)

        cfg_a = self._write_cfg("a", **ca_opts)
        cfg_b = self._write_cfg("b", **cb_opts)

        clip_a = {"val": None}
        clip_b = {"got": []}

        a = companion.Companion(
            cfg_path=cfg_a,
            pem_path=self.pem_a,
            runtime_dir=str(self.base / "rt-a"),
            dry_guard=True,
            journal_cmd=None,
            read_clipboard_fn=lambda: clip_a["val"],
            write_clipboard_fn=lambda m, d: None,
            start_watch_fn=lambda env: None,
        )
        b = companion.Companion(
            cfg_path=cfg_b,
            pem_path=self.pem_b,
            runtime_dir=str(self.base / "rt-b"),
            dry_guard=True,
            journal_cmd=None,
            read_clipboard_fn=lambda: None,
            write_clipboard_fn=lambda m, d: clip_b["got"].append((m, d)),
            start_watch_fn=lambda env: None,
        )
        a.setup()
        b.setup()
        _pump(a, b, rounds=30, step_wait=0.01)
        return a, b, cfg_a, cfg_b, port_a, port_b, clip_a, clip_b, recv_b

    # 1. Switch off = port closed, clipboard no longer sent
    def test_switch_off_closes_port_and_stops_clipboard(self):
        a, b, cfg_a, _cfg_b, port_a, _port_b, clip_a, clip_b, _recv_b = self._pair_companions()
        try:
            self.assertIn(self.fp_b, a.channel.engine.sessions)
            clip_a["val"] = ("text/plain;charset=utf-8", b"hello-paired")
            self.assertTrue(a.channel.copied(time.monotonic()))
            _pump(a, b, rounds=25, step_wait=0.01)
            self.assertEqual(clip_b["got"], [("text/plain;charset=utf-8", b"hello-paired")])

            # Switch A off and reload
            s = config.load_settings(cfg_a)
            s["enabled"] = False
            config.write_atomic(cfg_a, config.render_module_config(s))
            a.reload_config()
            self.assertIsNone(a.channel.sock)

            # Port must be truly closed (re-bindable immediately)
            with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as check_sock:
                check_sock.bind(("127.0.0.1", port_a))

            clip_b["got"].clear()
            clip_a["val"] = ("text/plain;charset=utf-8", b"after-off")
            self.assertFalse(a.channel.copied(time.monotonic()))
            _pump(a, b, rounds=10, step_wait=0.005)
            self.assertEqual(clip_b["got"], [])
        finally:
            a.shutdown()
            b.shutdown()

    # 2. Unpaired computer: nothing accepted, no key press / auth, no text or file
    def test_unpaired_computer_rejected(self):
        a, b, _cfg_a, cfg_b, _port_a, port_b, _clip_a, clip_b, recv_b = self._pair_companions()
        port_c = _free_udp_port()
        cfg_c = self._write_cfg(
            "c",
            enabled=True,
            role="both",
            clipboard_port=port_c,
            peers=[
                {
                    "label": "target-b",
                    "position": "right",
                    "ips": ["127.0.0.1"],
                    "port": 4242,
                    "clipboard_port": port_b,
                    "fingerprint": self.fp_b,
                    "confirmed": True,
                }
            ],
        )
        c = companion.Companion(
            cfg_path=cfg_c,
            pem_path=self.pem_c,
            runtime_dir=str(self.base / "rt-c"),
            dry_guard=True,
            journal_cmd=None,
            read_clipboard_fn=lambda: ("text/plain", b"stranger-text"),
            write_clipboard_fn=lambda m, d: None,
            start_watch_fn=lambda env: None,
        )
        c.setup()
        try:
            _pump(c, b, rounds=25, step_wait=0.01)
            self.assertNotIn(self.fp_c, b.channel.engine.sessions)
            self.assertFalse(c.channel.copied(time.monotonic()))
            _pump(c, b, rounds=10, step_wait=0.005)
            self.assertEqual(clip_b["got"], [])
            self.assertFalse(os.path.exists(recv_b))
            # Unpaired fingerprint never appears in lan-mouse authorized_fingerprints
            lm_cfg = config.render_lan_mouse_config(config.load_settings(cfg_b))
            self.assertNotIn(self.fp_c, lm_cfg)
        finally:
            c.shutdown()
            a.shutdown()
            b.shutdown()

    # 3. Receive only: sends nothing (no input clients, no clipboard, no files)
    def test_receive_only_sends_nothing(self):
        a, b, cfg_a, _cfg_b, _pa, _pb, clip_a, clip_b, recv_b = self._pair_companions(
            cfg_a_overrides={"role": "receive"}
        )
        try:
            lm_cfg = config.render_lan_mouse_config(config.load_settings(cfg_a))
            self.assertNotIn("[[clients]]", lm_cfg)
            clip_a["val"] = ("text/plain", b"must-not-send")
            self.assertFalse(a.channel.copied(time.monotonic()))
            sample = self.base / "note.txt"
            sample.write_bytes(b"secret-file")
            self.assertFalse(a.channel.send_file(str(sample), time.monotonic()))
            _pump(a, b, rounds=15, step_wait=0.005)
            self.assertEqual(clip_b["got"], [])
            self.assertFalse(os.path.exists(recv_b))
        finally:
            a.shutdown()
            b.shutdown()

    # 4. Session locked: no clipboard or files in or out
    def test_session_locked_blocks_in_and_out(self):
        lock_file = self.base / "lock-state"
        os.environ["MUDA_SHARED_INPUT_LOCK_FILE"] = str(lock_file)
        lock_file.write_text("0\n", encoding="utf-8")

        a, b, _ca, _cb, _pa, _pb, clip_a, clip_b, recv_b = self._pair_companions()
        try:
            sample = self.base / "doc.txt"
            sample.write_bytes(b"payload-bytes")

            # Locked -> outbound refused
            lock_file.write_text("1\n", encoding="utf-8")
            clip_a["val"] = ("text/plain", b"locked-clip")
            self.assertFalse(a.channel.copied(time.monotonic()))
            self.assertFalse(a.channel.send_file(str(sample), time.monotonic()))

            # Direct inbound while locked -> receiver drops both clipboard and file
            b.channel.received(self.fp_a, clip.pack_message("text/plain", b"inbound-while-locked"))
            b.channel.received(self.fp_a, clip.pack_file_message(str(sample)))
            self.assertEqual(clip_b["got"], [])
            self.assertFalse(os.path.exists(recv_b))

            # Unlock -> both work immediately
            lock_file.write_text("0\n", encoding="utf-8")
            self.assertTrue(a.channel.copied(time.monotonic()))
            _pump(a, b, rounds=25, step_wait=0.01)
            self.assertEqual(clip_b["got"], [("text/plain", b"locked-clip")])
            self.assertTrue(a.channel.send_file(str(sample), time.monotonic()))
            _pump(a, b, rounds=25, step_wait=0.01)
            saved = pathlib.Path(recv_b) / "doc.txt"
            self.assertTrue(saved.is_file())
            self.assertEqual(saved.read_bytes(), b"payload-bytes")
            self.assertEqual(stat.S_IMODE(saved.stat().st_mode), 0o600)
        finally:
            a.shutdown()
            b.shutdown()

    # 5. Hostile file names (../, links, existing name): stay in one folder, replace nothing
    def test_received_files_traversal_symlinks_no_overwrite(self):
        recv = self.base / "recv-only"
        data1 = b"original-content"
        data2 = b"second-content"
        h1 = hashlib.sha256(data1).hexdigest()
        h2 = hashlib.sha256(data2).hexdigest()

        # Path traversal attempts stay strictly inside recv
        p_trav = pathlib.Path(clip.save_received_file(str(recv), "../../etc/passwd", data1, h1))
        self.assertEqual(p_trav.parent.resolve(), recv.resolve())
        self.assertEqual(p_trav.name, "passwd")
        self.assertEqual(stat.S_IMODE(p_trav.stat().st_mode), 0o600)

        p_win = pathlib.Path(clip.save_received_file(str(recv), "..\\..\\evil.sh", data1, h1))
        self.assertEqual(p_win.parent.resolve(), recv.resolve())
        self.assertEqual(p_win.name, "evil.sh")
        self.assertEqual(stat.S_IMODE(p_win.stat().st_mode) & 0o111, 0)

        p_dot = pathlib.Path(clip.save_received_file(str(recv), ".bashrc", data1, h1))
        self.assertEqual(p_dot.name, "bashrc")

        # Existing file is NEVER replaced
        first = pathlib.Path(clip.save_received_file(str(recv), "report.txt", data1, h1))
        second = pathlib.Path(clip.save_received_file(str(recv), "report.txt", data2, h2))
        self.assertEqual(first.name, "report.txt")
        self.assertEqual(second.name, "report (1).txt")
        self.assertEqual(first.read_bytes(), data1)
        self.assertEqual(second.read_bytes(), data2)

        # Pre-existing symlink inside receive folder is never overwritten or followed
        outside = self.base / "outside-target.txt"
        outside.write_bytes(b"untouched")
        os.symlink(str(outside), str(recv / "link.txt"))
        p_link = pathlib.Path(clip.save_received_file(str(recv), "link.txt", data2, h2))
        self.assertEqual(p_link.name, "link (1).txt")
        self.assertEqual(outside.read_bytes(), b"untouched")

        # Symlinked receive directory is refused
        sym_recv = self.base / "sym-recv"
        os.symlink(str(recv), str(sym_recv))
        with self.assertRaises(OSError):
            clip.save_received_file(str(sym_recv), "a.txt", data1, h1)

        # Sending a symlinked local file is refused
        sym_src = self.base / "sym-src.txt"
        os.symlink(str(outside), str(sym_src))
        with self.assertRaises(OSError):
            clip.pack_file_message(str(sym_src))

    # 6. Secret-marked copy and oversized copy/file are not sent
    def test_secret_and_oversized_blocked(self):
        self.assertEqual(clip.classify(["x-kde-passwordmanagerhint", "text/plain"]), "skip")
        self.assertEqual(clip.classify(["sensitive", "text/plain"], allow_files=True), "skip")
        self.assertEqual(clip.classify(["application/x-passwordmanager", "text/uri-list"], allow_files=True), "skip")

        a, b, _ca, _cb, _pa, _pb, clip_a, clip_b, recv_b = self._pair_companions(
            cfg_a_overrides={"clipboard_max_mb": 1, "file_max_mb": 1},
            cfg_b_overrides={"clipboard_max_mb": 1, "file_max_mb": 1},
        )
        try:
            clip_a["val"] = ("text/plain", b"x" * (1024 * 1024 + 64))
            self.assertFalse(a.channel.copied(time.monotonic()))
            big_file = self.base / "huge.bin"
            big_file.write_bytes(b"y" * (1024 * 1024 + 64))
            self.assertFalse(a.channel.send_file(str(big_file), time.monotonic()))
            _pump(a, b, rounds=10, step_wait=0.005)
            self.assertEqual(clip_b["got"], [])
            self.assertFalse(os.path.exists(recv_b))
        finally:
            a.shutdown()
            b.shutdown()

    # 7. Keys and pairing list mode 600, not in logs
    def test_keys_and_pairing_mode_600_and_not_in_logs(self):
        os.chmod(self.pem_a, 0o644)
        cfg_p = self._write_cfg(
            "perm",
            enabled=True,
            peers=[
                {
                    "label": "peer-b",
                    "position": "right",
                    "ips": ["127.0.0.1"],
                    "port": 4242,
                    "fingerprint": self.fp_b,
                    "confirmed": True,
                }
            ],
        )
        os.chmod(cfg_p, 0o644)
        # Put pem_a at standard lan-mouse.pem location for sync check
        lm_pem = pathlib.Path(config.pem_path())
        lm_pem.write_bytes(pathlib.Path(self.pem_a).read_bytes())
        os.chmod(lm_pem, 0o644)

        res, rc = units.do_sync(cfg_p)
        self.assertEqual(rc, 0, res)
        self.assertEqual(stat.S_IMODE(os.stat(cfg_p).st_mode), 0o600)
        self.assertEqual(stat.S_IMODE(os.stat(config.lan_mouse_config_path()).st_mode), 0o600)
        self.assertEqual(stat.S_IMODE(os.stat(lm_pem).st_mode), 0o600)

        # Capture stderr during paired clipboard transfer: private key & clipboard secret never logged
        err_buf = io.StringIO()
        with contextlib.redirect_stderr(err_buf):
            a, b, _ca, _cb, _pa, _pb, clip_a, clip_b, _recv_b = self._pair_companions()
            try:
                clip_a["val"] = ("text/plain", b"SUPER_SECRET_CLIP_VALUE_12345")
                a.channel.copied(time.monotonic())
                _pump(a, b, rounds=25, step_wait=0.01)
            finally:
                a.shutdown()
                b.shutdown()
        logs = err_buf.getvalue()
        self.assertNotIn("PRIVATE", logs)
        self.assertNotIn("SUPER_SECRET_CLIP_VALUE_12345", logs)

    # 8. Separate pointer/clipboard/files switches + peer move + shared-desk role swap
    def test_separate_switches_peer_move_and_role_swap(self):
        cfg_p = self._write_cfg(
            "sw",
            enabled=True,
            pointer=False,
            clipboard=True,
            files=False,
            peers=[
                {
                    "label": "work-pc",
                    "position": "right",
                    "ips": ["127.0.0.1"],
                    "port": 4242,
                    "fingerprint": self.fp_b,
                    "confirmed": True,
                }
            ],
        )
        # pointer = false -> lan-mouse authorizes nobody and defines no [[clients]]
        lm_cfg = config.render_lan_mouse_config(config.load_settings(cfg_p))
        self.assertNotIn("[[clients]]", lm_cfg)
        self.assertNotIn(self.fp_b, lm_cfg)

        # peer move changes edge cleanly and keeps mode 0600
        res, rc = pairing.peer_move("work-pc", "left", cfg_path=cfg_p)
        self.assertEqual(rc, 0, res)
        self.assertEqual(config.load_settings(cfg_p)["peers"][0]["position"], "left")
        self.assertEqual(stat.S_IMODE(os.stat(cfg_p).st_mode), 0o600)

        # Swappable role "shared-desk" in modules_engine.py
        mod_manifest = json.loads((pathlib.Path(MOD_DIR) / "module.json").read_text(encoding="utf-8"))
        self.assertEqual(mod_manifest["provides"], "shared-desk")

        shipped = self.base / "mods-shipped"
        user_dir = self.base / "mods-user"
        state_dir = self.base / "mods-state"
        (shipped / "alt-desk").mkdir(parents=True)
        (shipped / "alt-desk" / "module.json").write_text(
            json.dumps(
                {
                    "format": 1,
                    "name": "alt-desk",
                    "description": "Stand-in shared-desk provider",
                    "provides": "shared-desk",
                    "hooks": {"apply": "apply.sh", "undo": "undo.sh"},
                }
            ),
            encoding="utf-8",
        )
        (shipped / "alt-desk" / "apply.sh").write_text("#!/usr/bin/env bash\nexit 0\n", encoding="utf-8")
        (shipped / "alt-desk" / "undo.sh").write_text("#!/usr/bin/env bash\nexit 0\n", encoding="utf-8")

        env = dict(
            os.environ,
            MUDA_MODULES_ROOT=str(shipped),
            MUDA_USER_DIR=str(user_dir),
            MUDA_STATE_DIR=str(state_dir),
        )
        engine = pathlib.Path(REPO_ROOT) / "shell" / "profiles" / "modules_engine.py"
        p = subprocess.run(
            [sys.executable, str(engine), "enable", "alt-desk", "--json"],
            capture_output=True,
            text=True,
            env=env,
            check=False,
        )
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        p2 = subprocess.run(
            [sys.executable, str(engine), "disable", "alt-desk", "--json"],
            capture_output=True,
            text=True,
            env=env,
            check=False,
        )
        self.assertEqual(p2.returncode, 0, p2.stdout + p2.stderr)

    # 9. Review points 1-7: refused start never kills user lan-mouse, reapply zero restarts,
    #    files off by default + batch sum limit, fail-closed lock, FIFO non-blocking, UTF-8/no-hardlink save + log
    def test_review_safety_regressions(self):
        # Point 4: files off by default
        self.assertFalse(config.DEFAULT_SETTINGS["files"])
        mod_manifest = json.loads((pathlib.Path(MOD_DIR) / "module.json").read_text(encoding="utf-8"))
        files_spec = next(s for s in mod_manifest["settings"] if s["key"] == "files")
        self.assertFalse(files_spec["default"])

        # Point 6: named pipe (FIFO) refused immediately without hanging
        fifo = self.base / "my.pipe"
        os.mkfifo(str(fifo))
        t0 = time.monotonic()
        with self.assertRaises(ValueError):
            clip.pack_file_message(str(fifo))
        self.assertLess(time.monotonic() - t0, 1.0)

        # Point 7a: 120 3-byte CJK chars fit under NAME_MAX (255 bytes) and save cleanly
        recv = self.base / "recv-utf8"
        long_cjk = "名" * 120 + ".txt"
        data = b"cjk-payload"
        h = hashlib.sha256(data).hexdigest()
        saved_cjk = pathlib.Path(clip.save_received_file(str(recv), long_cjk, data, h))
        self.assertTrue(saved_cjk.is_file())
        self.assertLessEqual(len(saved_cjk.name.encode("utf-8")), 255)
        self.assertEqual(saved_cjk.read_bytes(), data)

        # Point 7b: filesystem without hard links (os.link -> EOPNOTSUPP) still saves without overwriting
        with mock.patch("os.link", side_effect=OSError(errno.EOPNOTSUPP, "no hard links")):
            p1 = pathlib.Path(clip.save_received_file(str(recv), "no-link.txt", data, h))
            p2 = pathlib.Path(clip.save_received_file(str(recv), "no-link.txt", data, h))
        self.assertEqual(p1.name, "no-link.txt")
        self.assertEqual(p2.name, "no-link (1).txt")
        self.assertEqual(stat.S_IMODE(p2.stat().st_mode), 0o600)

        # Point 4b: file batch whose sum exceeds file_max_mb is refused as a whole
        a, b, _ca, _cb, _pa, _pb, clip_a, _clip_b, recv_b = self._pair_companions(
            cfg_a_overrides={"files": True, "file_max_mb": 1},
            cfg_b_overrides={"files": True, "file_max_mb": 1},
        )
        try:
            f1 = self.base / "part1.bin"
            f2 = self.base / "part2.bin"
            f1.write_bytes(b"a" * (600 * 1024))
            f2.write_bytes(b"b" * (600 * 1024))
            uri_list = f"file://{f1}\r\nfile://{f2}\r\n".encode("utf-8")
            clip_a["val"] = ("text/uri-list", uri_list)
            err_buf = io.StringIO()
            with contextlib.redirect_stderr(err_buf):
                self.assertFalse(a.channel.copied(time.monotonic()))
            self.assertIn("total size exceeds limit", err_buf.getvalue())
            _pump(a, b, rounds=10, step_wait=0.005)
            self.assertFalse(os.path.exists(recv_b))

            # Point 7c: save failure logs clearly on stderr instead of dropping silently
            bad_recv_sym = self.base / "sym-fail-dir"
            os.symlink(str(recv), str(bad_recv_sym))
            b.cfg["file_receive_dir"] = str(bad_recv_sym)
            small = self.base / "tiny.txt"
            small.write_bytes(b"hi")
            err_save = io.StringIO()
            with contextlib.redirect_stderr(err_save):
                b.channel.received(self.fp_a, clip.pack_file_message(str(small)))
            self.assertIn("could not save received file", err_save.getvalue())
        finally:
            a.shutdown()
            b.shutdown()

        # Point 5: fail-closed lock check when XDG_SESSION_ID and lock file are absent
        os.environ.pop("MUDA_SHARED_INPUT_LOCK_FILE", None)
        os.environ.pop("XDG_SESSION_ID", None)
        empty_bin = self.base / "no-loginctl-bin"
        empty_bin.mkdir(exist_ok=True)
        saved_path = os.environ.get("PATH", "")
        try:
            os.environ["PATH"] = str(empty_bin)
            self.assertTrue(clip.is_session_locked(str(self.base / "rt")))

            # Fake loginctl reporting user's active session unlocked vs locked (without XDG_SESSION_ID)
            mode_file = self.base / "loginctl-mode"
            uid_now = os.getuid()
            fake_lc = empty_bin / "loginctl"
            fake_lc.write_text(
                "\n".join(
                    [
                        "#!" + sys.executable,
                        "import sys",
                        f"mode = open({str(mode_file)!r}).read().strip()",
                        "if mode == 'fail': sys.exit(1)",
                        "if 'list-sessions' in sys.argv:",
                        f"    print('7 {uid_now} user seat0 tty1')",
                        "    sys.exit(0)",
                        "if 'show-session' in sys.argv:",
                        "    print('State=active')",
                        "    print('Class=user')",
                        "    print('LockedHint=' + ('yes' if mode == 'locked' else 'no'))",
                        "    sys.exit(0)",
                        "sys.exit(1)",
                    ]
                )
                + "\n",
                encoding="utf-8",
            )
            os.chmod(fake_lc, 0o755)
            mode_file.write_text("fail\n", encoding="utf-8")
            self.assertTrue(clip.is_session_locked(str(self.base / "rt")))
            mode_file.write_text("locked\n", encoding="utf-8")
            self.assertTrue(clip.is_session_locked(str(self.base / "rt")))
            mode_file.write_text("unlocked\n", encoding="utf-8")
            self.assertFalse(clip.is_session_locked(str(self.base / "rt")))
            # Our own LockHost file still forces locked even if loginctl says no
            (self.base / "rt" / "muda-session-locked").write_text("1\n", encoding="utf-8")
            self.assertTrue(clip.is_session_locked(str(self.base / "rt")))
        finally:
            os.environ["PATH"] = saved_path

        # Points 1, 2 & 3 (first & second review readings):
        # - refused start never disables user lan-mouse, nor starts a second one when foreign lan-mouse.service runs
        # - legacy "# Generated by Settings > Shared input" header is NOT taken over
        # - page uses modules_engine (enable/disable/set-setting) so style/mode reapply never reverts settings
        # - partial `shared_input.py set` preserves omitted keys (port, clipboard_port, guard, announce, capture_backend)
        page_src = (pathlib.Path(REPO_ROOT) / "shell" / "modules" / "nexus" / "pages" / "SharedDeskPage.qml").read_text(
            encoding="utf-8"
        )
        self.assertNotIn('["set",', page_src)
        self.assertIn("sent at once", page_src)

        bin_dir = self.base / "sc-bin"
        bin_dir.mkdir(exist_ok=True)
        calls_log = self.base / "sc-calls.log"
        on_dir = self.base / "sc-on"
        on_dir.mkdir(exist_ok=True)
        sc = bin_dir / "systemctl"
        sc.write_text(
            "\n".join(
                [
                    "#!/bin/bash",
                    'u=; for a in "$@"; do [[ $a == *.service ]] && u=$a; done',
                    'case " $* " in *" is-active "*|*" is-enabled "*)',
                    f'  [[ -e "{on_dir}/$u" ]]; exit ;;',
                    "esac",
                    f'echo "$*" >> "{calls_log}"',
                    'case " $* " in',
                    f'  *" disable "*|*" stop "*) rm -f "{on_dir}/$u"; [[ $u == muda-lan* ]] && rm -f "{on_dir}/muda-shared-input.service" ;;',
                    f'  *" enable "*|*" restart "*|*" start "*) touch "{on_dir}/$u"; [[ $u == muda-lan* ]] && touch "{on_dir}/muda-shared-input.service" ;;',
                    "esac",
                    "exit 0",
                ]
            )
            + "\n",
            encoding="utf-8",
        )
        for tool in ("lan-mouse", "wl-paste"):
            t = bin_dir / tool
            t.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
            os.chmod(t, 0o755)
        os.chmod(sc, 0o755)

        # Fake answering Hyprland socket in sandbox runtime dir
        hypr_sig = "sig_rev_test"
        hypr_dir = self.base / "rt" / "hypr" / hypr_sig
        hypr_dir.mkdir(parents=True, exist_ok=True)
        srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        srv.bind(str(hypr_dir / ".socket.sock"))
        srv.listen(4)
        srv.settimeout(0.2)
        stop_srv = False

        import threading

        def _serve():
            while not stop_srv:
                try:
                    conn, _ = srv.accept()
                except OSError:
                    continue
                with conn:
                    try:
                        conn.recv(64)
                        conn.sendall(b'{"tag":"test"}')
                    except OSError:
                        pass

        th = threading.Thread(target=_serve, daemon=True)
        th.start()
        try:
            env = dict(
                os.environ,
                PATH=f"{bin_dir}:{os.environ.get('PATH', '')}",
                XDG_CONFIG_HOME=str(self.base / "cfg"),
                XDG_STATE_HOME=str(self.base / "st"),
                XDG_RUNTIME_DIR=str(self.base / "rt"),
                HYPRLAND_INSTANCE_SIGNATURE=hypr_sig,
                XDG_SESSION_TYPE="wayland",
            )
            env.pop("WAYLAND_DISPLAY", None)
            engine = pathlib.Path(REPO_ROOT) / "shell" / "profiles" / "modules_engine.py"
            cli_py = pathlib.Path(MOD_DIR) / "shared_input.py"
            lm_cfg = self.base / "cfg" / "lan-mouse" / "config.toml"

            # Add confirmed peer before simulating user's own lan-mouse running
            subprocess.run(
                [sys.executable, "-I", str(cli_py), "peer", "add", "192.0.2.7", "--fp", self.fp_b],
                env=env,
                check=True,
                capture_output=True,
            )

            # User's own lan-mouse runs with legacy header OR hand-written header:
            # enable must refuse, start NO second lan-mouse, keep lan-mouse.service running, and keep user pairing intact!
            (on_dir / "lan-mouse.service").touch()
            for hdr in ("# Generated by Settings > Shared input", "# written by hand"):
                calls_log.write_text("", encoding="utf-8")
                lm_cfg.write_text(
                    f'{hdr}\nport = 4242\n[authorized_fingerprints]\n"{self.fp_c}" = "laptop"\n[[clients]]\nips = ["192.0.2.9"]\nposition = "left"\n',
                    encoding="utf-8",
                )
                p_ref = subprocess.run(
                    [sys.executable, str(engine), "enable", "shared-input", "--consent"],
                    capture_output=True,
                    text=True,
                    env=env,
                    check=False,
                )
                self.assertNotEqual(p_ref.returncode, 0, f"should refuse header {hdr!r}")
                self.assertTrue((on_dir / "lan-mouse.service").exists())
                self.assertFalse((on_dir / "muda-lan-mouse.service").exists())
                subprocess.run(
                    [sys.executable, str(engine), "disable", "shared-input"],
                    capture_output=True,
                    text=True,
                    env=env,
                    check=False,
                )
                self.assertTrue((on_dir / "lan-mouse.service").exists())
                self.assertIn("192.0.2.9", lm_cfg.read_text(encoding="utf-8"))

            # Stop simulated user lan-mouse and remove foreign config -> enable succeeds
            (on_dir / "lan-mouse.service").unlink()
            lm_cfg.unlink()
            p_en = subprocess.run(
                [sys.executable, str(engine), "enable", "shared-input", "--consent"],
                capture_output=True,
                text=True,
                env=env,
                check=False,
            )
            self.assertEqual(p_en.returncode, 0, p_en.stdout + p_en.stderr)
            self.assertTrue((self.base / "cfg" / "systemd" / "user" / "muda-lan-mouse.service").is_file())
            self.assertTrue((self.base / "cfg" / "systemd" / "user" / "muda-shared-input.service").is_file())

            # Partial `shared_input.py set` must preserve omitted keys (port, clipboard_port, guard, announce, capture_backend)
            subprocess.run(
                [
                    sys.executable,
                    "-I",
                    str(cli_py),
                    "set",
                    json.dumps(
                        {
                            "port": 5000,
                            "clipboard_port": 48000,
                            "guard": False,
                            "announce": True,
                            "capture_backend": "layer-shell",
                        }
                    ),
                ],
                env=env,
                check=True,
                capture_output=True,
            )
            subprocess.run(
                [sys.executable, "-I", str(cli_py), "set", json.dumps({"files": False})],
                env=env,
                check=True,
                capture_output=True,
            )
            st_after_partial = json.loads(
                subprocess.run(
                    [sys.executable, "-I", str(cli_py), "status"],
                    env=env,
                    check=True,
                    capture_output=True,
                    text=True,
                ).stdout
            )
            self.assertEqual(st_after_partial["port"], 5000)
            self.assertEqual(st_after_partial["clipboardPort"], 48000)
            self.assertFalse(st_after_partial["guard"])
            self.assertTrue(st_after_partial["announce"])
            self.assertEqual(st_after_partial["captureBackend"], "layer-shell")

            # Page settings via engine survive style/mode reapply with 0 restarts
            for k, v in (("clipboard", False), ("role", "receive")):
                p_set = subprocess.run(
                    [sys.executable, str(engine), "set-setting", "shared-input", k, json.dumps(v), "--json"],
                    capture_output=True,
                    text=True,
                    env=env,
                    check=False,
                )
                self.assertEqual(p_set.returncode, 0, p_set.stdout + p_set.stderr)

            calls_log.write_text("", encoding="utf-8")
            for mode in ("dark", "light"):
                p_re = subprocess.run(
                    [sys.executable, str(engine), "reapply", "--profile", "windows", "--mode", mode],
                    capture_output=True,
                    text=True,
                    env=env,
                    check=False,
                )
                self.assertEqual(p_re.returncode, 0, p_re.stdout + p_re.stderr)
            reapply_calls = calls_log.read_text(encoding="utf-8")
            self.assertEqual(reapply_calls.count(" restart "), 0, f"unexpected restart on style/mode change:\n{reapply_calls}")

            st_after_re = json.loads(
                subprocess.run(
                    [sys.executable, "-I", str(cli_py), "status"],
                    env=env,
                    check=True,
                    capture_output=True,
                    text=True,
                ).stdout
            )
            self.assertFalse(st_after_re["clipboard"])
            self.assertEqual(st_after_re["role"], "receive")

            # Disable via engine + reapply keeps services off
            p_dis = subprocess.run(
                [sys.executable, str(engine), "disable", "shared-input", "--json"],
                capture_output=True,
                text=True,
                env=env,
                check=False,
            )
            self.assertEqual(p_dis.returncode, 0, p_dis.stdout + p_dis.stderr)
            subprocess.run(
                [sys.executable, str(engine), "reapply", "--profile", "windows", "--mode", "dark"],
                capture_output=True,
                text=True,
                env=env,
                check=True,
            )
            self.assertFalse((on_dir / "muda-lan-mouse.service").exists())
            self.assertFalse((on_dir / "muda-shared-input.service").exists())
        finally:
            stop_srv = True
            srv.close()
            th.join(timeout=1.0)


if __name__ == "__main__":
    unittest.main()
