#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Files and texts to and from near devices with the protocol of LocalSend 2.2 (github.com/localsend/protocol).

  nearby.py [--visible nobody|known|all] [--look] [--name NAME] [--folder DIR] [--trust]

Runs until its stdin closes. Every line of stdin is a wish, every line of stdout an event, both JSON.
  {"do": "visible", "to": "nobody|known|all"}   who may send to this computer
  {"do": "look", "on": true}                     find devices; events "devices"
  {"do": "send", "to": ID, "files": [PATH], "text": TEXT, "pin": PIN}
  {"do": "answer", "id": ID, "yes": true, "known": true}   known: remember the device
  {"do": "cancel", "id": ID}
  {"do": "forget", "id": ID}
Events: ready, devices, ask, asked (the question is gone), progress, done, text, known, error.

Who is who: the SHA-256 of the certificate. Python cannot ask a sender for its certificate, so a known sender is
proven by calling it back at its address. --trust takes files of known devices without a question.
Received names are never trusted: no way out of the folder, never over another file, nothing is opened.
"""

import argparse
import fcntl
import hashlib
import hmac
import http.client
import ipaddress
import json
import mimetypes
import os
import re
import secrets
import select
import shutil
import socket
import ssl
import struct
import subprocess
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlencode, urlsplit

GROUP, PORT = "224.0.0.167", 53317
API = "/api/localsend/v2/"
STATE = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "muda/near"
# Only for a sandbox without a network: two of them on one computer find each other
LOOPBACK = os.environ.get("MUDA_NESTED") == "1"
BLOCK = 256 * 1024
MAX_JSON = 8 * 1024 * 1024
MAX_FILES = 20000
WAIT_YES = 120
# Virtual networks of containers, machines and tunnels have nobody to send to
VIRTUAL = re.compile(r"^(docker|br-|veth|virbr|vnet|tun|tap|wg|tailscale|zt|muda|podman|lxc)")

out_lock = threading.Lock()


def say(event, **more):
    with out_lock:
        try:
            print(json.dumps({"event": event, **more}, ensure_ascii=False), flush=True)
        except BrokenPipeError:
            os._exit(0)


def clean(text, most=80):
    """One line that cannot draw anything odd."""
    return re.sub(r"[\x00-\x1f\x7f-\x9f\u200b-\u200f\u2028-\u202e\u2066-\u2069]", " ", str(text or "")).strip()[:most]


def write(path, value):
    part = path.with_name(f".{path.name}.{os.getpid()}.part")
    try:
        with open(os.open(part, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w") as f:
            json.dump(value, f, indent=1)
        part.replace(path)
    except BaseException:
        part.unlink(missing_ok=True)
        raise


def networks():
    """[(address, mask)] of the real networks that are up."""
    found = []
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
        for _, name in socket.if_nameindex():
            ask = struct.pack("256s", name.encode()[:15])
            try:
                flags = struct.unpack("H", fcntl.ioctl(s, 0x8913, ask)[16:18])[0]
                address = socket.inet_ntoa(fcntl.ioctl(s, 0x8915, ask)[20:24])
                mask = socket.inet_ntoa(fcntl.ioctl(s, 0x891B, ask)[20:24])
            except OSError:
                continue
            loop = bool(flags & 0x8)
            if flags & 0x1 and (LOOPBACK if loop else flags & 0x1000 and not VIRTUAL.match(name)):
                found.append((address, mask))
    return found


def near(address):
    try:
        ip = ipaddress.ip_address(address)
    except ValueError:
        return False
    return ip.is_private or ip.is_link_local


class Problem(Exception):
    pass


class Identity:
    def __init__(self, name):
        STATE.mkdir(parents=True, exist_ok=True, mode=0o700)
        self.key, self.cert = STATE / "key.pem", STATE / "cert.pem"
        if not self._valid():
            if not shutil.which("openssl"):
                raise Problem("missing:openssl")
            old = os.umask(0o077)
            key_tmp, cert_tmp = STATE / f".key.{os.getpid()}.pem", STATE / f".cert.{os.getpid()}.pem"
            try:
                subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-sha256", "-days", "3650",
                                "-subj", "/CN=LocalSend User", "-keyout", str(key_tmp), "-out", str(cert_tmp)],
                               check=True, capture_output=True, timeout=30)
                key_tmp.replace(self.key)
                cert_tmp.replace(self.cert)
            except (subprocess.SubprocessError, OSError) as e:
                key_tmp.unlink(missing_ok=True)
                cert_tmp.unlink(missing_ok=True)
                raise Problem("certificate") from e
            finally:
                os.umask(old)
        self.id = hashlib.sha256(ssl.PEM_cert_to_DER_cert(self.cert.read_text())).hexdigest().upper()
        self.name = clean(name, 40) or "Linux"

    def _valid(self):
        if not (self.key.is_file() and self.cert.is_file()):
            return False
        try:
            ssl.PEM_cert_to_DER_cert(self.cert.read_text())
            self.server()
            return True
        except (OSError, ValueError, ssl.SSLError):
            return False

    def server(self):
        c = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        c.minimum_version = ssl.TLSVersion.TLSv1_2
        c.load_cert_chain(self.cert, self.key)
        return c

    def client(self):
        c = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
        c.minimum_version = ssl.TLSVersion.TLSv1_2
        c.check_hostname = False
        c.verify_mode = ssl.CERT_NONE  # there is no authority: the fingerprint is compared in connect()
        c.load_cert_chain(self.cert, self.key)
        return c


class Near:
    def __init__(self, args):
        self.me = Identity(args.name or socket.gethostname())
        self.folder = Path(args.folder).expanduser() if args.folder else Path.home() / "Downloads"
        self.visible, self.trust = args.visible, args.trust
        self.looking = False
        self.lock = threading.RLock()
        self.devices = {}       # fingerprint: { id, name, model, type, host, port, seen }
        self.known = self.read_known()
        self.asks = {}          # id: Ask
        self.session = None     # the one transfer that comes in
        self.sending = {}       # id: threading.Event that ends it
        self.refused = {}       # address: [times]
        self.listener = None
        self.port = self.open_server()

    # ---- What is remembered ----

    def read_known(self):
        try:
            stored = json.loads((STATE / "known.json").read_text())
            return {k: clean(v) for k, v in stored["devices"].items()}
        except (OSError, ValueError, KeyError, AttributeError):
            return {}

    def tell_known(self, save=False):
        if save:
            write(STATE / "known.json", {"version": 1, "devices": self.known})
        say("known", devices=[{"id": k, "name": v} for k, v in self.known.items()])

    # ---- Finding ----

    def card(self, **more):
        return {"alias": self.me.name, "version": "2.1", "deviceModel": "Linux", "deviceType": "desktop",
                "fingerprint": self.me.id, "port": self.port, "protocol": "https", "download": False, **more}

    def open_server(self):
        near_self = self

        class Server(ThreadingHTTPServer):
            daemon_threads = True
            allow_reuse_address = True
            places = threading.BoundedSemaphore(32)

            def process_request(self, request, address):
                if not near(address[0]) or not self.places.acquire(blocking=False):
                    return self.shutdown_request(request)
                super().process_request(request, address)

            def process_request_thread(self, request, address):
                try:
                    super().process_request_thread(request, address)
                finally:
                    self.places.release()

            def finish_request(self, request, address):
                # In its own thread, so nobody can hold up the others with half a greeting
                request.settimeout(15)
                with near_self.tls.wrap_socket(request, server_side=True) as safe:
                    self.RequestHandlerClass(safe, address, self)

            def handle_error(self, request, address):
                pass  # broken connections are the other side's business

        self.tls = self.me.server()
        Answer.near = self
        for port in (PORT, 0):
            try:
                self.http = Server(("0.0.0.0", port), Answer)
                break
            except OSError:
                if port == 0:
                    raise
        threading.Thread(target=self.http.serve_forever, daemon=True).start()
        return self.http.server_address[1]

    def announce(self, answer=False, only=None):
        data = json.dumps(self.card(announce=not answer)).encode()
        for address, _ in networks():
            with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
                s.setsockopt(socket.IPPROTO_IP, socket.IP_MULTICAST_IF, socket.inet_aton(address))
                s.setsockopt(socket.IPPROTO_IP, socket.IP_MULTICAST_TTL, 1)
                try:
                    s.sendto(data, (GROUP, PORT))
                except OSError:
                    pass

    def hear(self):
        """Announcements of the others. Sleeps in the kernel until one comes."""
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEPORT, 1)
        s.bind(("", PORT))
        joined = set()

        def join():
            for address, _ in networks():
                if address not in joined:
                    try:
                        s.setsockopt(socket.IPPROTO_IP, socket.IP_ADD_MEMBERSHIP, socket.inet_aton(GROUP) + socket.inet_aton(address))
                        joined.add(address)
                    except OSError:
                        pass

        self.join = join
        join()
        while True:
            data, (host, _) = s.recvfrom(65535)
            try:
                card = json.loads(data)
                if not near(host) or card.get("fingerprint", "").upper() == self.me.id:
                    continue
                self.seen(card, host)
                if card.get("announce") and self.shows(card["fingerprint"].upper()):
                    threading.Thread(target=self.reply, args=(card, host), daemon=True).start()
            except (ValueError, KeyError, AttributeError, TypeError, RuntimeError):
                continue  # RuntimeError: nested too deep, or too many at once. One bad packet must not end the listening

    def shows(self, who):
        """Whether this device may see us."""
        return self.looking or self.visible == "all" or self.visible == "known" and who in self.known

    def reply(self, card, host):
        try:
            self.register(host, int(card["port"]), 3)
        except (OSError, ValueError, KeyError, Problem, http.client.HTTPException):
            self.announce(answer=True)

    def register(self, host, port, timeout):
        c, who = self.connect(host, port, timeout=timeout)
        try:
            c.request("POST", API + "register", json.dumps(self.card()), {"Content-Type": "application/json"})
            r = c.getresponse()
            body = json.loads(r.read(65536)) if r.status == 200 else None
        finally:
            c.close()
        if isinstance(body, dict):
            self.seen({**body, "fingerprint": who, "port": port, "protocol": "https"}, host)

    def seen(self, card, host):
        who = str(card.get("fingerprint", "")).upper()
        port = card.get("port", PORT)
        if not re.fullmatch(r"[0-9A-F]{64}", who) or card.get("protocol") != "https":
            return  # without encryption anybody in the network could read along
        if who == self.me.id or not isinstance(port, int) or not 0 < port < 65536:
            return
        kind = card.get("deviceType")
        with self.lock:
            if who not in self.devices and len(self.devices) >= 200:
                return
            before = {k: v for k, v in self.devices.get(who, {}).items() if k != "seen"}
            now = {"id": who, "name": clean(card.get("alias"), 40) or "?", "model": clean(card.get("deviceModel"), 40),
                   "type": kind if kind in ("mobile", "desktop", "web", "headless", "server") else "desktop",
                   "host": host, "port": port, "known": who in self.known}
            self.devices[who] = {**now, "seen": time.monotonic()}
        if now != before:
            self.tell_devices()

    def tell_devices(self):
        if self.looking:
            with self.lock:
                say("devices", devices=[{k: d[k] for k in ("id", "name", "model", "type", "host", "known")}
                                        for d in sorted(self.devices.values(), key=lambda d: d["name"].lower())])

    def look(self):
        """While the user looks: call now and then, forget those that do not answer."""
        started = time.monotonic()
        scanned = False
        for wait in (0, 0.5, 1.5, 2, *[8] * 10000):
            time.sleep(wait)
            if not self.looking:
                return
            self.join()
            self.announce()
            with self.lock:
                old = [k for k, d in self.devices.items() if time.monotonic() - d["seen"] > 40]
                for k in old:
                    del self.devices[k]
            if old:
                self.tell_devices()
            # Networks that do not carry the call: ask each address once, as LocalSend does
            if not scanned and not self.devices and time.monotonic() - started > 3.5:
                scanned = True
                self.scan()

    def scan(self):
        hosts = []
        for address, mask in networks():
            net = ipaddress.ip_network(f"{address}/{mask}", strict=False)
            if net.prefixlen < 24:
                net = ipaddress.ip_network(f"{address}/24", strict=False)
            hosts += [str(h) for h in net.hosts() if str(h) != address]
        places = threading.BoundedSemaphore(48)

        def one(host):
            try:
                self.register(host, PORT, 1)
            except (OSError, ValueError, Problem, http.client.HTTPException):
                pass
            finally:
                places.release()

        for host in hosts[:1024]:
            if not self.looking:
                return
            places.acquire()
            threading.Thread(target=one, args=(host,), daemon=True).start()

    def connect(self, host, port, who=None, timeout=10):
        """An encrypted connection, and whose it is. With who: only if it is that device."""
        raw = socket.create_connection((host, port), timeout)
        try:
            safe = self.me.client().wrap_socket(raw)
        except BaseException:
            raw.close()
            raise
        is_ = hashlib.sha256(safe.getpeercert(True)).hexdigest().upper()
        if who and not hmac.compare_digest(is_, who):
            safe.close()
            raise Problem("stranger")
        c = http.client.HTTPSConnection(host, port, timeout=timeout)
        c.sock = safe
        return c, is_

    # ---- Sending ----

    def collect(self, paths):
        """{ id: (path, size, name) }. Folders with all that is in them; links are left out."""
        files = {}

        def add(path, name):
            if len(files) >= MAX_FILES:
                raise Problem("many")
            files[str(len(files))] = (path, path.stat().st_size, name)

        for p in map(Path, paths):
            if p.is_dir():
                top = p.resolve().name or "files"
                for folder, _, names in os.walk(p):
                    for n in sorted(names):
                        f = Path(folder) / n
                        if f.is_file() and not f.is_symlink() and os.access(f, os.R_OK):
                            add(f, f"{top}/{f.relative_to(p)}")
            elif p.is_file() and os.access(p, os.R_OK):
                add(p, p.name)
            else:
                raise Problem("file")
        if not files:
            raise Problem("file")
        return files

    def send(self, wish):
        job = str(wish.get("id") or secrets.token_hex(4))
        end = threading.Event()
        self.sending[job] = end
        session = None
        device = None
        try:
            with self.lock:
                device = dict(self.devices.get(str(wish.get("to")), {}))
            if not device:
                raise Problem("gone")
            text = wish.get("text")
            if text:
                data = text.encode()
                files, sources = {"0": {"id": "0", "fileName": "message.txt", "size": len(data), "fileType": "text/plain", "preview": text}}, {"0": data}
            else:
                sources = self.collect(wish.get("files", []))
                files = {i: {"id": i, "fileName": name, "size": size, "fileType": mimetypes.guess_type(name)[0] or "application/octet-stream"}
                         for i, (_, size, name) in sources.items()}
            total = sum(f["size"] for f in files.values())
            say("progress", id=job, way="out", name=device["name"], state="waiting", done=0, total=total, files=len(files))
            c, _ = self.connect(device["host"], device["port"], device["id"])
            self.open_line(c, end)
            query = "?" + urlencode({"pin": wish["pin"]}) if wish.get("pin") else ""
            c.sock.settimeout(600)  # a person decides
            c.request("POST", API + "prepare-upload" + query, json.dumps({"info": self.card(), "files": files}), {"Content-Type": "application/json"})
            r = c.getresponse()
            body = r.read(MAX_JSON)
            if r.status not in (200, 204):
                raise Problem({401: "pin", 403: "refused", 409: "busy", 429: "often"}.get(r.status, "other"))
            if r.status == 200:
                said = json.loads(body)
                session, tokens = str(said["sessionId"]), said["files"]
                total = sum(files[i]["size"] for i in tokens if i in files)
                done, told = 0, 0.0
                for i in files:
                    if i not in tokens:
                        continue
                    if text:
                        chunks, size = iter([sources[i]]), len(sources[i])
                    else:
                        path, size, _ = sources[i]
                        chunks = self.chunks(path, size)

                    def counted():
                        nonlocal done, told
                        for chunk in chunks:
                            if end.is_set():
                                raise Problem("cancelled")
                            yield chunk
                            done += len(chunk)
                            if time.monotonic() - told > 0.2:
                                told = time.monotonic()
                                say("progress", id=job, way="out", name=device["name"], state="moving", done=done, total=total, files=len(tokens))

                    c, _ = self.connect(device["host"], device["port"], device["id"], 30)
                    self.open_line(c, end)
                    c.request("POST", API + "upload?" + urlencode({"sessionId": session, "fileId": i, "token": tokens[i]}), counted(),
                              {"Content-Length": str(size), "Content-Type": files[i]["fileType"]})
                    r = c.getresponse()
                    r.read(65536)
                    c.close()
                    if r.status != 200:
                        raise Problem({403: "refused", 409: "busy"}.get(r.status, "other"))
            say("done", id=job, way="out", name=device["name"], files=len(files), text=bool(text))
        except (Problem, OSError, ValueError, KeyError, TypeError, AttributeError, http.client.HTTPException) as e:
            word = "cancelled" if end.is_set() else str(e) if isinstance(e, Problem) else "lost"
            if session and device:
                self.tell_cancel(device, session)
            say("error", id=job, way="out", name=(device or {}).get("name", ""), word=word)
        finally:
            end.set()
            self.sending.pop(job, None)

    @staticmethod
    def chunks(path, size):
        """Exactly the announced number of bytes; a file that changed meanwhile ends the transfer."""
        with open(path, "rb") as f:
            left = size
            while left:
                data = f.read(min(BLOCK, left))
                if not data:
                    raise Problem("changed")
                left -= len(data)
                yield data

    @staticmethod
    def open_line(c, end):
        """Closes the connection as soon as the user cancels, also while it waits for the other side."""
        sock = c.sock

        def wait():
            end.wait()
            try:
                sock.shutdown(socket.SHUT_RDWR)
            except OSError:
                pass

        threading.Thread(target=wait, daemon=True).start()

    def tell_cancel(self, device, session):
        try:
            c, _ = self.connect(device["host"], device["port"], device["id"], 3)
            c.request("POST", API + "cancel?" + urlencode({"sessionId": session}))
            c.getresponse()
            c.close()
        except (OSError, Problem, http.client.HTTPException):
            pass

    # ---- Receiving: the questions ----

    def proven(self, card, host):
        """A known device, and really that one: its address answers with its certificate."""
        who = str(card.get("fingerprint", "")).upper()
        if who not in self.known:
            return False
        try:
            c, _ = self.connect(host, int(card.get("port", 0)), who, 3)
            c.close()
            return True
        except (OSError, ValueError, TypeError, Problem, OverflowError):
            return False

    def often(self, host):
        """Somebody who was refused twice in two minutes does not get to ask again."""
        now = time.monotonic()
        for addr, times in list(self.refused.items()):
            kept = [t for t in times if now - t < 120]
            if kept:
                self.refused[addr] = kept
            else:
                self.refused.pop(addr, None)
        return len(self.refused.get(host, ())) >= 2


class Ask:
    def __init__(self):
        self.ready = threading.Event()
        self.yes = False
        self.known = False


class Session:
    def __init__(self, host, name, files, folder):
        self.id = secrets.token_urlsafe(16)
        self.host, self.name, self.files, self.folder = host, name, files, folder
        self.tokens = {i: secrets.token_urlsafe(16) for i in files}
        self.total = sum(f["size"] for f in files.values())
        self.lock = threading.Lock()
        self.busy, self.saved = set(), {}
        self.tops = {}
        self.done, self.told, self.last = 0, 0.0, time.monotonic()
        self.over = False


def safe_parts(name):
    """The parts of a received name, none of which leads anywhere else."""
    parts = []
    for p in re.split(r"[/\\]+", str(name)):
        p = re.sub(r"[\x00-\x1f\x7f-\x9f\u200e\u200f\u202a-\u202e\u2066-\u2069:*?\"<>|]", "_", p).strip().lstrip(".").strip()
        while len(p.encode(errors="replace")) > 180:
            stem, dot, end = p.rpartition(".")
            p = f"{stem[:-1]}.{end}" if dot and len(end) < 12 and stem else p[:-1]
        if p:
            parts.append(p.encode(errors="replace").decode())
    return parts[-8:] or ["file"]


def free_name(folder, name, make):
    """Makes the first name that does not exist yet: "a.txt", "a (2).txt"..."""
    stem, dot, end = name.rpartition(".")
    if not dot or not stem or len(end) > 10:
        stem, end = name, ""
    for n in range(1, 10000):
        path = folder / (name if n == 1 else f"{stem} ({n}){'.' + end if end else ''}")
        try:
            make(path)
            return path
        except FileExistsError:
            continue
    raise OSError("no free name")


def claim(path):
    os.close(os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o644))


class Answer(BaseHTTPRequestHandler):
    near = None
    protocol_version = "HTTP/1.1"
    server_version, sys_version = "LocalSend", ""

    def log_message(self, *args):
        pass

    def give(self, status, value=None):
        data = b"" if value is None else json.dumps(value).encode()
        self.send_response(status)
        if status != 204:
            self.send_header("Content-Length", str(len(data)))
        self.send_header("Connection", "close")
        if data:
            self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(data)
        self.close_connection = True

    def no(self, status, text):
        self.give(status, {"message": text})

    def json(self):
        size = int(self.headers.get("Content-Length") or -1)
        if size < 0:
            data = b"".join(self.body(MAX_JSON))
        elif size > MAX_JSON:
            raise ValueError
        else:
            data = self.rfile.read(size)
        value = json.loads(data)
        if not isinstance(value, dict):
            raise ValueError
        return value

    def body(self, most):
        """The bytes of the request, whether counted or in chunks; ValueError when there are more than most."""
        seen = 0
        if self.headers.get("Transfer-Encoding", "").lower() == "chunked":
            while True:
                size = int(self.rfile.readline(64).split(b";")[0], 16)
                if size < 0 or seen + size > most:
                    raise ValueError
                seen += size
                left = size
                while left:
                    data = self.rfile.read(min(BLOCK, left))
                    if not data:
                        raise ConnectionError
                    left -= len(data)
                    yield data
                self.rfile.readline(1024)
                if size == 0:
                    return
        left = int(self.headers.get("Content-Length") or 0)
        if not 0 <= left <= most:
            raise ValueError
        while left:
            data = self.rfile.read(min(BLOCK, left))
            if not data:
                raise ConnectionError
            left -= len(data)
            yield data

    def do_GET(self):
        near = self.near
        if urlsplit(self.path).path == API + "info" and (near.visible == "all" or near.looking):
            return self.give(200, {k: v for k, v in near.card().items() if k not in ("port", "protocol")})
        self.no(404, "Not found")

    def do_POST(self):
        url = urlsplit(self.path)
        query = {k: v[0] for k, v in parse_qs(url.query).items()}
        try:
            {"register": self.register, "prepare-upload": self.prepare, "upload": self.upload, "cancel": self.cancel}[url.path.removeprefix(API)](query)
        except KeyError:
            self.no(404, "Not found")
        except (ValueError, TypeError, AttributeError, RecursionError):
            self.no(400, "Invalid body")

    def register(self, _):
        near, card, host = self.near, self.json(), self.client_address[0]
        who = str(card.get("fingerprint", "")).upper()
        near.seen(card, host)
        if not near.shows(who):
            return self.no(403, "Not visible")
        self.give(200, {k: v for k, v in near.card().items() if k not in ("port", "protocol")})

    def prepare(self, _):
        near, host = self.near, self.client_address[0]
        wish = self.json()  # read before any answer, or the other side only sees a cut connection
        if near.visible == "nobody":
            return self.no(403, "Rejected")
        card = wish["info"]
        files = {}
        for i, f in wish["files"].items():
            size = f["size"]
            if not isinstance(size, int) or size < 0 or len(files) >= MAX_FILES:
                raise ValueError
            files[str(i)] = {"name": safe_parts(f.get("fileName")), "size": size, "sha256": str(f.get("sha256") or "").lower(),
                             "type": str(f.get("fileType") or ""), "preview": f.get("preview")}
        if not files:
            raise ValueError
        known = near.proven(card, host)
        if near.visible == "known" and not known:
            return self.no(403, "Rejected")
        with near.lock:
            if near.often(host):
                return self.no(429, "Too many requests")
            stale = near.session and time.monotonic() - near.session.last > 60
            if near.asks or near.session and not stale:
                return self.no(409, "Blocked by another session")
            if stale:
                near.session.over = True
                near.session = None
            question = secrets.token_hex(4)
            ask = near.asks[question] = Ask()
        name = clean(card.get("alias"), 40) or "?"
        one = next(iter(files.values()))
        text = one["preview"] if len(files) == 1 and one["type"].startswith("text/") and isinstance(one["preview"], str) else None
        total = sum(f["size"] for f in files.values())
        try:
            near.folder.mkdir(parents=True, exist_ok=True)
            room = text is not None or shutil.disk_usage(near.folder).free > total + 64 * 1024 * 1024
        except OSError:
            room = False
        try:
            if not room:
                say("error", id=question, way="in", name=name, word="space")
                return self.no(500, "No space")
            if known and near.trust:
                ask.yes = True
            else:
                say("ask", id=question, name=name, type=str(card.get("deviceType") or "desktop"), known=known, host=host, files=len(files), size=total,
                    names=["/".join(f["name"]) for f in list(files.values())[:5]], text=None if text is None else clean(text, 200))
                until = time.monotonic() + WAIT_YES
                while not ask.ready.wait(0.5) and time.monotonic() < until and not self.left():
                    pass
                say("asked", id=question)
        finally:
            with near.lock:
                near.asks.pop(question, None)
        if not ask.yes:
            if ask.ready.is_set():
                with near.lock:
                    near.refused.setdefault(host, []).append(time.monotonic())
            return self.no(403, "Rejected")
        who = str(card.get("fingerprint", "")).upper()
        if ask.known and re.fullmatch(r"[0-9A-F]{64}", who):
            with near.lock:
                near.known[who] = name
                # Only the device that has the certificate, never the one that names it
                if near.proven(card, host):
                    near.tell_known(save=True)
                else:
                    del near.known[who]
                    say("error", id=question, way="in", name=name, word="stranger")
        if text is not None:
            self.give(204)
            return say("text", name=name, text=text[:100000])
        with near.lock:
            s = near.session = Session(host, name, files, near.folder)
        self.give(200, {"sessionId": s.id, "files": s.tokens})
        say("progress", id=s.id, way="in", name=name, state="moving", done=0, total=s.total, files=len(files))

    def left(self):
        """The sender has closed the connection while the question was open."""
        try:
            ready, _, _ = select.select([self.connection], [], [], 0)
            return bool(ready) and self.connection.pending() == 0 and not self.connection.recv(1)
        except (OSError, ValueError):
            return True

    def session(self, query):
        s = self.near.session
        if not s or s.over or s.host != self.client_address[0] or not hmac.compare_digest(s.id, query.get("sessionId", "")):
            return None
        return s

    def upload(self, query):
        s = self.session(query)
        i = query.get("fileId", "")
        if not s or i not in s.files or not hmac.compare_digest(s.tokens[i], query.get("token", "")):
            return self.no(403, "Invalid token or IP address")
        with s.lock:
            if i in s.busy or i in s.saved:
                return self.no(409, "Blocked by another session")
            s.busy.add(i)
        f = s.files[i]
        part = None
        self.connection.settimeout(60)
        try:
            folder = s.folder
            if len(f["name"]) > 1:
                # A folder is always a new one, so what is in it cannot lead anywhere either
                with s.lock:
                    top = f["name"][0]
                    if top not in s.tops:
                        s.tops[top] = free_name(folder, top, os.mkdir)
                    folder = s.tops[top].joinpath(*f["name"][1:-1])
                    folder.mkdir(parents=True, exist_ok=True)
            part = folder / f".{secrets.token_hex(6)}.part"
            digest = hashlib.sha256()
            size = 0
            with open(os.open(part, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o644), "wb") as out:
                for data in self.body(f["size"]):
                    if s.over:
                        raise ConnectionError
                    out.write(data)
                    if f["sha256"]:
                        digest.update(data)
                    size += len(data)
                    with s.lock:
                        s.done += len(data)
                        s.last = time.monotonic()
                        tell = s.last - s.told > 0.2
                        if tell:
                            s.told = s.last
                    if tell:
                        say("progress", id=s.id, way="in", name=s.name, state="moving", done=s.done, total=s.total, files=len(s.files))
            if size != f["size"]:
                raise ConnectionError
            if f["sha256"] and not hmac.compare_digest(digest.hexdigest(), f["sha256"]):
                self.fail(s, "damaged")
                return self.no(422, "Checksum mismatch")
            path = free_name(folder, f["name"][-1], claim)
            os.replace(part, path)
            part = None
        except (OSError, ValueError) as e:
            self.fail(s, "space" if isinstance(e, OSError) and e.errno == 28 else "lost")
            return self.no(500, "Not saved")
        finally:
            with s.lock:
                s.busy.discard(i)
            if part:
                part.unlink(missing_ok=True)
        with s.lock:
            s.saved[i] = path
            whole = len(s.saved) == len(s.files) and not s.over
            if whole:
                s.over = True
        self.give(200)
        if whole:
            self.near.session = None
            first = next(iter(s.tops.values()), path)
            say("done", id=s.id, way="in", name=s.name, files=len(s.files), path=str(first), folder=str(s.folder))

    def fail(self, s, word):
        with s.lock:
            told, s.over = s.over, True
        if not told:
            self.near.session = None
            say("error", id=s.id, way="in", name=s.name, word=word)

    def cancel(self, query):
        s = self.session(query)
        if s:
            self.fail(s, "cancelled")
        self.give(200)


def obey(near, wish):
    do = wish.get("do")
    if do == "visible" and wish.get("to") in ("nobody", "known", "all"):
        near.visible = wish["to"]
        if near.visible == "all":
            near.join()
            near.announce()
    elif do == "look":
        on = bool(wish.get("on"))
        if on and not near.looking:
            near.looking = True
            near.tell_devices()
            threading.Thread(target=near.look, daemon=True).start()
        near.looking = on
    elif do == "send":
        threading.Thread(target=near.send, args=(wish,), daemon=True).start()
    elif do == "answer" and wish.get("id") in near.asks:
        ask = near.asks[wish["id"]]
        ask.yes, ask.known = wish.get("yes") is True, wish.get("known") is True
        ask.ready.set()
    elif do == "cancel":
        if wish.get("id") in near.sending:
            near.sending[wish["id"]].set()
        s = near.session
        if s and s.id == wish.get("id"):
            s.over, near.session = True, None
            say("error", id=s.id, way="in", name=s.name, word="cancelled")
    elif do == "forget":
        near.known.pop(wish.get("id"), None)
        near.tell_known(save=True)
    elif do == "trust":
        near.trust = wish.get("on") is True


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--visible", choices=("nobody", "known", "all"), default="nobody")
    p.add_argument("--look", action="store_true")
    p.add_argument("--trust", action="store_true")
    p.add_argument("--name", default="")
    p.add_argument("--folder", default="")
    try:
        near = Near(p.parse_args())
    except (Problem, OSError) as e:
        say("error", id="", way="", name="", word=str(e) if isinstance(e, Problem) else "port")
        return 1
    near.join = lambda: None
    threading.Thread(target=near.hear, daemon=True).start()
    time.sleep(0.05)
    say("ready", id=near.me.id, name=near.me.name, port=near.port)
    near.tell_known()
    if near.visible == "all":
        near.announce()
    if p.parse_args().look:
        obey(near, {"do": "look", "on": True})
    for line in sys.stdin:
        try:
            wish = json.loads(line)
            obey(near, wish)
        except (ValueError, AttributeError, TypeError):
            continue
    return 0


if __name__ == "__main__":
    sys.exit(main())
