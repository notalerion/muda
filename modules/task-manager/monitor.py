#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Data source of the task manager window. Reads /proc and /sys, standard library only.

Writes one JSON object per line. Reads commands from stdin, one JSON object per line:
  {"do": "view", "page": "processes"|"performance"|"startup"|"services"|"settings"|"", "device": "cpu", "interval": 1.0}
                                          what to sample; "" or unseen window samples nothing
  {"do": "end", "tasks": [[pid, start], ...]}   end these processes, never a reused pid
  {"do": "startup", "id": "x.desktop", "on": true}
  {"do": "service", "name": "x.service", "user": true, "verb": "start"|"stop"|"restart"}
Ends when stdin closes, so nothing stays behind when the window is gone.
"""
import fcntl
import json
import os
import pwd
import re
import select
import signal
import socket
import struct
import subprocess
import sys
import time
from pathlib import Path

ME = os.getuid()
OWN_PID = os.getppid()
TICK = os.sysconf("SC_CLK_TCK")
PAGE = os.sysconf("SC_PAGE_SIZE")
CPUS = os.cpu_count() or 1
KILL_AFTER = 3.0  # seconds between asking a program to end and forcing it

# Without these the session, its sound or its shell is gone: the window asks first
CRITICAL = {"hyprland", "start-hyprland", "quickshell", "qs", "xwayland", "systemd", "(sd-pam)", "dbus-broker",
            "dbus-broker-launch", "dbus-broker-lau", "dbus-daemon", "pipewire", "pipewire-pulse", "wireplumber",
            "sddm-helper", "greetd", "login", "uwsm", "xdg-desktop-portal", "xdg-desktop-por", "polkitd"}

CRITICAL_SERVICES = re.compile(r"(dbus|pipewire|wireplumber|systemd-|user@|session-|xdg-desktop-portal|polkit|sddm|greetd|"
                               r"gdm|lightdm|hypr|muda|wayland-|uwsm|quickshell|graphical-session)")
RE_NUM_VER = re.compile(r"[\d.]+")
RE_INTERP = re.compile(r"(python|perl|ruby|node|bash|sh|zsh|electron)[\d.]*")
RE_SCRIPT = re.compile(r"\S*/[^/\s]+")
RE_IO = re.compile(r"^(?:read|write)_bytes: (\d+)", re.M)
RE_DRM_CLIENT = re.compile(r"^drm-client-id:\s*(\d+)", re.M)
RE_DRM_ENGINE = re.compile(r"^drm-engine-(?!capacity)\S+:\s*(\d+) ns", re.M)
RE_MEMINFO = re.compile(r"^(\S+):\s+(\d+)", re.M)
RE_SKIP_BLOCK = re.compile(r"(loop|ram|zram|dm-|md|sr|fd)")


def read(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read()
    except OSError:
        return ""


def read_first_line(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.readline()
    except OSError:
        return ""


def number(path, default=0):
    try:
        return int(read(path))
    except ValueError:
        return default


def run(*cmd, timeout=5):
    try:
        done = subprocess.run(cmd, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=timeout)
        return done.returncode, done.stdout, done.stderr
    except (OSError, subprocess.TimeoutExpired) as error:
        return 1, "", str(error)


def user_name(uid, seen={}):
    if uid not in seen:
        try:
            seen[uid] = pwd.getpwuid(uid).pw_name
        except KeyError:
            seen[uid] = str(uid)
    return seen[uid]


class Hypr:
    """Direct UNIX-socket link to Hyprland: tracks windows and whether Task Manager is actually seen."""

    VIS_EVENTS = ("openwindow>>", "closewindow>>", "movewindow>>", "movewindowv2>>",
                  "workspace>>", "workspacev2>>", "activespecial>>", "activespecialv2>>",
                  "focusedmon>>", "focusedmonv2>>", "monitoradded>>", "monitorremoved>>", "pin>>")
    TITLE_EVENTS = ("windowtitle>>", "windowtitlev2>>")

    def __init__(self):
        sig = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", "")
        xdg = os.environ.get("XDG_RUNTIME_DIR", "")
        base = f"{xdg}/hypr/{sig}" if sig and xdg else ""
        self.cmd_path = f"{base}/.socket.sock" if base and os.path.exists(f"{base}/.socket.sock") else ""
        self.evt_path = f"{base}/.socket2.sock" if base and os.path.exists(f"{base}/.socket2.sock") else ""
        self.sock = None
        self.buf = ""
        self.dirty = True
        self.clients = []
        self.seen = True
        self.connect()
        if self.cmd_path:
            self.refresh()

    def connect(self):
        if not self.evt_path or self.sock is not None:
            return
        try:
            s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            s.settimeout(0.5)
            s.connect(self.evt_path)
            s.setblocking(False)
            self.sock = s
        except OSError:
            self.sock = None

    def query(self, payload):
        if not self.cmd_path:
            return None
        try:
            with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
                s.settimeout(0.5)
                s.connect(self.cmd_path)
                s.sendall(payload)
                parts = []
                while True:
                    chunk = s.recv(65536)
                    if not chunk:
                        break
                    parts.append(chunk)
            return json.loads(b"".join(parts).decode("utf-8", "replace"))
        except (OSError, ValueError):
            return None

    def refresh(self):
        if not self.cmd_path:
            self.dirty = False
            return
        found = self.query(b"j/clients")
        if not isinstance(found, list):
            return
        self.clients = [{"pid": w.get("pid", 0), "class": w.get("class", ""), "title": w.get("title", "")} for w in found]
        mine = [w for w in found if w.get("pid") == OWN_PID or w.get("class") == "muda-task-manager"]
        if mine:
            monitors = self.query(b"j/monitors")
            active_ws, active_special = set(), set()
            if isinstance(monitors, list):
                for m in monitors:
                    if m.get("disabled"):
                        continue
                    ws_id = (m.get("activeWorkspace") or {}).get("id")
                    if ws_id is not None:
                        active_ws.add(ws_id)
                    sp_name = (m.get("specialWorkspace") or {}).get("name")
                    if sp_name:
                        active_special.add(sp_name)

            def window_seen(w):
                if not w.get("mapped", True) or w.get("hidden", False) or not w.get("visible", True):
                    return False
                ws = w.get("workspace") or {}
                name = ws.get("name") or ""
                if name == "special:minimized":
                    return False
                if w.get("pinned"):
                    return True
                if name.startswith("special:"):
                    return name in active_special
                return not active_ws or ws.get("id") in active_ws

            self.seen = any(window_seen(w) for w in mine)
        self.dirty = False

    def windows(self):
        if self.dirty or self.sock is None:
            self.refresh()
        return self.clients

    def on_readable(self):
        if self.sock is None:
            return False
        try:
            raw = self.sock.recv(65536)
        except BlockingIOError:
            return False
        except OSError:
            raw = b""
        if not raw:
            try:
                self.sock.close()
            except OSError:
                pass
            self.sock = None
            return False
        *lines, self.buf = (self.buf + raw.decode("utf-8", "replace")).split("\n")
        was_seen = self.seen
        if any(line.startswith(self.VIS_EVENTS) for line in lines):
            self.refresh()
        elif any(line.startswith(self.TITLE_EVENTS) for line in lines):
            self.dirty = True
        return not was_seen and self.seen


class Processes:
    def __init__(self):
        self.known = {}   # pid -> facts that never change while the start time is the same
        self.before = {}  # pid -> (start, cpu ticks, disk bytes, gpu ns)
        self.sockets = {}  # socket inode -> cumulative tcp bytes
        self.inode_pid = {}  # socket inode -> pid
        self.nl = None
        self.at = 0.0
        self.scan = 0

    @staticmethod
    def stat(pid):
        text = read(f"/proc/{pid}/stat")
        end = text.rfind(")")
        if end < 0:
            return None
        rest = text[end + 2:].split()
        return text[text.find("(") + 1:end], rest

    def facts(self, pid, start, comm):
        old = self.known.get(pid)
        # A process keeps its pid but changes its name when it starts another program
        if old and old["start"] == start and old["comm"] == comm:
            return old
        args = [a for a in read(f"/proc/{pid}/cmdline").split("\0") if a]
        try:
            exe = os.readlink(f"/proc/{pid}/exe").removesuffix(" (deleted)")
        except OSError:
            exe = args[0] if args else ""
        name = os.path.basename(exe) or comm
        # Some programs are stored under their version number
        if RE_NUM_VER.fullmatch(name):
            name = os.path.basename(args[0]) if args else comm
        # An interpreter is not what the user started: show the script
        if RE_INTERP.fullmatch(name):
            script = next((a for a in args[1:] if a), "")
            if RE_SCRIPT.fullmatch(script):
                name = os.path.basename(script)
        name = name[:60]
        try:
            uid = os.stat(f"/proc/{pid}").st_uid
        except OSError:
            uid = -1
        new = {"start": start, "comm": comm, "name": name, "exe": exe, "uid": uid, "user": user_name(uid),
               "gpu": None, "no_drm": set(), "command": " ".join(args)[:300],
               "critical": name.lower() in CRITICAL or comm.lower() in CRITICAL}
        self.known[pid] = new
        return new

    def gpu_ns(self, pid, facts):
        """Time on the graphics card. Which files belong to it is looked up now and then only"""
        if facts["uid"] != ME:
            return 0
        if facts["gpu"] is None or self.scan % 16 == pid % 16:
            found = []
            no_drm = facts["no_drm"]
            try:
                for fd in os.scandir(f"/proc/{pid}/fd"):
                    if fd.name not in no_drm and os.readlink(fd.path).startswith("/dev/dri/"):
                        found.append(fd.name)
            except OSError:
                pass
            facts["gpu"] = found
        total, clients, active_fds = 0, set(), []
        for fd in facts["gpu"]:
            text = read(f"/proc/{pid}/fdinfo/{fd}")
            if "drm-engine-" not in text:
                facts["no_drm"].add(fd)
                continue
            active_fds.append(fd)
            client = RE_DRM_CLIENT.search(text)
            if not client or client[1] in clients:
                continue
            clients.add(client[1])
            total += sum(int(n) for n in RE_DRM_ENGINE.findall(text))
        facts["gpu"] = active_fds
        return total

    def refresh_socket_owners(self, wanted_inodes):
        for entry in os.listdir("/proc"):
            if not entry.isdigit():
                continue
            pid = int(entry)
            try:
                for fd in os.scandir(f"/proc/{pid}/fd"):
                    try:
                        link = os.readlink(fd.path)
                    except OSError:
                        continue
                    if link.startswith("socket:[") and link.endswith("]"):
                        ino = int(link[8:-1])
                        self.inode_pid[ino] = pid
                        wanted_inodes.discard(ino)
                        if not wanted_inodes:
                            return
            except OSError:
                continue

    def network(self, seconds):
        """Bytes of each process over TCP, directly from kernel NETLINK_SOCK_DIAG (zero subprocesses)."""
        if self.nl is None:
            try:
                self.nl = socket.socket(socket.AF_NETLINK, socket.SOCK_RAW, 4)
                self.nl.settimeout(0.5)
            except OSError:
                return {}
        now, deltas, unknown = {}, {}, set()
        states = 0xFFF & ~((1 << 10) | (1 << 6))  # skip LISTEN and TIME_WAIT
        try:
            for seq, family in ((1, socket.AF_INET), (2, socket.AF_INET6)):
                req = struct.pack("=BBBxIII48s", family, socket.IPPROTO_TCP, 2, states, 0, 0, b"\0" * 48)
                self.nl.sendall(struct.pack("=IHHII", 72, 20, 0x301, seq, 0) + req)
                done = False
                while not done:
                    data = self.nl.recv(65536)
                    off, end = 0, len(data)
                    while off + 16 <= end:
                        nlen, ntype, _, _, _ = struct.unpack_from("=IHHII", data, off)
                        if nlen < 16 or ntype in (2, 3):  # NLMSG_ERROR or NLMSG_DONE
                            done = True
                            break
                        if ntype == 20 and off + nlen <= end and nlen >= 88:
                            inode = struct.unpack_from("=I", data, off + 84)[0]
                            if inode:
                                count = 0
                                aoff, aend = off + 88, off + nlen
                                while aoff + 4 <= aend:
                                    alen, atype = struct.unpack_from("=HH", data, aoff)
                                    if alen < 4:
                                        break
                                    if (atype & 0x7FFF) == 2:  # INET_DIAG_INFO -> struct tcp_info
                                        plen = alen - 4
                                        if plen >= 232:
                                            rx = struct.unpack_from("=Q", data, aoff + 4 + 128)[0]
                                            tx = struct.unpack_from("=Q", data, aoff + 4 + 224)[0]
                                            count = rx + tx
                                        elif plen >= 136:
                                            acked, rx = struct.unpack_from("=QQ", data, aoff + 4 + 120)
                                            count = acked + rx
                                        break
                                    aoff += (alen + 3) & ~3
                                now[inode] = count
                                prev = self.sockets.get(inode)
                                if prev is not None and count > prev:
                                    deltas[inode] = count - prev
                                    pid = self.inode_pid.get(inode)
                                    if not pid or not os.path.exists(f"/proc/{pid}"):
                                        unknown.add(inode)
                        off += (nlen + 3) & ~3
        except OSError:
            try:
                self.nl.close()
            except OSError:
                pass
            self.nl = None
            return {}

        self.sockets = now
        if unknown:
            self.refresh_socket_owners(unknown)
        if len(self.inode_pid) > len(now) * 2 + 64:
            self.inode_pid = {ino: p for ino, p in self.inode_pid.items() if ino in now}
        rates = {}
        for ino, diff in deltas.items():
            pid = self.inode_pid.get(ino)
            if pid:
                rates[pid] = rates.get(pid, 0.0) + diff / seconds
        return rates

    def sample(self, want_gpu=False):
        now = time.monotonic()
        seconds = max(0.05, now - self.at) if self.at else 0
        self.at = now
        self.scan += 1
        net = self.network(seconds or 1)
        rows, before = [], {}
        for entry in os.listdir("/proc"):
            if not entry.isdigit():
                continue
            pid = int(entry)
            got = self.stat(pid)
            if not got:
                continue
            comm, f = got
            parent = int(f[1])
            if parent == 2 or pid == 2:  # parts of the kernel
                continue
            start = int(f[19])
            facts = self.facts(pid, start, comm)
            memory = read(f"/proc/{pid}/statm").split()
            private = (int(memory[1]) - int(memory[2])) * PAGE if len(memory) > 2 else 0
            disk = 0
            if facts["uid"] == ME:
                disk = sum(int(n) for n in RE_IO.findall(read(f"/proc/{pid}/io")))
            ticks = int(f[11]) + int(f[12])
            gpu = self.gpu_ns(pid, facts) if want_gpu else 0
            before[pid] = (start, ticks, disk, gpu)
            old = self.before.get(pid)
            cpu_rate = disk_rate = gpu_rate = 0
            if old and old[0] == start and seconds:
                cpu_rate = max(0, ticks - old[1]) / TICK / seconds / CPUS * 100
                disk_rate = max(0, disk - old[2]) / seconds
                if want_gpu:
                    gpu_rate = min(100, max(0, gpu - old[3]) / 1e9 / seconds * 100)
            rows.append({"pid": pid, "ppid": parent, "start": start, "name": facts["name"], "exe": facts["exe"],
                         "command": facts["command"], "user": facts["user"], "mine": facts["uid"] == ME,
                         "critical": facts["critical"], "stopped": f[0] in "Tt", "cpu": round(cpu_rate, 2),
                         "mem": private, "disk": round(disk_rate), "net": round(net.get(pid, 0)),
                         "gpu": round(gpu_rate, 1)})
        self.known = {pid: facts for pid, facts in self.known.items() if pid in before}
        self.before = before
        return rows


def grouped(rows, open_windows):
    """Tasks as the window shows them: an app with all it started; the rest by program"""
    by_pid = {r["pid"]: r for r in rows}
    titles = {}
    for w in open_windows:
        if w["pid"] in by_pid:
            titles.setdefault(w["pid"], []).append(w)
    owner = {}

    def head(pid):
        path = []
        while True:
            if pid in owner:
                found = owner[pid]
                break
            path.append(pid)
            row = by_pid[pid]
            if pid in titles:
                found = pid
                break
            parent = by_pid.get(row["ppid"])
            if not parent or row["ppid"] == 1:
                found = pid
                break
            above = head(parent["pid"])
            # What an app started belongs to it. Elsewhere only the same program does, else
            # everything would belong to the session's first process
            if above in titles and not row["critical"]:
                found = above
            elif parent["exe"] and parent["exe"] == row["exe"] and parent["name"] == row["name"]:
                found = above
            else:
                found = pid
            break
        for p in path:
            owner[p] = found
        return found

    # The shell starts programs too; they are not parts of it
    for pid in list(titles):
        if by_pid[pid]["critical"] and by_pid[pid]["name"].lower() in ("hyprland", "start-hyprland"):
            del titles[pid]
    groups = {}
    for row in rows:
        groups.setdefault(head(row["pid"]), []).append(row)
    tasks = []
    for pid, members in groups.items():
        first = by_pid[pid]
        members.sort(key=lambda r: (r["pid"] != pid, -r["mem"]))
        task = {k: first[k] for k in ("pid", "start", "name", "exe", "user", "mine")}
        task["critical"] = any(r["critical"] for r in members)
        task["kind"] = "app" if pid in titles else "background" if first["mine"] else "system"
        task["class"] = titles[pid][0]["class"] if pid in titles else ""
        task["titles"] = [w["title"] for w in titles.get(pid, [])]
        for key in ("cpu", "mem", "disk", "net", "gpu"):
            task[key] = round(sum(r[key] for r in members), 2)
        task["stopped"] = all(r["stopped"] for r in members)
        task["parts"] = [{k: r[k] for k in ("pid", "start", "name", "cpu", "mem", "disk", "net", "gpu", "command")}
                         for r in members]
        tasks.append(task)
    return tasks


def address(name):
    """IPv4 address of a network card"""
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
        try:
            return socket.inet_ntoa(fcntl.ioctl(s, 0x8915, struct.pack("256s", name.encode()[:15]))[20:24])
        except OSError:
            return ""


class Machine:
    def __init__(self):
        self.cpu_before = []
        self.cpu_total_before = None
        self.io_before = {}
        self.net_before = {}
        self.net_speeds = {}
        self.at = 0.0
        self.facts = None
        self.disks = None
        self.disk_names = [
            p.name for p in sorted(Path("/sys/block").iterdir())
            if not RE_SKIP_BLOCK.match(p.name) and number(p / "size")
        ] if Path("/sys/block").is_dir() else []
        self.gpu_cards = [
            card / "device" for card in sorted(Path("/sys/class/drm").glob("card[0-9]*"))
            if "-" not in card.name and (card / "device/gpu_busy_percent").exists()
        ] if Path("/sys/class/drm").is_dir() else []

    def ensure_facts(self):
        if self.facts is None:
            self.facts = self.look_up()
        if self.disks is None:
            self.disks = self.find_disks()
        return self.facts

    @staticmethod
    def look_up():
        info = read("/proc/cpuinfo")
        model = re.search(r"^model name\s*:\s*(.+)$", info, re.M)
        sockets = set(re.findall(r"^physical id\s*:\s*(\d+)", info, re.M))
        cores = set(re.findall(r"^physical id\s*:\s*(\d+)(?:.|\n)*?^core id\s*:\s*(\d+)", info, re.M))
        base = number("/sys/devices/system/cpu/cpu0/cpufreq/base_frequency") \
            or number("/sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq")
        named = re.search(r"@ ([\d.]+)GHz", model[1]) if model else None
        base = float(named[1]) * 1e6 if named else base
        caches, seen = {}, set()
        for index in Path("/sys/devices/system/cpu").glob("cpu[0-9]*/cache/index*"):
            level, shared = read(index / "level").strip(), read(index / "shared_cpu_list").strip()
            key = (level, read(index / "type").strip(), shared)
            size = re.match(r"(\d+)K", read(index / "size"))
            if size and key not in seen:
                seen.add(key)
                caches[level] = caches.get(level, 0) + int(size[1]) * 1024
        flags = re.search(r"^flags\s*:(.*)$", info, re.M)
        return {"model": re.sub(r"\s+", " ", model[1]).strip() if model else "", "sockets": len(sockets) or 1,
                "cores": len(cores) or CPUS, "threads": CPUS, "base": round(base * 1000), "caches": caches,
                "virtual": bool(flags and re.search(r"\b(vmx|svm)\b", flags[1]))}

    @staticmethod
    def find_disks():
        """Real disks with where they are mounted, also through LVM and encryption"""
        mounted = {}
        for line in read("/proc/self/mounts").splitlines():
            device, where = line.split()[:2]
            if device.startswith("/dev/"):
                mounted.setdefault(os.path.basename(os.path.realpath(device)), []).append(where.replace("\\040", " "))

        def places(path):
            found = list(mounted.get(path.name, []))
            for part in list(path.glob(path.name + "*")) + list((path / "holders").glob("*")):
                found += places(Path("/sys/class/block") / part.name)
            return found

        disks = []
        for path in sorted(Path("/sys/block").iterdir()):
            if RE_SKIP_BLOCK.match(path.name) or not number(path / "size"):
                continue
            where = sorted(set(places(path)), key=lambda p: (p != "/", len(p)))
            kind = "HDD" if number(path / "queue/rotational") else "SSD"
            if number(path / "removable"):
                kind = "Removable"
            elif path.name.startswith("nvme"):
                kind = "SSD (NVMe)"
            disks.append({"name": path.name, "model": read(path / "device/model").strip() or path.name, "type": kind,
                          "size": number(path / "size") * 512, "mounts": where[:3], "system": "/" in where})
        return disks

    def cpu_total_only(self):
        line = read_first_line("/proc/stat")
        if not line.startswith("cpu "):
            return 0
        n = [int(x) for x in line.split()[1:9]]
        total, idle = sum(n), n[3] + n[4]
        old = self.cpu_total_before or (total, idle)
        self.cpu_total_before = (total, idle)
        span = total - old[0]
        return round(max(0, 100 * (1 - (idle - old[1]) / span)), 1) if span > 0 else 0

    def cpu(self):
        now = []
        for line in read("/proc/stat").splitlines():
            if not line.startswith("cpu"):
                break
            n = [int(x) for x in line.split()[1:9]]
            now.append((sum(n), n[3] + n[4]))
        if now:
            self.cpu_total_before = now[0]
        used = []
        for i, (total, idle) in enumerate(now):
            old = self.cpu_before[i] if i < len(self.cpu_before) else (total, idle)
            span = total - old[0]
            used.append(round(max(0, 100 * (1 - (idle - old[1]) / span)), 1) if span > 0 else 0)
        self.cpu_before = now
        return used

    @staticmethod
    def memory(full=True):
        m = {k: int(v) * 1024 for k, v in RE_MEMINFO.findall(read("/proc/meminfo"))}
        total, free = m.get("MemTotal", 1), m.get("MemFree", 0)
        available = m.get("MemAvailable", free)
        if not full:
            return {"total": total, "used": total - available}
        return {"total": total, "used": total - available, "available": available, "free": free,
                "cached": max(0, available - free), "modified": m.get("Dirty", 0),
                "committed": m.get("Committed_AS", 0), "limit": total + m.get("SwapTotal", 0),
                "slab": m.get("SReclaimable", 0), "fixed": m.get("SUnreclaim", 0),
                "swapTotal": m.get("SwapTotal", 0), "swapUsed": m.get("SwapTotal", 0) - m.get("SwapFree", 0)}

    def disk(self, seconds, full=True):
        now, out = {}, []
        for line in read("/proc/diskstats").splitlines():
            f = line.split()
            now[f[2]] = [int(x) for x in f[3:14]]
        if not full:
            for name in self.disk_names:
                new = now.get(name)
                if not new:
                    continue
                old = self.io_before.get(name, new)
                out.append({"active": round(min(100, (new[9] - old[9]) / 10 / seconds), 1)})
            self.io_before = now
            return out
        for d in self.disks or []:
            new = now.get(d["name"])
            if not new:
                continue
            old = self.io_before.get(d["name"], new)
            diff = [a - b for a, b in zip(new, old)]
            done = diff[0] + diff[4]
            out.append({**d, "active": round(min(100, diff[9] / 10 / seconds), 1),
                        "read": round(diff[2] * 512 / seconds), "write": round(diff[6] * 512 / seconds),
                        "response": round((diff[3] + diff[7]) / done, 1) if done > 0 else 0})
        self.io_before = now
        return out

    def network(self, seconds, full=True, detail_device=""):
        out, now = [], {}
        wireless_text = None
        for card in sorted(Path("/sys/class/net").iterdir()):
            if not (card / "device").exists():
                continue
            up = read(card / "operstate").strip() == "up"
            now[card.name] = (number(card / "statistics/rx_bytes"), number(card / "statistics/tx_bytes"))
            if not up:
                self.net_speeds.pop(card.name, None)
                continue
            old = self.net_before.get(card.name, now[card.name])
            rx = round(max(0, now[card.name][0] - old[0]) / seconds)
            tx = round(max(0, now[card.name][1] - old[1]) / seconds)
            if card.name not in self.net_speeds:
                self.net_speeds[card.name] = max(0, number(card / "speed"))
            speed = self.net_speeds[card.name]
            if not full:
                out.append({"receive": rx, "send": tx, "speed": speed})
                continue
            wifi = (card / "wireless").exists()
            want_detail = detail_device == f"net-{card.name}"
            sig = -1
            if wifi and want_detail:
                if wireless_text is None:
                    wireless_text = read("/proc/net/wireless")
                m = re.search(rf"^\s*{re.escape(card.name)}:\s+\S+\s+([\d.]+)", wireless_text, re.M)
                if m:
                    sig = round(float(m[1]) / 70 * 100)
            out.append({"name": card.name, "wifi": wifi, "speed": speed,
                        "receive": rx, "send": tx,
                        "address": address(card.name) if want_detail else "",
                        "adapter": self.device_name(card / "device"),
                        "signal": sig})
        self.net_before = now
        return out

    @staticmethod
    def device_name(path, seen={}):
        """What the maker calls it, from the list of the hwdata package"""
        real = os.path.realpath(path)
        if real in seen:
            return seen[real]
        usb = read(f"{os.path.dirname(real)}/product").strip()
        vendor, device = read(path / "vendor").strip()[2:], read(path / "device").strip()[2:]
        name = usb
        if vendor and device:
            block = re.search(rf"^{vendor}  (.+)\n((?:\t.*\n|#.*\n)*)", read("/usr/share/hwdata/pci.ids"), re.M)
            if block:
                line = re.search(rf"^\t{device}  (.+)$", block[2], re.M)
                maker = re.search(r"\[(.+?)\]", block[1])
                maker = maker[1].split("/")[0] if maker else block[1].split()[0]
                name = line[1] if line else block[1]
                marketing = re.search(r"\[(.+)\]", name)
                name = f"{maker} {marketing[1] if marketing else name}"
        seen[real] = name
        return name

    def gpus(self, full=True):
        if not full:
            return [{"busy": number(dev / "gpu_busy_percent")} for dev in self.gpu_cards]
        out = []
        for dev in self.gpu_cards:
            heat = next(iter(dev.glob("hwmon/hwmon*/temp1_input")), None)
            driver = os.path.basename(os.path.realpath(dev / "driver"))
            out.append({"name": self.device_name(dev), "busy": number(dev / "gpu_busy_percent"), "driver": driver,
                        "vramUsed": number(dev / "mem_info_vram_used"), "vramTotal": number(dev / "mem_info_vram_total"),
                        "sharedUsed": number(dev / "mem_info_gtt_used"), "sharedTotal": number(dev / "mem_info_gtt_total"),
                        "temp": round(number(heat) / 1000) if heat else 0})
        return out

    def totals(self):
        """Lightweight column-header totals for the Processes page (only what is shown there)."""
        now = time.monotonic()
        seconds = max(0.05, now - self.at) if self.at else 1
        self.at = now
        return {"full": False, "cpu": self.cpu_total_only(), "memory": self.memory(False),
                "disks": self.disk(seconds, False), "nets": self.network(seconds, False),
                "gpus": self.gpus(False)}

    def sample(self, device="cpu"):
        self.ensure_facts()
        now = time.monotonic()
        seconds = max(0.05, now - self.at) if self.at else 1
        self.at = now
        used = self.cpu()
        speeds = [number(p) for p in Path("/sys/devices/system/cpu").glob("cpu[0-9]*/cpufreq/scaling_cur_freq")]
        procs = threads = handles = uptime = 0
        if device == "cpu":
            load = read_first_line("/proc/loadavg").split()
            threads = int(load[3].split("/")[1]) if len(load) > 3 and "/" in load[3] else 0
            procs = sum(1 for p in os.listdir("/proc") if p.isdigit())
            handles = int((read_first_line("/proc/sys/fs/file-nr").split() or ["0"])[0])
            uptime = int(float((read_first_line("/proc/uptime").split() or ["0"])[0]))
        return {"full": True, "cpu": used[0] if used else 0, "cores": used[1:],
                "speed": round(sum(speeds) / len(speeds) * 1000) if speeds else 0,
                "processes": procs, "threads": threads, "handles": handles, "uptime": uptime,
                "memory": self.memory(True), "disks": self.disk(seconds, True),
                "nets": self.network(seconds, True, device), "gpus": self.gpus(True)}


# --- Startup apps: the autostart folders every desktop uses ---

def autostart_folders():
    own = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "autostart"
    shared = [Path(p) / "autostart" for p in (os.environ.get("XDG_CONFIG_DIRS") or "/etc/xdg").split(":") if p]
    return own, shared


def entry_keys(text):
    keys, inside = {}, False
    for line in text.splitlines():
        if line.startswith("["):
            inside = line.strip() == "[Desktop Entry]"
        elif inside and "=" in line and not line.startswith("#"):
            key, value = line.split("=", 1)
            keys.setdefault(key.strip(), value.strip())
    return keys


def startup():
    own, shared = autostart_folders()
    here = {d.lower() for d in (os.environ.get("XDG_CURRENT_DESKTOP") or "").split(":") if d}
    found = {}
    for folder in [own, *shared]:
        for path in sorted(folder.glob("*.desktop")) if folder.is_dir() else []:
            keys = entry_keys(read(path))
            below = found.get(path.name)
            if below:  # the user's file wins; ours holds only the switch, so take the texts from the original
                for key, value in keys.items():
                    below["keys"].setdefault(key, value)
                below["own"] = False
            else:
                found[path.name] = {"keys": keys, "own": folder == own}
    out = []
    for name, entry in found.items():
        keys = entry["keys"]
        only = {d.lower() for d in keys.get("OnlyShowIn", "").split(";") if d}
        never = {d.lower() for d in keys.get("NotShowIn", "").split(";") if d}
        if (only and not only & here) or never & here or not keys.get("Exec"):
            continue
        out.append({"id": name, "name": keys.get("Name", name[:-8]), "icon": keys.get("Icon", ""),
                    "comment": keys.get("Comment", ""), "command": keys["Exec"], "own": entry["own"],
                    "on": keys.get("Hidden", "").lower() != "true"
                    and keys.get("X-GNOME-Autostart-enabled", "").lower() != "false"})
    return sorted(out, key=lambda e: e["name"].lower())


def set_startup(name, on):
    """Only a switch in the user's own folder; the program's file in /etc is never touched"""
    if "/" in name or not name.endswith(".desktop"):
        raise ValueError("not a startup entry")
    own, shared = autostart_folders()
    path = own / name
    if path.is_file():
        # Read here and not with read(): a file that cannot be read must not be written back empty
        text = path.read_text(encoding="utf-8", errors="surrogateescape")
        # A file that we made only to switch it off goes away again
        if on and "X-Muda-Startup=true" in text:
            path.unlink()
            return
        lines, inside, done = [], False, False
        for line in text.splitlines():
            if line.startswith("["):
                if inside and not done:
                    lines.append(f"Hidden={'false' if on else 'true'}")
                    done = True
                inside = line.strip() == "[Desktop Entry]"
            if inside and re.match(r"(Hidden|X-GNOME-Autostart-enabled)\s*=", line):
                continue
            lines.append(line)
        if inside and not done:
            lines.append(f"Hidden={'false' if on else 'true'}")
        text = "\n".join(lines) + "\n"
        target = path.resolve()  # keep a link a link
    elif any((folder / name).is_file() for folder in shared):
        if on:
            return
        text = "[Desktop Entry]\nType=Application\nHidden=true\nX-Muda-Startup=true\n"
        target = path
    else:
        raise ValueError("this startup entry is gone")
    target.parent.mkdir(parents=True, exist_ok=True)
    new = target.with_name(f".{target.name}.new")
    new.write_text(text, encoding="utf-8", errors="surrogateescape")
    os.replace(new, target)


def services():
    out = []
    for user in (True, False):
        scope = ["--user"] if user else []
        code, text, _ = run("systemctl", *scope, "list-units", "--type=service", "--all", "--output=json", "--no-pager")
        try:
            units = json.loads(text) if not code else []
        except ValueError:
            units = []
        out += [{"name": u["unit"], "about": u.get("description") or "", "state": u.get("active") or "",
                 "sub": u.get("sub") or "", "user": user,
                 "critical": bool(CRITICAL_SERVICES.match(u["unit"]))} for u in units if u.get("load") != "not-found"]
    return sorted(out, key=lambda s: (not s["user"], s["name"].lower()))


def force(tasks):
    """Wait for programs that were asked to end; end those that are still there after KILL_AFTER"""
    until = time.monotonic() + KILL_AFTER
    while tasks:
        late = time.monotonic() >= until
        left = []
        for pid, start in tasks:
            got = Processes.stat(pid)
            if not got or int(got[1][19]) != start or got[1][0] == "Z":
                continue
            left.append((pid, start))
            if late:
                try:
                    os.kill(pid, signal.SIGKILL)
                except OSError:
                    pass
        if late:
            return
        tasks = left
        time.sleep(0.1)


class Program:
    def __init__(self):
        self.page, self.device, self.interval = "processes", "cpu", 1.0
        self.processes, self.machine = Processes(), Machine()
        self.hypr = Hypr()
        self.facts_sent = False
        self.services_at = 0.0

    @staticmethod
    def say(**message):
        sys.stdout.write(json.dumps(message, separators=(",", ":")) + "\n")
        sys.stdout.flush()

    def active_page(self):
        if not self.hypr.seen or self.page in ("", "startup", "settings"):
            return ""
        return self.page

    def next_step(self):
        return 5.0 if self.page == "services" else self.interval

    def end(self, tasks):
        refused, asked = [], []
        for pid, start in tasks:
            got = Processes.stat(pid)
            if not got or int(got[1][19]) != start or pid <= 1:
                continue
            try:
                os.kill(pid, signal.SIGTERM)
                if got[1][0] in "Tt":
                    os.kill(pid, signal.SIGCONT)  # a stopped program cannot answer
                asked += [str(pid), str(start)]
            except ProcessLookupError:
                pass
            except PermissionError:
                refused.append(got[0])
        if asked:
            # A process of its own: closing the window must not save a program that does not listen
            subprocess.Popen([sys.executable, __file__, "--force", *asked], stdin=subprocess.DEVNULL,
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        if refused:
            self.say(kind="denied", names=refused)

    def command(self, message):
        do = message.get("do")
        if do == "view":
            self.page = message.get("page", "")
            self.device = str(message.get("device") or self.device or "cpu")
            self.interval = min(10.0, max(0.5, float(message.get("interval", 1.0))))
            self.services_at = 0.0
            if self.page == "startup":
                self.say(kind="startup", items=startup())
        elif do == "end":
            self.end([(int(p), int(s)) for p, s in message.get("tasks", [])])
        elif do == "startup":
            try:
                set_startup(str(message["id"]), bool(message["on"]))
            except (OSError, ValueError) as error:
                self.say(kind="error", text=str(error))
            self.say(kind="startup", items=startup())
        elif do == "service":
            verb, name = message.get("verb"), str(message.get("name", ""))
            if verb not in ("start", "stop", "restart") or not name.endswith(".service") or name.startswith("-"):
                return
            scope = ["--user"] if message.get("user") else []
            # May ask for the password, so it must not hold up the rest
            subprocess.Popen(["systemctl", *scope, verb, name], stdin=subprocess.DEVNULL,
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            self.services_at = time.monotonic() - 4

    def show(self):
        page = self.active_page()
        if page == "processes":
            want_gpu = bool(self.machine.gpu_cards)
            self.say(kind="machine", **self.machine.totals())
            self.say(kind="tasks", items=grouped(self.processes.sample(want_gpu), self.hypr.windows()))
        elif page == "performance":
            if not self.facts_sent:
                self.say(kind="facts", **self.machine.ensure_facts())
                self.facts_sent = True
            self.say(kind="machine", **self.machine.sample(self.device))
        elif page == "services" and time.monotonic() - self.services_at > 5:
            self.services_at = time.monotonic()
            self.say(kind="services", items=services())

    def loop(self):
        want_gpu = bool(self.machine.gpu_cards)
        if self.page == "processes":
            self.machine.totals()
            self.processes.sample(want_gpu)
        elif self.page == "performance":
            self.say(kind="facts", **self.machine.ensure_facts())
            self.facts_sent = True
            self.machine.sample(self.device)
        due = time.monotonic() + 0.06  # short gap so the first rates have two looks without delaying startup
        rest = b""
        while True:
            page = self.active_page()
            fds = [0] + ([self.hypr.sock] if self.hypr.sock is not None else [])
            timeout = max(0.0, due - time.monotonic()) if page else None
            ready, _, _ = select.select(fds, [], [], timeout)
            if self.hypr.sock in ready:
                if self.hypr.on_readable() and self.active_page():
                    due = time.monotonic() + 0.02
            if 0 in ready:
                data = os.read(0, 65536)
                if not data:
                    return
                *lines, rest = (rest + data).split(b"\n")
                for line in lines:
                    if not line:
                        continue
                    try:
                        self.command(json.loads(line))
                    except (ValueError, KeyError, TypeError) as error:
                        print(f"monitor: bad command: {error}", file=sys.stderr)
                if self.active_page():
                    due = time.monotonic() + 0.05 if any(b'"view"' in x for x in lines) else min(due, time.monotonic() + 0.05)
            if self.active_page() and time.monotonic() >= due:
                self.show()
                due = time.monotonic() + self.next_step()


if __name__ == "__main__":
    try:
        if sys.argv[1:2] == ["--force"]:
            numbers = [int(n) for n in sys.argv[2:]]
            force(list(zip(numbers[::2], numbers[1::2])))
        else:
            Program().loop()
    except (BrokenPipeError, KeyboardInterrupt):
        pass
