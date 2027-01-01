# SPDX-License-Identifier: GPL-3.0-or-later
# From: modules/shared-input/companion.py, the clipboard half of its one class
"""The clipboard between paired computers: its socket, who is connected, what goes out and what comes in."""

import os
import selectors
import socket
import subprocess
import time

import clip
import config
import waits
import wire


class Key:
    """The certificate of lan-mouse. It writes the file itself, so it can come later."""

    def __init__(self, path=None):
        self.path = path
        self.ident = None
        self.again = waits.Again(config.PROBE_INITIAL, config.PROBE_MAX)
        self.error = None

    def ensure(self, now):
        if self.ident is not None:
            return True
        if not wire.HAVE_CRYPTO or not self.again.ready(now):
            return False
        try:
            self.ident = wire.Identity.load(self.path)
        except (OSError, ValueError, TypeError, wire.UnsupportedAlgorithm) as e:
            said = str(e) or type(e).__name__
            if said != self.error:
                config.log("cannot load lan-mouse.pem (%s); retrying with backoff" % said)
                self.error = said
            self.again.fail(now)
            return False
        self.again.clear()
        self.error = None
        return True


def list_types(env, timeout):
    p = subprocess.run(["wl-paste", "--list-types"], capture_output=True, text=True, timeout=timeout, stdin=subprocess.DEVNULL, env=env)
    return p.stdout.splitlines() if p.returncode == 0 else None


def paste(kind, env, timeout, limit):
    """The bytes of the clipboard, None when there are none, too many, or they do not come in time."""
    p = subprocess.Popen(
        ["wl-paste", "--no-newline", "--type", kind], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL, env=env
    )
    got = bytearray()
    try:
        fd = p.stdout.fileno()
        os.set_blocking(fd, False)
        deadline = time.monotonic() + timeout
        with selectors.DefaultSelector() as sel:
            sel.register(fd, selectors.EVENT_READ)
            while len(got) <= limit:
                left = deadline - time.monotonic()
                if left <= 0 or not sel.select(left):
                    return None
                try:
                    part = os.read(fd, min(65536, limit + 1 - len(got)))
                except BlockingIOError:
                    continue
                if not part:
                    p.wait(left)
                    break
                got += part
    finally:
        if p.poll() is None:
            p.kill()
        p.wait()
        p.stdout.close()
    return bytes(got) if 0 < len(got) <= limit and p.returncode == 0 else None


def read_clipboard(cfg, env):
    timeout = config.env_float("SHARED_INPUT_CLIP_TIMEOUT", 3.0)
    try:
        choice = clip.classify(list_types(env, timeout) or [], allow_files=cfg["files"])
        if choice is None or choice == "skip":
            return None
        data = paste(choice[1], env, timeout, config.clipboard_max(cfg))
        # why: a password can be copied while the old text is still being read
        after = list_types(env, timeout)
        if data is None or after is None or clip.classify(after) == "skip":
            return None
        return choice[1], data
    except (OSError, subprocess.SubprocessError):
        return None


def write_clipboard(mime, data, env):
    try:
        p = subprocess.Popen(["wl-copy", "--type", mime], stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, env=env)
    except OSError:
        return False
    try:
        p.communicate(data, timeout=3)
    except subprocess.TimeoutExpired:
        p.kill()
        p.wait()
    except OSError:
        p.kill()
        p.wait()
        return False
    return p.returncode == 0


class Channel:
    def __init__(self, cfg, role, env, key, locked, changed, read_fn=None, write_fn=None, start_watch_fn=None):
        self.cfg, self.role, self.env, self.key = cfg, role, env, key
        self.locked, self.changed = locked, changed
        self.read_fn, self.write_fn, self.start_watch_fn = read_fn, write_fn, start_watch_fn
        self.sel = None
        self.sock = self.bound = self.engine = self.watch = None
        self.skip_first = True
        self.echo = clip.Echo()
        self.files_echo = clip.FilesEcho()
        self.probing = waits.Again(config.PROBE_INITIAL, config.PROBE_MAX)
        self.again = waits.Again(config.PROBE_INITIAL, config.PROBE_MAX)
        self.error = None
        self.last_in = self.last_out = self.last_file = None

    def failed(self, now, said):
        if said and said != self.error:
            config.log("clipboard unavailable (%s); retrying with backoff" % said)
            self.error = said
        self.again.fail(now)

    def sync(self, now):
        if not config.clipboard_wanted(self.cfg):
            self.close()
            return
        if self.sock is not None and self.bound != (config.bind_ip(self.cfg), self.cfg["clipboard_port"]):
            self.close()
        if self.sock is None:
            if self.again.ready(now):
                self.open(now)
            return
        self.sync_watch(now)
        self.engine.max_bytes = config.channel_max(self.cfg)
        for sess in self.engine.sessions.values():
            sess.max_bytes = self.engine.max_bytes
        self.engine.update_trusted(config.trusted(self.cfg))
        if self.probing.due is None or not self.unconnected():
            self.probe_anew(now)

    def missing(self):
        sends = self.role != "receive" and self.read_fn is None and self.start_watch_fn is None
        takes = self.role != "give" and self.write_fn is None
        return (sends and not config.have("wl-paste")) or (takes and not config.have("wl-copy"))

    def open(self, now):
        if not wire.HAVE_CRYPTO:
            return self.failed(now, "python-cryptography not installed")
        if not self.key.ensure(now):
            return None
        if self.missing():
            return self.failed(now, "wl-clipboard (wl-paste / wl-copy) not found")
        address = (config.bind_ip(self.cfg), self.cfg["clipboard_port"])
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        try:
            sock.bind(address)
            sock.setblocking(False)
        except OSError as e:
            sock.close()
            return self.failed(now, "UDP bind %s:%d failed: %s" % (*address, e))
        self.sock, self.bound = sock, sock.getsockname()
        self.engine = wire.Engine(self.key.ident, config.trusted(self.cfg), self.send, self.received, max_bytes=config.channel_max(self.cfg))
        self.sel.register(sock, selectors.EVENT_READ, "udp")
        self.sync_watch(now)
        self.probe_anew(now)

    def close(self):
        if self.sock is not None:
            self.sel.unregister(self.sock)
            self.sock.close()
        self.stop_watch()
        self.sock = self.bound = self.engine = self.error = None
        self.probing.clear()
        self.again.clear()

    def sync_watch(self, now):
        if self.role == "receive":
            self.stop_watch()
        elif self.watch is None or self.watch.poll() is not None:
            self.stop_watch()
            self.skip_first = True
            try:
                self.watch = self.start_watch()
            except OSError as e:
                return self.failed(now, "wl-paste not found" if isinstance(e, FileNotFoundError) else str(e))
            if getattr(self.watch, "stdout", None) is not None:
                self.sel.register(self.watch.stdout, selectors.EVENT_READ, "clip")
        self.again.clear()
        self.error = None

    def start_watch(self):
        if self.start_watch_fn is not None:
            return self.start_watch_fn(self.env)
        if self.read_fn is not None:
            return None
        return subprocess.Popen(
            ["wl-paste", "--watch", "echo", "c"],
            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL, env=self.env, text=True, bufsize=1,
        )

    def stop_watch(self):
        if self.watch is None:
            return
        if getattr(self.watch, "stdout", None) is not None:
            self.sel.unregister(self.watch.stdout)
        waits.end(self.watch, 1)
        self.watch = None

    def use(self, env, now):
        self.env = env
        if self.watch is not None:
            self.stop_watch()
            self.sync_watch(now)

    def send(self, data, address):
        try:
            self.sock.sendto(data, address)
        except OSError:
            pass

    def unconnected(self):
        engine = self.engine
        there = {(ip, port) for ip, port, fp in config.targets(self.cfg) if fp not in engine.sessions}
        seen = {a for fp, a in engine.learned.items() if fp in engine.trusted and fp not in engine.sessions and config.is_local_addr(a[0])}
        return sorted(there | seen)

    def probe(self, now):
        there = self.unconnected()
        if not there:
            self.probing.clear()
            return
        for address in there:
            self.send(self.engine.probe_packet(), address)
        self.probing.fail(now)

    def probe_anew(self, now):
        self.probing.clear()
        self.probe(now)

    def retry_now(self):
        self.key.again.clear()
        self.again.clear()

    def read_socket(self, now):
        for _ in range(256):
            try:
                packet, address = self.sock.recvfrom(2048)
            except OSError:
                return
            self.engine.datagram(packet, address, now)

    def read_watch(self, now):
        if not self.watch.stdout.readline():
            self.stop_watch()
            self.failed(now, "wl-paste watcher exited")
        elif self.skip_first:
            self.skip_first = False
        else:
            self.copied(now)

    def tick(self, now):
        if self.engine is None:
            return
        if self.engine.tick(now):
            self.probing.delay = self.probing.first
        if not self.unconnected():
            self.probing.clear()
        elif self.probing.ready(now):
            self.probe(now)

    def next_deadline(self, now):
        if self.engine is None:
            return self.again.left(now)
        probe = (self.probing.left(now) or 0.0) if self.unconnected() else None
        return waits.soonest(self.again.left(now), self.engine.next_deadline(now), probe)

    def may_send(self):
        return self.engine is not None and self.role != "receive" and not self.locked()

    def reaches(self, now):
        if not self.engine.sessions:
            self.probe_anew(now)
        return bool(self.engine.sessions)

    def broadcast(self, blob, now):
        self.engine.broadcast(blob, now)
        self.last_out = int(time.time())
        self.changed()

    def send_file(self, path, now):
        if not self.cfg["files"] or not self.may_send():
            return False
        try:
            blob = clip.pack_file_message(path, max_bytes=config.file_max(self.cfg))
        except (OSError, ValueError):
            return False
        if not self.reaches(now):
            return False
        self.broadcast(blob, now)
        return True

    def copied(self, now):
        """Something was copied here: to the others with it, unless this computer only receives or is locked."""
        if not self.may_send():
            return False
        got = self.read_fn() if self.read_fn is not None else read_clipboard(self.cfg, self.env)
        if got is None:
            return False
        mime, data = got
        if mime == "text/uri-list":
            files = clip.batch(clip.parse_file_uris(data), config.file_max(self.cfg)) if self.cfg["files"] else []
            if not self.files_echo.is_new(clip.files_mark(files), now):
                return False
            return any([self.send_file(path, now) for path in files])
        if not self.cfg["clipboard"] or not 0 < len(data) <= config.clipboard_max(self.cfg):
            return False
        print_of = clip.content_hash(mime, data)
        if not self.echo.should_send(print_of) or not self.reaches(now):
            return False
        self.echo.sent(print_of)
        self.broadcast(clip.pack_message(mime, data), now)
        return True

    def received(self, _fp, blob):
        # why: a computer that only gives, and a locked one, take nothing from outside
        if self.role == "give" or not config.clipboard_wanted(self.cfg) or self.locked():
            return
        parsed = clip.unpack_message(blob, max_bytes=config.channel_max(self.cfg))
        if parsed is None:
            return
        if parsed[0] == clip.FILE_MIME:
            taken = self.cfg["files"] and self.take_file(parsed[1])
        else:
            taken = self.cfg["clipboard"] and len(parsed[1]) <= config.clipboard_max(self.cfg) and self.take_copy(*parsed)
        if taken:
            self.last_in = int(time.time())
            self.changed()

    def take_file(self, data):
        most = config.file_max(self.cfg)
        unpacked = clip.unpack_file_payload(data, max_bytes=most)
        if unpacked is None:
            return False
        name, content, digest = unpacked
        try:
            saved = clip.save_received_file(clip.default_receive_dir(self.cfg), name, content, digest, max_bytes=most)
        except (OSError, ValueError) as e:
            config.log("could not save received file %r: %s" % (clip.sanitize_filename(name), e))
            return False
        self.last_file = os.path.basename(saved)
        return True

    def take_copy(self, mime, data):
        self.echo.was_set(clip.content_hash(mime, data))
        if self.write_fn is not None:
            self.write_fn(mime, data)
            return True
        return write_clipboard(mime, data, self.env)
