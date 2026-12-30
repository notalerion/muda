#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Engine of the Services window: services of systemd and open ports. Standard library, systemctl, journalctl and ss.

  list                 one JSON object: summary, services, ports (docs/tasks/70-services-app.md has the fields)
  watch                the same, one object per line, every 2 s. A line on stdin asks for one at once;
                       with the ID of a service in it that one is looked at anew. Ends when stdin closes, so nothing stays behind when the window is gone
  log ID [LINES]       last lines of the log, one JSON object each: time, level (error|warning|info), text
  follow ID [LINES]    the same, and goes on
  do ID start|stop|restart|enable|disable|clear     clear forgets a failure
  end PORT_ID          ends the program that holds the port
  pin ID on|off        favourites, in ~/.config/muda/services.json

Failures: exit 1 and one plain sentence on stderr. System services go through systemctl and polkit, which asks.
"""
import json
import os
import re
import select
import signal
import ssl
import socket
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

ME = os.getuid()
CPUS = os.cpu_count() or 1
EVERY = 2.0
CONFIG = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "muda/services.json"
UNIT = re.compile(r"(user|system):([\w@.:\\-]+\.service)")
PROPS = ("Id,Description,LoadState,ActiveState,SubState,UnitFileState,MainPID,NRestarts,ControlGroup,ExecStart,"
         "ActiveEnterTimestamp,InactiveEnterTimestamp,FragmentPath")

# unit: name, kind, what it does. The rest is named by its own description.
KNOWN = {
    "NetworkManager": ("Network", "network", "Wired and wireless connections"),
    "NetworkManager-wait-online": ("Wait for the network", "network", "Holds back the start until there is a connection"),
    "systemd-networkd": ("Network", "network", "Network connections"),
    "systemd-resolved": ("Name lookup", "network", "Finds the addresses of websites (DNS)"),
    "systemd-timesyncd": ("Internet time", "network", "Keeps the clock right"),
    "wpa_supplicant": ("Wi-Fi", "network", "Signs in to wireless networks"),
    "iwd": ("Wi-Fi", "network", "Signs in to wireless networks"),
    "avahi-daemon": ("Network discovery", "network", "Finds printers and devices nearby"),
    "firewalld": ("Firewall", "network", "Decides which connections may come in"),
    "ufw": ("Firewall", "network", "Decides which connections may come in"),
    "nftables": ("Firewall", "network", "Decides which connections may come in"),
    "sshd": ("Remote login (SSH)", "network", "Lets you sign in to this computer from another one"),
    "tailscaled": ("Tailscale", "network", "Private network between your own devices"),
    "bluetooth": ("Bluetooth", "network", "Headphones, mice, keyboards and other wireless devices"),
    "smb": ("Windows file sharing", "network", "Shares folders with other computers"),
    "nginx": ("nginx web server", "network", "Serves websites"),
    "httpd": ("Apache web server", "network", "Serves websites"),
    "caddy": ("Caddy web server", "network", "Serves websites"),
    "warp-svc": ("Cloudflare WARP", "network", "Encrypted connection through Cloudflare"),
    "rustdesk": ("RustDesk", "network", "Remote control of this computer"),
    "lan-mouse": ("Shared mouse and keyboard", "network", "One mouse and keyboard for several computers"),
    "muda-lan-mouse": ("Shared mouse and keyboard", "network", "One mouse and keyboard for several computers"),
    "pipewire": ("Sound and video", "media", "Carries sound, microphone and screen recordings"),
    "pipewire-pulse": ("Sound for apps", "media", "Sound of apps made for PulseAudio"),
    "wireplumber": ("Sound devices", "media", "Chooses speakers and microphones"),
    "rtkit-daemon": ("Real-time priority", "media", "Keeps sound free of gaps"),
    "alsa-restore": ("Volume memory", "media", "Brings the volume back after a restart"),
    "docker": ("Docker", "development", "Runs containers"),
    "containerd": ("Containers", "development", "Runs containers for Docker"),
    "ollama": ("Ollama", "development", "Runs language models on this computer"),
    "postgresql": ("PostgreSQL", "databases", "Database"),
    "mariadb": ("MariaDB", "databases", "Database"),
    "mysqld": ("MySQL", "databases", "Database"),
    "redis": ("Redis", "databases", "Database in memory"),
    "valkey": ("Valkey", "databases", "Database in memory"),
    "mongodb": ("MongoDB", "databases", "Database"),
    "sddm": ("Login screen", "desktop", "Signs you in and starts the desktop"),
    "greetd": ("Login screen", "desktop", "Signs you in and starts the desktop"),
    "gdm": ("Login screen", "desktop", "Signs you in and starts the desktop"),
    "xdg-desktop-portal": ("App permissions", "desktop", "File dialogs and screen sharing for apps"),
    "xdg-desktop-portal-hyprland": ("Screen sharing", "desktop", "Lets apps record the screen"),
    "xdg-desktop-portal-gtk": ("File dialogs", "desktop", "Open and save dialogs for apps"),
    "xdg-document-portal": ("Shared documents", "desktop", "Gives sandboxed apps the files you choose"),
    "xdg-permission-store": ("Permission memory", "desktop", "Remembers what apps may do"),
    "at-spi-dbus-bus": ("Screen reader support", "desktop", "Tells assistive programs what is on the screen"),
    "dconf": ("App settings", "desktop", "Keeps the settings of GNOME apps"),
    "gvfs-daemon": ("Network folders and trash", "desktop", "Shows drives and network places in apps"),
    "gvfs-metadata": ("File notes", "desktop", "Remembers details about files"),
    "user": ("Your session", "system", "Everything that runs since you signed in"),
    "accounts-daemon": ("User accounts", "system", "Names and pictures of the users"),
    "dbus-broker": ("Message bus", "system", "Lets programs talk to each other"),
    "dbus": ("Message bus", "system", "Lets programs talk to each other"),
    "polkit": ("Permission requests", "system", "Asks for your password when a program wants more rights"),
    "systemd-logind": ("Sessions", "system", "Sign in, lock, sleep and shut down"),
    "systemd-journald": ("System log", "system", "Collects the messages of all services"),
    "systemd-udevd": ("Devices", "system", "Notices devices when they are plugged in"),
    "systemd-hostnamed": ("Computer name", "system", "Keeps the name of this computer"),
    "systemd-userdbd": ("User lookup", "system", "Tells programs about users and groups"),
    "udisks2": ("Drives", "system", "Mounts USB sticks and disks"),
    "upower": ("Battery and power", "system", "Knows how full the batteries are"),
    "power-profiles-daemon": ("Power mode", "system", "Balances speed and battery"),
    "earlyoom": ("Low memory guard", "system", "Ends the largest program before memory runs out"),
    "cups": ("Printing", "system", "Printers and print jobs"),
    "cronie": ("Scheduled jobs", "system", "Runs jobs at set times"),
}

# In this order: the first that fits
KINDS = [
    ("databases", r"postgres|mysql|maria|redis|valkey|mongo|influx|clickhouse|elastic|qdrant|memcached|cassandra|neo4j|memgraph|database"),
    ("media", r"pipewire|wireplumber|pulse|alsa|\bmpd\b|jellyfin|plex\b|emby|sunshine|obs\b|sound|audio|camera|video|music"),
    ("development", r"docker|container|podman|git(ea|lab|ea)?\b|forgejo|jenkins|gunicorn|uvicorn|code-server|jupyter|ollama|llama|webhook|runner|\bnode\b"),
    ("network", r"network|vpn|wireguard|tunnel|ssh|proxy|dns|firewall|wifi|wpa_|bluetooth|nginx|apache|caddy|samba|\bsmb|nfs|tailscale|"
                r"cloudflared|avahi|kdeconnect|syncthing|remote|ntp|chrony|openvpn|\blan\b|lan-|hotspot|dhcp|modem"),
    ("desktop", r"xdg-|portal|gvfs|dconf|at-spi|a11y|hypr|quickshell|wayland|plasma|kde|gnome|sddm|muda|notification|dunst|mako|swaync|"
                r"keyring|wallet|ydotool|desktop"),
    ("system", r"systemd|dbus|udev|disk|polkit|power|battery|cron|snap|btrfs|\blvm|smart|fstrim|cups|print|kernel|cpu|gpu|fan|"
               r"memory|firmware|fwupd|sched|user@|getty|backup|keyd|pacman|pamac|packagekit"),
]

# What stops with it, so the window asks first
VITAL = [
    (r"system:(sddm|gdm|greetd|lightdm|ly|plasmalogin|display-manager)(@.*)?", "The desktop closes and everything that is not saved is lost."),
    (r"system:(user@|user-runtime-dir@|systemd-logind).*", "You are signed out and everything that is not saved is lost."),
    (r"(user|system):dbus(-broker)?", "Programs can no longer talk to each other: the desktop stops working and may close."),
    (r"system:(polkit|systemd-(udevd|journald|userdbd))", "Parts of the system stop working until the next restart."),
    (r"system:(NetworkManager|systemd-networkd|dhcpcd|connman)", "This computer loses its network and internet connection."),
    (r"system:(wpa_supplicant|iwd)", "Wi-Fi disconnects."),
    (r"system:systemd-resolved", "Websites are no longer found."),
    (r"system:(bluetooth)", "Bluetooth devices disconnect, also a mouse, keyboard or headphones."),
    (r"system:(tailscaled|sshd)", "Connections to this computer from other places are cut off."),
    (r"system:keyd", "Your own keys and shortcuts of the keyboard stop working."),
    (r"user:(pipewire|pipewire-pulse|wireplumber)", "There is no sound, no microphone and no screen sharing until it runs again."),
    (r"user:(muda-)?(lan-mouse|shared-input).*", "The shared mouse and keyboard stop working on this computer."),
    (r"user:(wayland-|hypr(land|session)|uwsm|graphical-session|muda-shell|quickshell).*", "The desktop, or a part of it, closes."),
    (r"user:xdg-desktop-portal.*", "File dialogs, screen sharing and links stop working in some apps."),
]
VITAL_PROGRAMS = {"Hyprland", "start-hyprland", "quickshell", "qs", "Xwayland", "systemd", "sddm-helper"}

# port: name, may answer a browser. Those that may not are never asked.
PORTS = {
    21: ("File transfer (FTP)", False), 22: ("Remote login (SSH)", False), 23: ("Telnet", False), 25: ("Mail (SMTP)", False),
    53: ("Name lookup (DNS)", False), 67: ("Gives out addresses (DHCP)", False), 68: ("Gets an address (DHCP)", False),
    80: ("Website", True), 110: ("Mail (POP3)", False), 111: ("RPC", False), 123: ("Internet time (NTP)", False),
    137: ("Windows names", False), 138: ("Windows network", False), 139: ("Windows file sharing", False), 143: ("Mail (IMAP)", False),
    443: ("Secure website", True), 445: ("Windows file sharing", False), 465: ("Mail (SMTP)", False), 515: ("Printing", False),
    587: ("Mail (SMTP)", False), 631: ("Printing (CUPS)", True), 873: ("rsync", False), 993: ("Mail (IMAP)", False),
    995: ("Mail (POP3)", False), 1080: ("Proxy (SOCKS)", False), 1433: ("SQL Server", False), 1716: ("KDE Connect", False),
    1883: ("MQTT", False), 1900: ("Device discovery (UPnP)", False), 2049: ("Network folders (NFS)", False),
    3306: ("MySQL database", False), 3389: ("Remote Desktop", False), 3702: ("Device discovery", False), 4242: ("Shared mouse", False),
    5201: ("Speed measurement (iperf)", False), 5353: ("Device discovery (mDNS)", False), 5355: ("Name lookup (LLMNR)", False),
    5432: ("PostgreSQL database", False), 5672: ("RabbitMQ", False), 5900: ("Remote screen (VNC)", False),
    6379: ("Redis database", False), 6443: ("Kubernetes", False), 6600: ("Music player (MPD)", False), 7687: ("Graph database (Bolt)", False),
    8096: ("Jellyfin", True), 9100: ("Printer", False), 9092: ("Kafka", False), 11211: ("Memcached", False), 11434: ("Ollama", True),
    22000: ("Syncthing", False), 24800: ("Shared mouse", False), 27017: ("MongoDB database", False), 32400: ("Plex", True),
    41641: ("Tailscale", False), 51820: ("WireGuard", False),
}
SECURE = {443, 8443, 9443, 47990}
PRINTERS = range(9100, 9108)
GIVEN_BY_THE_KERNEL = int(Path("/proc/sys/net/ipv4/ip_local_port_range").read_text().split()[0])
RUNNERS = re.compile(r"(python|perl|ruby|node|bash|sh|zsh|env|java|bun|deno|uv|npx|npm|electron)[\d.]*")


def fail(text):
    print(text, file=sys.stderr)
    sys.exit(1)


def read(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read()
    except OSError:
        return ""


def run(*cmd, timeout=10):
    try:
        done = subprocess.run(cmd, stdin=subprocess.DEVNULL, capture_output=True, text=True, errors="replace", timeout=timeout,
                              env={**os.environ, "LC_ALL": "C.UTF-8", "LANGUAGE": ""})
        return done.returncode, done.stdout, done.stderr
    except (OSError, subprocess.TimeoutExpired) as error:
        return 1, "", str(error)


def systemctl(scope, *args, timeout=10):
    return run("systemctl", *(["--user"] if scope == "user" else []), *args, timeout=timeout)


def parts(ident):
    found = UNIT.fullmatch(ident)
    if not found:
        fail(f"There is no service called {ident}.")
    return found[1], found[2]


# --- Favourites ---

def pinned():
    try:
        return [p for p in json.loads(read(CONFIG) or "{}").get("pinned", []) if isinstance(p, str) and UNIT.fullmatch(p)]
    except (ValueError, AttributeError):
        return []


def pin(ident, on):
    parts(ident)
    kept = [p for p in pinned() if p != ident] + ([ident] if on else [])
    tmp = None
    try:
        CONFIG.parent.mkdir(parents=True, exist_ok=True)
        fd, tmp = tempfile.mkstemp(dir=CONFIG.parent, prefix=".services.json.")
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write(json.dumps({"format": 1, "pinned": kept}, indent=2) + "\n")
        os.replace(tmp, CONFIG)
    except OSError:
        if tmp and os.path.exists(tmp):
            try:
                os.unlink(tmp)
            except OSError:
                pass
        fail("The favourites could not be saved.")


# --- Names ---

class Apps:
    """Names and icons of the desktop entries, by their id and by the program they start"""

    LINE = re.compile(r"^(Name|Icon|Exec)[ \t]*=[ \t]*(.*)$", re.M)

    def __init__(self):
        self.ids, self.programs = {}, {}
        home = os.environ.get("XDG_DATA_HOME") or str(Path.home() / ".local/share")
        for root in [home, *(os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":")]:
            for path in sorted(Path(root, "applications").glob("*.desktop")):
                if path.stem.lower() in self.ids:
                    continue
                entry = dict(reversed(self.LINE.findall(read(path).split("\n[Desktop Action")[0])))
                app = (entry.get("Name", ""), entry.get("Icon", ""))
                program = os.path.basename((entry.get("Exec", "").split() or [""])[0].strip('"'))
                self.ids[path.stem.lower()] = app
                # A program with several entries says nothing about the app
                if not RUNNERS.fullmatch(program) and program not in ("flatpak", "xdg-open", "true", "false"):
                    self.programs[program] = None if program in self.programs else app

    def find(self, base, program):
        return self.ids.get(base.lower()) or self.programs.get(program) or self.programs.get(base) or ("", "")


def base_name(unit):
    """What the unit is called without the marks that start programs and systemd add"""
    base = re.sub(r"\\x([0-9a-f]{2})", lambda m: chr(int(m[1], 16)), unit.removesuffix(".service"))
    base = re.sub(r"^dbus-:[\d.]+-", "", base)
    base = re.sub(r"^app-(?=.+@(autostart|[0-9a-f]+)$)", "", base)
    return re.sub(r"@(autostart|\d+|[0-9a-f]{16,})?$", "", base)


def spoken(base):
    base, _, one = base.partition("@")
    if re.fullmatch(r"[\w-]+(\.[\w-]+){2,}", base):  # org.example.Program
        base = base.rsplit(".", 1)[1]
    words = re.sub(r"[-_.]+", " ", base).strip()
    return words[:1].upper() + words[1:] + (f" ({one})" if one and len(one) < 24 and not re.fullmatch(r"[\d_-]+", one) else "")


def program_of(start):
    """Name of the program in ExecStart; for an interpreter, of what it runs"""
    path = re.search(r"path=(\S+)", start)
    if not path:
        return ""
    name = os.path.basename(path[1])
    if RUNNERS.fullmatch(name):
        line = re.search(r"argv\[\]=(.*?) ;", start)
        words = (line[1].split() if line else [])[1:]
        for word, following in zip(words, words[1:] + [""]):
            if word == "-m":
                return following
            if word == "-c":
                break
            if not word.startswith("-") and word != "run":
                return os.path.basename(word)[:40] or name
    return name


def kind_of(text):
    return next((kind for kind, rule in KINDS if re.search(rule, text, re.I)), "other")


# --- Services ---

class Services:
    def __init__(self):
        self.apps = Apps()
        self.shown = {"user": "", "system": ""}   # what list-units said last
        self.rows = {"user": [], "system": []}
        self.idle = {"user": [], "system": []}    # not loaded: only their files are there
        self.asked = {"user": (), "system": ()}
        self.touched = set()                      # what the window acted on
        self.read_files = threading.Event()
        self.age = 0
        self.before = {}
        self.at = 0.0

    def show(self, scope, names, wanted):
        rows, one = {}, {}
        for line in systemctl(scope, "show", "--timestamp=unix", "-p", PROPS, "--", *names, timeout=30)[1].splitlines() + [""]:
            if line:
                key, _, value = line.partition("=")
                one[key] = value
            elif one:
                row = self.row(scope, one, wanted)
                if row:
                    rows[row["id"]] = row
                one = {}
        return rows

    def look_at_files(self):
        """Services that could run. systemd reads all their files for this, which takes seconds: beside the rest"""
        while True:
            for scope in ("user", "system"):
                listed = systemctl(scope, "list-unit-files", "--type=service", "--plain", "--no-legend", "--state=enabled,disabled,linked",
                                   timeout=30)[1]
                names = [line.split()[0] for line in listed.splitlines() if line.strip()]
                names = [n for n in names if n.endswith(".service") and not n.endswith("@.service")]
                if names:
                    self.idle[scope] = list(self.show(scope, names, ()).values())
            self.read_files.set()
            time.sleep(120)

    def look(self, scope, wanted):
        """Asks systemd again when something changed, or now and then"""
        code, units, _ = systemctl(scope, "list-units", "--all", "--type=service", "--plain", "--no-legend", "--full")
        if code:
            return False
        wanted = tuple(sorted(wanted))
        if units != self.shown[scope] or wanted != self.asked[scope] or self.age % 15 == 0:
            self.shown[scope], self.asked[scope] = units, wanted
            names = {line.split()[0] for line in units.splitlines() if line.strip()} | set(wanted)
            self.rows[scope] = list(self.show(scope, sorted(names), wanted).values())
        return True

    def row(self, scope, u, wanted):
        unit, active, sub = u.get("Id", ""), u.get("ActiveState", ""), u.get("SubState", "")
        if not UNIT.fullmatch(f"{scope}:{unit}"):
            return None
        boot = {"enabled": "on", "enabled-runtime": "on", "disabled": "off", "linked": "off"}.get(u.get("UnitFileState", ""), "fixed")
        restarts = int(u.get("NRestarts") or 0)
        since = int((u.get("InactiveEnterTimestamp" if active == "failed" else "ActiveEnterTimestamp") or "0").strip("@") or 0)
        gone = u.get("LoadState") in ("not-found", "masked")
        if active == "failed":
            state = "failed"
        elif sub.startswith("auto-restart") or (restarts > 2 and (active == "activating" or time.time() - since < 60)):
            state = "looping"
        elif active == "activating":
            state = "starting"
        elif active in ("active", "reloading", "refreshing"):
            state = "running"
        else:
            state = "stopped"
        # Parts of the start of the computer that did their work, and what nobody can switch
        done = sub == "exited" and (boot == "fixed" or unit.startswith("systemd-"))
        if unit not in wanted and (done or state == "stopped" and (gone or boot == "fixed")):
            return None
        # One start of a program that went wrong hours ago is no service
        if state == "failed" and unit not in wanted and re.search(r"^app-.+@[0-9a-f]{16,}\.service$|@\d+-\d+", unit):
            return None
        base, program = base_name(unit), program_of(u.get("ExecStart", ""))
        about = u.get("Description", "")
        if about == unit or about.startswith(("/", "dbus-:", "[systemd-run]")):
            about = ""
        app, icon = self.apps.find(base, program)
        known = KNOWN.get(base)
        if known:
            name, kind, about = known
        else:
            kind = kind_of(f"{base} {about} {program}")
            name = app or (about[:1].upper() + about[1:] if 0 < len(about) <= 36 else spoken(base))
            if about.lower() == name.lower():
                about = ""
        if gone:
            about = "No longer installed" if u.get("LoadState") == "not-found" else "Blocked, so that nothing can start it"
        ident = f"{scope}:{unit}"
        return {"id": ident, "scope": scope, "unit": unit, "name": name, "about": about, "state": state, "boot": boot, "cpu": 0,
                "memory": 0, "since": since if state != "stopped" else 0, "restarts": restarts, "pid": int(u.get("MainPID") or 0),
                "program": program, "icon": icon, "kind": kind, "ports": [],
                "vital": next((say for rule, say in VITAL if re.fullmatch(rule, ident.removesuffix(".service"))), ""),
                "pinned": False, "file": u.get("FragmentPath", ""), "group": u.get("ControlGroup", "")}

    def sample(self, pins, holders):
        """All rows with their figures. holders: services that have an open port"""
        self.age += 1
        fine = [self.look(scope, {parts(i)[1] for i in [*pins, *holders, *self.touched] if i.startswith(scope + ":")}) for scope in ("user", "system")]
        now = time.monotonic()
        seconds, self.at = now - self.at if self.at else 0, now
        before, rows = {}, []
        loaded = self.rows["user"] + self.rows["system"]
        there = {r["id"] for r in loaded}
        for row in loaded + [r for r in self.idle["user"] + self.idle["system"] if r["id"] not in there and r["state"] == "stopped"]:
            row = {**row, "pinned": row["id"] in pins, "ports": []}
            group = row.pop("group")
            if group and row["state"] != "stopped":
                place = f"/sys/fs/cgroup{group}"
                used = re.search(r"usage_usec (\d+)", read(f"{place}/cpu.stat"))
                if used:
                    before[row["id"]] = int(used[1])
                    if row["id"] in self.before and seconds:
                        row["cpu"] = round(max(0, int(used[1]) - self.before[row["id"]]) / 1e4 / seconds / CPUS, 1)
                # Without the files the kernel keeps only while there is room
                spare = re.search(r"^inactive_file (\d+)", read(f"{place}/memory.stat"), re.M)
                row["memory"] = max(0, int(read(f"{place}/memory.current") or 0) - (int(spare[1]) if spare else 0))
            rows.append(row)
        self.before = before
        return rows, any(fine)


# --- Ports ---

def may_be_a_website(port):
    return port < GIVEN_BY_THE_KERNEL and port not in PRINTERS


class Ports:
    def __init__(self):
        self.answers = {}  # (address, port, holder) -> url, "" when it is no website

    @staticmethod
    def reach(address):
        if address.startswith("127.") or address == "::1" or address.startswith("::ffff:127."):
            return "computer"
        if address in ("0.0.0.0", "::", "*"):
            return "everybody"
        local = re.match(r"10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.|169\.254\.|100\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.|f[cde]", address)
        return "network" if local else "everybody"

    def ask(self, key, host, port):
        """One plain question, once for each program: is this a website?"""
        def question(secure):
            with socket.create_connection((host, port), timeout=1) as plain:
                line = plain
                if secure:
                    any_name = ssl.create_default_context()
                    any_name.check_hostname = False
                    any_name.verify_mode = ssl.CERT_NONE
                    line = any_name.wrap_socket(plain, server_hostname=host)
                line.sendall(f"GET / HTTP/1.1\r\nHost: localhost:{port}\r\nConnection: close\r\n\r\n".encode())
                line.settimeout(3)
                head = line.recv(1024)
                status = re.match(rb"HTTP/1\.[01] (\d+)", head)
                # Proxies and programs that only talk to other programs answer too, but have no page to show
                return bool(status) and (status[1][:1] in b"23" or status[1] in (b"401", b"403"))

        shown = "localhost" if host in ("127.0.0.1", "::1") else f"[{host}]" if ":" in host else host
        for secure in ([True] if port in SECURE else [False]):
            try:
                if question(secure):
                    self.answers[key] = f"http{'s' if secure else ''}://{shown}:{port}"
            except (OSError, ValueError):
                pass

    def sample(self):
        # Of programs of other users ss knows only the control group, which names the service
        code, out, _ = run("ss", "-ltnupeH")
        found = {}
        for line in out.splitlines() if not code else []:
            f = line.split()
            if len(f) < 6 or f[0] not in ("tcp", "udp"):
                continue
            address, _, port = f[4].rpartition(":")
            address = address.partition("%")[0].strip("[]")
            if not port.isdigit() or re.match(r"ff|22[4-9]\.|23\d\.", address):
                continue
            address = "::" if address == "*" else address
            holder = re.search(r'\("([^"]*)",pid=(\d+)', line)
            program, pid = (holder[1], int(holder[2])) if holder else ("", 0)
            group = re.search(r" cgroup:(\S+)", line)
            service = ""
            if group:
                last = next((p for p in reversed(group[1].split("/")) if p.endswith(".service")), "")
                if last and not last.startswith("user@"):
                    service = f"{'user' if '/user@' in group[1] else 'system'}:{last}"
                if not UNIT.fullmatch(service):
                    service = ""
            reach = self.reach(address)
            # The same program on both kinds of address is one door
            key = (f[0], int(port), pid or service, address if reach == "network" else reach)
            if key not in found or ":" in found[key]["address"]:
                found[key] = {"id": "", "protocol": f[0], "address": address, "port": int(port), "name": "", "program": program, "pid": pid,
                              "service": service, "reach": reach, "web": False, "url": "", "mine": self.is_mine(pid), "vital": ""}
        rows, used, asked = [], set(), set()
        for row in sorted(found.values(), key=lambda r: (r["port"], r["protocol"], r["address"], r["pid"])):
            host = f"[{row['address']}]" if ":" in row["address"] else row["address"]
            row["id"] = f"{row['protocol']}:{host}:{row['port']}"
            if row["id"] in used:
                row["id"] += f"#{row['pid'] or row['service']}"
            used.add(row["id"])
            name, web = PORTS.get(row["port"], ("", may_be_a_website(row["port"])))
            row["name"] = name
            if row["program"] in VITAL_PROGRAMS:
                row["vital"] = "The desktop, or a part of it, closes."
            if web and row["protocol"] == "tcp":
                key = (row["address"], row["port"], row["pid"] or row["service"])
                asked.add(key)
                if key not in self.answers:
                    self.answers[key] = ""
                    host = {"0.0.0.0": "127.0.0.1", "::": "::1"}.get(row["address"], row["address"])
                    threading.Thread(target=self.ask, args=(key, host, row["port"]), daemon=True).start()
                row["url"] = self.answers[key]
                row["web"] = row["url"] != ""
            rows.append(row)
        self.answers = {k: v for k, v in self.answers.items() if k in asked}
        return rows

    @staticmethod
    def is_mine(pid):
        try:
            return pid > 0 and os.stat(f"/proc/{pid}").st_uid == ME
        except OSError:
            return False


class Everything:
    def __init__(self):
        self.services, self.ports = Services(), Ports()
        self.doors = []

    def sample(self, look_at_ports=True):
        # Who holds a port is the dearest question
        if look_at_ports:
            self.doors = self.ports.sample()
        ports = [dict(p) for p in self.doors]
        services, fine = self.services.sample(pinned(), {p["service"] for p in ports if p["service"]})
        if not fine and not ports:
            fail("systemd does not answer, so there are no services to show.")
        by_id = {s["id"]: s for s in services}
        for port in ports:
            owner = by_id.get(port["service"])
            if not owner:
                port["service"] = ""
                port["name"] = port["name"] or port["program"] or "Unknown program"
                continue
            owner["ports"].append(port["id"])
            port["program"] = port["program"] or owner["program"]
            port["pid"] = port["pid"] or owner["pid"]
            port["vital"] = port["vital"] or owner["vital"]
            port["name"] = port["name"] or owner["name"]
        return {"summary": {"running": sum(s["state"] == "running" for s in services),
                            "failed": sum(s["state"] in ("failed", "looping") for s in services),
                            "ports": len(ports), "outside": sum(p["reach"] != "computer" for p in ports)},
                "services": services, "ports": ports}


def say(thing):
    try:
        print(json.dumps(thing, separators=(",", ":")), flush=True)
    except BrokenPipeError:
        os._exit(0)


def watch():
    everything = Everything()
    wait, turn, asked = 0.5, 0, False  # the first figures need two looks
    while True:
        say(everything.sample(asked or turn < 2 or turn % 2 == 0))
        if not turn:  # after the first answer, for systemd does one thing at a time
            threading.Thread(target=everything.services.look_at_files, daemon=True).start()
        asked = bool(select.select([0], [], [], wait)[0])
        if asked:
            line = os.read(0, 4096).decode(errors="replace")
            if not line:
                return
            everything.services.touched |= {i for i in line.split() if UNIT.fullmatch(i)}
            everything.services.shown = {"user": "", "system": ""}
        wait, turn = EVERY, turn + 1


# --- Log ---

def log(ident, lines, follow):
    scope, unit = parts(ident)
    cmd = ["journalctl", "--quiet", "--no-pager", "--output=json", "--output-fields=MESSAGE,PRIORITY", f"--lines={lines}",
           "--user-unit" if scope == "user" else "--unit", unit] + (["--follow"] if follow else [])
    try:
        child = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL)
    except OSError:
        fail("The log cannot be read: journalctl is missing.")
    signal.signal(signal.SIGTERM, lambda *_: (child.terminate(), sys.exit(0)))
    any_line = False

    def emit(raw_line):
        nonlocal any_line
        try:
            entry = json.loads(raw_line)
        except ValueError:
            return True
        text = entry.get("MESSAGE") or ""
        if isinstance(text, list):  # not plain text
            text = bytes(b for b in text if isinstance(b, int)).decode("utf-8", "replace")
        text = re.sub(r"\x1b\[[0-9;?]*[A-Za-z]|[\x00-\x08\x0b-\x1f\x7f]", "", text)
        level = int(entry.get("PRIORITY") or 6)
        any_line = True
        try:
            print(json.dumps({"time": int(entry.get("__REALTIME_TIMESTAMP", 0)) // 1000000,
                              "level": "error" if level <= 3 else "warning" if level == 4 else "info", "text": text},
                             separators=(",", ":")), flush=True)
            return True
        except BrokenPipeError:
            return False

    try:
        if follow:
            poller = select.poll()
            out_fd = child.stdout.fileno()
            poller.register(out_fd, select.POLLIN | select.POLLHUP)
            poller.register(1, select.POLLERR | select.POLLHUP)
            buf = b""
            done = False
            while not done:
                for fd, event in poller.poll():
                    if fd == 1:
                        done = True
                        break
                    chunk = os.read(out_fd, 65536)
                    if not chunk:
                        done = True
                        break
                    *ready_lines, buf = (buf + chunk).split(b"\n")
                    for raw_line in ready_lines:
                        if raw_line and not emit(raw_line):
                            return
            if buf:
                emit(buf)
        else:
            for line in child.stdout:
                if not emit(line):
                    return
    finally:
        if child.poll() is None:
            child.terminate()
            try:
                child.wait(timeout=3)
            except subprocess.TimeoutExpired:
                child.kill()
                child.wait()
    if (not follow and child.returncode) or not any_line and scope == "system" and not may_read_log():
        fail("Only administrators may read the log of this service.")


def may_read_log():
    import grp
    names = {grp.getgrgid(g).gr_name for g in os.getgroups()}
    return ME == 0 or bool(names & {"systemd-journal", "adm", "wheel"})


# --- Actions ---

def act(ident, what):
    scope, unit = parts(ident)
    verbs = {"start": "start", "stop": "stop", "restart": "restart", "enable": "enable", "disable": "disable", "clear": "reset-failed"}
    if what not in verbs:
        fail(f"Unknown action: {what}")
    # The person may take a while to answer the permission window
    code, _, error = systemctl(scope, verbs[what], "--", unit, timeout=300)
    if code:
        said = error.lower()
        if re.search(r"access denied|authentication|not authorized|permission denied|dismissed", said):
            fail("Permission was not given, so nothing was changed.")
        if "not found" in said or "not loaded" in said or "does not exist" in said:
            fail("This service is no longer installed.")
        if "masked" in said:
            fail("This service is blocked (masked), so nothing can start it.")
        if "refused" in said:
            fail("This service cannot be started or stopped by hand; others start it when they need it.")
        if "timed out" in said:
            fail("It did not answer in time. It may still be working on it.")
        if what in ("start", "restart"):
            fail("It started and failed again right away. The log says why.")
        fail("systemd refused: " + (error.strip().splitlines() or ["no reason given"])[0][:200])
    if what == "disable" and systemctl(scope, "is-enabled", "--", unit)[1].strip() == "enabled":
        fail("It is switched on for all users of this computer, so it still starts by itself.")


def end(ident):
    port = next((p for p in Everything().sample()["ports"] if p["id"] == ident), None)
    if not port:
        fail("This port is already closed.")
    if not port["mine"]:
        fail("This program belongs to the system." + (" Stop its service instead." if port["service"] else ""))
    try:
        program = os.pidfd_open(port["pid"])  # never a later program with the same number
        if not Ports.is_mine(port["pid"]):
            return
        signal.pidfd_send_signal(program, signal.SIGTERM)
        if not select.select([program], [], [], 3)[0]:
            signal.pidfd_send_signal(program, signal.SIGKILL)
    except ProcessLookupError:
        pass
    except OSError:
        fail("The program could not be ended.")


def main():
    signal.signal(signal.SIGINT, signal.SIG_DFL)
    match sys.argv[1:]:
        case ["list"]:
            everything = Everything()
            everything.sample()
            threading.Thread(target=everything.services.look_at_files, daemon=True).start()
            everything.services.read_files.wait(20)
            say(everything.sample())
        case ["watch"]:
            watch()
        case ["log" | "follow" as how, ident, *lines] if len(lines) < 2 and all(n.isdigit() for n in lines):
            log(ident, int(lines[0]) if lines else 200, how == "follow")
        case ["do", ident, what]:
            act(ident, what)
        case ["end", ident]:
            end(ident)
        case ["pin", ident, "on" | "off" as on]:
            pin(ident, on == "on")
        case _:
            print(__doc__, file=sys.stderr)
            sys.exit(2)


if __name__ == "__main__":
    main()
