#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Security for the user: modes, apps in compartments, tests. What needs the administrator is asked of muda-net.

  security.py status                     { ok, installed, mode, holds, net, apps, ... }
  security.py mode NAME                  unprotected | normal | private | strict | one of the user's
  security.py keep | back                the last change stays, or is undone
  security.py system KEY VALUE           one setting of the computer: on, off or a word
  security.py trust on|off [ASKED]       home networks or not: those the person was asked about, as status and network name them; else all of this moment
  security.py ports                      home networks reach what is on now, and no longer what is off
  security.py open ID [ADDRESS...]       an app the way the mode says
  security.py link ADDRESS...            the browser that belongs to the app it came from
  security.py close ID
  security.py app ID KEY VALUE           tunnel (NAME, *, -, or "" for as shipped) | camera on/off
  security.py add mail|browser NAME      a compartment of the user's
  security.py forget ID                  takes it out of the list; its folder stays
  security.py option KEY VALUE           tunnel, mailDirect, links, menu, auto, sharing
  security.py tunnel-add NAME FILE | tunnel-remove NAME | tunnel-free
  security.py portal MINUTES             sign-in page of a hotel
  security.py leaktest [TUNNEL]          asks am.i.mullvad.net and whoami.akamai.net, only now
  security.py check                      what is open on this computer
  security.py clean FILE...              copies without hidden data
  security.py cut camera|microphone|screen PROGRAM
  security.py vault create|open|close    the password on stdin
  security.py panic | calm
  security.py network                    after the network changed: { unknown, name, asked, lost }, lost: no home any more, for it has no password

Every answer is one line of JSON. An error is a word that the service translates, or the text of the program.
"""

import contextlib
import json
import os
import re
import select
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor
from functools import cache
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import hooks  # noqa: E402

HERE = Path(__file__).resolve().parent
HOME = Path.home()
CONFIG = hooks.xdg("CONFIG") / "muda"
DATA = hooks.xdg("DATA") / "muda" / "security"
PROGRAMS = hooks.xdg("DATA") / "applications"
RUNTIME = Path(os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}") / "muda-security"
MINE = hooks.Kept(CONFIG / "security.json", private=True)
NET, SAID = "/usr/local/lib/muda/muda-net", Path("/run/muda-net/status.json")
VERSION = 1
NAME = re.compile(r"[a-z][a-z0-9-]{0,14}")
WEB = re.compile(r"https?://[^\s\x00-\x1f]+", re.I)
SHARING = ("muda-lan-mouse.service", "muda-shared-input.service")
FIREFOX = ("librewolf", "firefox", "zen-browser", "thunderbird")
VAULT, OPENED = DATA / "vault", HOME / "Vault"
START = {"format": 1, "mode": "", "tunnel": "", "apps": {}, "added": [], "mailDirect": False, "links": False, "auto": False,
         "menu": False, "sharing": [], "known": {}, "was": None, "stopped": []}


class Problem(Exception):
    pass


def run(*args, feed=None, wait=20, env=None):
    try:
        use_env = {**os.environ, "LC_ALL": "C.UTF-8", "LANGUAGE": ""} if env is None else env
        done = subprocess.run(args, input=feed, capture_output=True, text=True, errors="replace", timeout=wait, env=use_env,
                              **({} if feed is not None else {"stdin": subprocess.DEVNULL}))
        return done.returncode, done.stdout.strip(), done.stderr.strip()
    except FileNotFoundError:
        return 127, "", "missing"
    except subprocess.TimeoutExpired:
        return 124, "", "slow"
    except OSError as e:
        return 1, "", str(e)


def last_line(err):
    return err.splitlines()[-1] if err else "No answer"


def active(whose, *units):
    """{ unit: is it on }, empty when systemd gives no answer"""
    return dict(zip(units, (word == "active" for word in run("systemctl", whose, "is-active", *units)[1].splitlines())))


def read(path):
    return hooks.read_json(Path(path)) or {}


def mine():
    return {**START, **MINE.read()}


@cache
def modes():
    shipped = read(HERE / "modes.json").get("modes", {})
    return {**shipped, **read(CONFIG / "security-modes.json").get("modes", {})}


def table(c):
    shipped = read(HERE / "compartments.json").get("compartments", [])
    return [{**a, **c["apps"].get(a["id"], {}), "own": a in c["added"]} for a in shipped + c["added"]]


def net():
    return read(SAID) if Path(NET).exists() else {}


def ask(verb, *args, feed=None):
    """muda-net, through polkit. Problem with a word or its text."""
    if not Path(NET).exists():
        raise Problem("setup")
    code, out, err = run("pkexec", NET, verb, *args, feed=feed, wait=180)
    if code == 0:
        return out
    if code in (126, 127):
        raise Problem("cancelled")
    raise Problem("lowers" if code == 3 else last_line(err))


def wish(state):
    """Without a question if it can be, with one if it lowers something."""
    text = json.dumps(state)
    try:
        ask("tighten", feed=text)
    except Problem as p:
        if str(p) != "lowers":
            raise
        ask("apply", feed=text)


# ---- Modes ----

def home_ports():
    """What home networks reach: phone, sending files, finding each other, and the shared desk when it is on."""
    import tomllib
    tcp, udp = ["1714-1764", "53317"], ["1714-1764", "53317", "5353"]
    try:
        own = tomllib.loads((CONFIG / "shared-input.toml").read_text())
    except (OSError, ValueError):
        own = {}
    stored = read(CONFIG / "modules.json")
    if "shared-input" in stored.get("enabled", {}):
        values = {**own, **stored.get("settings", {}).get("shared-input", {})}
        udp += [str(values.get("port", 4242)), str(values.get("clipboard_port", 47001))]
        tcp += [str(values.get("clipboard_port", 47001))]
    if "twindesk" in stored.get("enabled", {}):
        tcp, udp = tcp + ["47800"], udp + ["47801"]
    return {"tcp": tcp, "udp": udp}


def first_tunnel(c, n):
    names = [t["name"] for t in n.get("tunnels", []) if t["name"] != n["state"]["outer"]]
    return c["tunnel"] if c["tunnel"] in names else names[0] if names else ""


def differs(mode, n):
    """The points of the computer that are not as the mode wants them."""
    state = n.get("state", {})
    return [k for k, v in mode.get("system", {}).items() if k in state and state[k] != v]


def with_home_ports(state):
    # Opening ports needs the password, so they are only asked for when a home network is
    return {**state, **home_ports()} if state["firewall"] and state["home"] and state["trusted"] else state


def send_state(state):
    wish(with_home_ports(state))


def ports():
    state = net().get("state")
    if state and state["firewall"] and state["home"] and state["trusted"]:
        wanted = home_ports()
        if any(sorted(wanted[k]) != sorted(state[k]) for k in wanted):
            send_state(dict(state))


def set_mode(name):
    c, all_modes = mine(), modes()
    if name not in all_modes:
        raise Problem("No such mode")
    mode, n = all_modes[name], net()
    if n:
        state = {**n["state"], **mode.get("system", {})}
        # The whole computer goes through the chosen tunnel; with none, through the VPN of another program
        state["everything"] = (n["state"]["everything"] or first_tunnel(c, n)) if state["killswitch"] else ""
        if state != n["state"]:
            send_state(state)
    elif any(mode.get("system", {}).values()):
        raise Problem("setup")
    before, c["mode"] = c["mode"], name
    c["was"] = before if net().get("until") else None
    if mode.get("sharing", True):
        if c["stopped"]:
            run("systemctl", "--user", "start", *c["stopped"])
        c["stopped"] = []
    else:
        c["stopped"] = [u for u, on in active("--user", *SHARING).items() if on] or c["stopped"]
        run("systemctl", "--user", "stop", *SHARING)
        run("pkill", "-u", str(os.getuid()), "-x", "kdeconnectd")
    MINE.write(c)
    # Only what was started from here; a window that the user opened another way is theirs
    close(*(a["id"] for a in table(c) if a["kind"] == "browser" and "only" in mode and a["id"] not in mode["only"]))


def settle(verb):
    ask(verb)
    c = mine()
    if verb == "back" and c["was"] is not None:
        c["mode"] = c["was"]
    c["was"] = None
    MINE.write(c)


# ---- Apps ----

def tunnel_for(a, c, n):
    """The name of a tunnel, "" for directly. Problem when it must have one and there is none."""
    mode = modes().get(c["mode"], {"apps": "own"})
    own = a.get("tunnel", "")
    if mode["apps"] == "direct":
        if a["kind"] != "mail" or c["mailDirect"]:
            return ""
    elif mode["apps"] == "tunnel" and a["id"] not in mode.get("direct", []):
        own = own or "*"
    if own in ("", "-"):
        return ""
    if own != "*":
        return own
    found = first_tunnel(c, n) if n else ""
    if not found and not n.get("state", {}).get("killswitch"):
        raise Problem("tunnel")
    return found


def flatpak(app):
    return any((Path(p) / "app" / app).exists() for p in ("/var/lib/flatpak", HOME / ".local/share/flatpak"))


def program(a):
    for r in a.get("run", []):
        if flatpak(r[1]) if r[0] == "flatpak" else shutil.which(r[0]):
            return r
    return None


def by_id(c, ident):
    a = next((a for a in table(c) if a["id"] == ident), None)
    if not a:
        raise Problem("No such app")
    return a


def profile(folder, prefs):
    folder.mkdir(parents=True, exist_ok=True)
    folder.chmod(0o700)
    if prefs:
        (folder / "user.js").write_text("".join((HERE / "browser" / f"{p}.js").read_text() for p in ("base", prefs)))
    return folder


def apart(prog, folder, name, once):
    """What makes a browser start with a folder and a window class of its own"""
    if prog[0] in FIREFOX:
        return ["--profile", str(folder), *(["--no-remote"] if once else []), "--name", name]
    return [f"--user-data-dir={folder}", f"--class={name}"]


def in_tunnel(name, command, env):
    """The command as the user, inside the tunnel."""
    keep = [k for k in env if re.fullmatch(r"WAYLAND_DISPLAY|DISPLAY|XAUTHORITY|XDG_[A-Z_]+|DBUS_SESSION_BUS_ADDRESS|LANG|LC_ALL|TZ|TERM|COLORTERM|QT_QPA_PLATFORM\w*"
                                          r"|GDK_BACKEND|MOZ_ENABLE_WAYLAND|HYPRLAND_INSTANCE_SIGNATURE|MUDA_COMPARTMENT", k)]
    return ["pkexec", NET, "run", name, *(x for k in keep for x in ("--env", f"{k}={env[k]}")), "--cwd", str(HOME), "--", *command]


def scopes():
    """{ app: its running scopes }"""
    found = {}
    for line in run("systemctl", "--user", "list-units", "--type=scope", "--no-legend", "--plain", "muda-app-*.scope")[1].splitlines():
        hit = re.fullmatch(r"muda-app-(.+)-\d+\.scope", line.split()[0])
        if hit:
            found.setdefault(hit[1], []).append(hit[0])
    return found


def say(title, text):
    run("notify-send", "-a", "Muda", "-i", "security-high", title, text)


def become(command, env):
    """Nothing to clear up behind the app: this process turns into it and Python does not wait"""
    os.chdir(HOME)
    with open(os.devnull, "r+b") as nothing:
        for stream in (0, 1, 2):
            os.dup2(nothing.fileno(), stream)
    for number in (signal.SIGPIPE, signal.SIGXFSZ):
        signal.signal(number, signal.SIG_DFL)
    os.execvpe(command[0], command, env)


def open_app(ident, addresses, via=None):
    c, n = mine(), net()
    a = by_id(c, ident)
    addresses = [x for x in addresses if WEB.fullmatch(x) or a["kind"] == "mail" and x.startswith("mailto:") or a["kind"] == "files" and x.startswith("magnet:")]
    if a["kind"] == "web":
        return open_app(a["in"], [a["url"], *addresses], via)
    mode = modes().get(c["mode"], {})
    if a["kind"] == "browser" and "only" in mode and ident not in mode["only"]:
        raise Problem("only")
    prog = program(a)
    if not prog:
        raise Problem("missing:" + a["name"])
    tunnel = tunnel_for(a, c, n) if via is None else via
    if tunnel:
        # First alone: then an error is ours and not one of the app
        ask("run", tunnel, "--", "/usr/bin/true")
    env = {k: v for k, v in os.environ.items() if k != "TZ"}
    env["MUDA_COMPARTMENT"] = ident
    if ident != "daily":
        env["TZ"] = "UTC"
    folder = None
    if prog[0] == "flatpak":
        limits = ["--nofilesystem=home", "--nofilesystem=host", "--env=TZ=UTC", f"--env=MUDA_COMPARTMENT={ident}"]
        if a.get("camera") is False:
            limits += ["--nodevice=all", "--device=dri"]
        command = ["flatpak", "run", *limits, prog[1], *addresses]
    else:
        command = list(prog)
        if a.get("home") in ("own", "memory"):
            memory = a["home"] == "memory"
            if memory:
                RUNTIME.mkdir(mode=0o700, exist_ok=True)
            folder = profile(Path(tempfile.mkdtemp(prefix="once-", dir=RUNTIME)) if memory else DATA / ident, a.get("prefs"))
            command += apart(prog, folder, f"muda-{ident}", memory)
            folder = folder if memory else None
        command += addresses
    if tunnel:
        command = in_tunnel(tunnel, command, env)
    unit = f"muda-app-{ident}-{os.getpid()}"
    start = ["systemd-run", "--user", "--scope", "--quiet", "--collect", f"--unit={unit}", "--", *command]
    if not folder and not tunnel:
        become(start, env)
    try:
        subprocess.run(start, env=env, cwd=HOME, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    finally:
        if folder:
            # The browser may write for a moment after its window is gone
            time.sleep(1)
            shutil.rmtree(folder, ignore_errors=True)
        if tunnel:
            run("pkexec", NET, "release", tunnel)


def link(addresses):
    c, n = mine(), net()
    mode = modes().get(c["mode"], {"links": "daily"})
    came = os.environ.get("MUDA_COMPARTMENT", "")
    origin = next((a for a in table(c) if a["id"] == came and a["kind"] in ("chat", "mail")), None)
    if origin and "only" not in mode:
        # Seen from outside, the link belongs to the same address as the app it was in
        return open_app("medium", addresses, tunnel_for(origin, c, n))
    open_app(mode.get("links", "daily"), addresses)


def close(*idents):
    c = mine()
    apps, running = [by_id(c, i) for i in idents], scopes()
    units = [u for a in apps for u in running.get(a["id"], [])]
    if units:
        run("systemctl", "--user", "stop", *units)
    for prog in (program(a) for a in apps if a["id"] in running):
        if prog and prog[0] == "flatpak":
            run("flatpak", "kill", prog[1])


def add(kind, name):
    if not NAME.fullmatch(name) or len(name) > 10:
        raise Problem("name")
    c = mine()
    ident = f"{kind}-{name}" if kind == "mail" else name
    if any(a["id"] == ident for a in table(c)):
        raise Problem("taken")
    # A mail account gets a tunnel of its own name: no two accounts share an address
    c["added"].append({"id": ident, "name": name, "kind": kind, "run": [["librewolf"], ["firefox"]], "home": "own",
                       "prefs": "mail" if kind == "mail" else "calls", "tunnel": ident if kind == "mail" else ""})
    MINE.write(c)
    if c["menu"]:
        entries(c)


def set_app(ident, key, value):
    c = mine()
    by_id(c, ident)
    own = c["apps"].setdefault(ident, {})
    if key == "camera" and value in ("on", "off"):
        own["camera"] = value == "on"
    elif key == "tunnel" and (value in ("*", "-", "") or NAME.fullmatch(value)):
        own["tunnel"] = value
        if value == "":
            del own["tunnel"]
    else:
        raise Problem("Wrong value")
    MINE.write(c)


def option(key, value):
    c = mine()
    if key in ("mailDirect", "links", "menu", "auto"):
        c[key] = value == "on"
    elif key == "tunnel" and (value == "" or NAME.fullmatch(value)):
        c[key] = value
    elif key == "sharing":
        # Classes of windows that others do not see while the screen is shared
        c[key] = [x for x in json.loads(value) if isinstance(x, str) and 0 < len(x) <= 80 and x.isprintable()][:40]
    else:
        raise Problem("Wrong value")
    if key == "links":
        c = own_links(c, value == "on")
    MINE.write(c)
    if key == "menu":
        entries(c)


def muda_exec():
    installed = hooks.xdg("DATA") / "muda/current/bin/muda"
    return hooks.exec_word(installed if os.access(installed, os.X_OK) else HERE.parents[1] / "bin/muda")


def entries(c):
    """One entry in the menus of the desktop for each app here that is installed; those not wanted any more go."""
    PROGRAMS.mkdir(parents=True, exist_ok=True)
    wanted = {f"muda-app-{a['id']}.desktop": a for a in table(c) if program(by_id(c, a["in"]) if a["kind"] == "web" else a)} if c["menu"] else {}
    for old in PROGRAMS.glob("muda-app-*.desktop"):
        if old.name not in wanted:
            old.unlink()
    icons = {"browser": "web-browser", "mail": "mail-client", "chat": "internet-chat", "web": "internet-chat"}
    cmd = muda_exec()
    for name, a in wanted.items():
        (PROGRAMS / name).write_text(f"[Desktop Entry]\nType=Application\nName={a['name']} (Security)\nIcon={icons.get(a['kind'], 'folder-download')}\n"
                                     f"Exec={cmd} security open {a['id']} %u\nCategories=Network;\nStartupWMClass=muda-{a['id']}\n")


def own_links(c, on):
    entry = PROGRAMS / "muda-links.desktop"
    if on:
        now = run("xdg-settings", "get", "default-web-browser")[1]
        if now != entry.name:
            c["browser"] = now
        PROGRAMS.mkdir(parents=True, exist_ok=True)
        entry.write_text("[Desktop Entry]\nType=Application\nName=Browser of the app\nNoDisplay=true\nIcon=web-browser\n"
                         f"Exec={muda_exec()} security link %u\nMimeType=x-scheme-handler/http;x-scheme-handler/https;text/html;\n")
        code, _, err = run("xdg-settings", "set", "default-web-browser", entry.name)
        if code:
            raise Problem(err or "missing:xdg-settings")
    else:
        if c.get("browser"):
            run("xdg-settings", "set", "default-web-browser", c.pop("browser"))
        entry.unlink(missing_ok=True)
    return c


# ---- The computer ----

def system(key, value):
    n = net()
    if not n:
        raise Problem("setup")
    state = dict(n["state"])
    if key not in state or not isinstance(state[key], (bool, str)):
        raise Problem("Wrong value")
    state[key] = value == "on" if isinstance(state[key], bool) else "" if value == "off" else value
    if key == "everything":
        state["killswitch"] = bool(state["everything"]) or value == "other"
        state["everything"] = "" if value == "other" else state["everything"]
    send_state(state)


def connections():
    rows = [r.split(":") for r in run("nmcli", "-t", "-f", "UUID,TYPE,NAME", "connection", "show", "--active")[1].splitlines()]
    return [(r[0], ":".join(r[2:]).replace("\\", "")) for r in rows if len(r) > 2 and r[1] in ("802-3-ethernet", "802-11-wireless")]


def names_of(networks):
    return ", ".join(name for _, name in networks)


def ids_of(networks):
    return ",".join(uuid for uuid, _ in networks)


def without_password(uuid):
    """Anybody can make such a Wi-Fi and give it the name of another: it is never home. muda-net decides the same by itself"""
    kind, _, key = run("nmcli", "-g", "connection.type,802-11-wireless-security.key-mgmt", "connection", "show", uuid)[1].partition("\n")
    return kind == "802-11-wireless" and key.strip() in ("", "none", "owe")


def home_here(n):
    """The active networks that count as home now. An older muda-net goes by the connection alone"""
    return set(n.get("here", n.get("state", {}).get("trusted", [])))


def leads_nowhere(uuid, n):
    """A cable without a router: nothing there tells one place from another"""
    return n.get("routers", {}).get(uuid) == ""


def place_of(uuid, n):
    """One connection serves every cable: with a cable the router belongs to the name of the place"""
    way = n.get("routers", {}).get(uuid)
    return uuid if way is None else f"{uuid} {way}"


def trust(on, asked=None):
    n, c = net(), mine()
    if not n:
        raise Problem("setup")
    now = {u for u, _ in connections()}
    if not now:
        raise Problem("offline")
    if asked is not None:
        if not set(asked.split(",")) <= now:
            raise Problem("moved")
        now = set(asked.split(","))
    if on and any(without_password(u) for u in now):
        raise Problem("open")
    if on and any(leads_nowhere(u, n) for u in now):
        raise Problem("nowhere")
    old, here = set(n["state"]["trusted"]), home_here(n)
    leaving = set() if on else old & here & now
    if on and not now <= here:
        state = with_home_ports({**n["state"], "trusted": sorted(old | now)})
        ask("home", ",".join(sorted(now)), feed=json.dumps(state)) if "here" in n else wish(state)
    elif leaving:
        send_state({**n["state"], "trusted": sorted(old - leaving)})
    for u in now:
        c["known"] = {place: word for place, word in c["known"].items() if place != u and not (u in leaving and place.startswith(u))}
        c["known"][place_of(u, n)] = "home" if on else "other"
    MINE.write(c)


def network():
    """An unknown network raises the mode by itself; lowering it again is always asked."""
    if net():
        ask("status")
    c, n, now = mine(), net(), connections()
    bare = {u for u, _ in now if without_password(u)}
    lost = [x for x in now if x[0] in bare and c["known"].get(x[0]) == "home"]
    if lost and n:
        c["known"].update({u: "other" for u, _ in lost})
        MINE.write(c)
        wish({**n["state"], "trusted": sorted(set(n["state"]["trusted"]) - bare)})
    word = {u: "other" if u in bare or leads_nowhere(u, n) else c["known"].get(place_of(u, n)) for u, _ in now}
    unknown = [x for x in now if word[x[0]] is None]
    raised = False
    before_routers_counted = {u: c["known"].get(u) for u, _ in now}
    if c["auto"] and any((word[u] or before_routers_counted[u]) != "home" for u, _ in now) and c["mode"] == "normal":
        set_mode("private")
        raised = True
    return {"unknown": bool(unknown), "name": names_of(unknown or now), "asked": ids_of(unknown), "raised": raised, "lost": names_of(lost), "home": bool(now) and all(word[u] == "home" for u, _ in now)}


def tunnel_add(name, file):
    if not NAME.fullmatch(name):
        raise Problem("name")
    try:
        text = Path(file.removeprefix("file://")).read_text()[:65536]
    except (OSError, UnicodeDecodeError):
        raise Problem("file")
    ask("import", name, feed=text)


def tunnel_free():
    """Cloudflare WARP: no account and no file. Cloudflare sees the address of the user."""
    if not shutil.which("wgcf"):
        raise Problem("missing:wgcf")
    folder = profile(DATA / "warp", None)
    account, file = folder / "wgcf-account.toml", folder / "profile.conf"

    def wgcf(*words):
        code, _, err = run("wgcf", *words, "--config", str(account), wait=60)
        if code:
            raise Problem(last_line(err))

    if not account.exists():
        wgcf("register", "--accept-tos")
    wgcf("generate", "--profile", str(file))
    try:
        ask("import", "warp", feed=file.read_text())
    finally:
        file.unlink()


UNTIL_ONLINE = """
online() { curl -q --noproxy '*' -s --max-time 5 http://ping.archlinux.org/nm-check.txt | grep -q 'NetworkManager is online'; }
read -r way </proc/self/cgroup; echo "${way#0::}"
read -r _ || exit 1
online && { echo needless; exit; }
"$@" </dev/null >/dev/null & page=$!
while kill -0 "$page"; do sleep 3; online && { echo online; exit; }; done
"""


def sign_in(minutes):
    """The page of a hotel in a browser of its own, which alone goes out directly for some minutes.
    It says where it is and waits for the way out; without one it never starts. Once the internet is there it closes."""
    prog = program({"run": [["librewolf"], ["firefox"], ["chromium"]]})
    if not prog:
        raise Problem("missing:LibreWolf")
    RUNTIME.mkdir(mode=0o700, exist_ok=True)
    folder = profile(Path(tempfile.mkdtemp(prefix="portal-", dir=RUNTIME)), "once")
    unit = f"muda-portal-{os.getpid()}.scope"
    browser = subprocess.Popen(["systemd-run", "--user", "--scope", "--quiet", "--collect", f"--unit={unit}", "--", "sh", "-c", UNTIL_ONLINE,
                                "sh", *prog, *apart(prog, folder, "muda-portal", True), "http://neverssl.com"],
                               start_new_session=True, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
    opened = False
    try:
        group = browser.stdout.readline().strip() if select.select([browser.stdout], [], [], 20)[0] else ""
        if not group:
            raise Problem("No answer")
        ask("portal", str(minutes), group)
        opened = True
        print(json.dumps({"opened": True}), flush=True)
        if not sys.stdin.isatty():
            sys.stdin.read()
        browser.stdin.write("\n")
        browser.stdin.close()
        said = [line.strip() for line in browser.stdout]
        return {"online": "online" in said, "needless": "needless" in said}
    finally:
        for number in (signal.SIGTERM, signal.SIGHUP):
            signal.signal(number, signal.SIG_IGN)
        run("systemctl", "--user", "stop", unit)
        shutil.rmtree(folder, ignore_errors=True)
        closes_without_password = net().get("closes")
        if opened and closes_without_password:
            try:
                ask("portal-close")
            except Problem:
                pass


# ---- Tests, only when asked ----

def seen(prefix):
    code, out, _ = run(*prefix, "curl", "-q", "--noproxy", "*", "-fsS", "--max-time", "8", "https://am.i.mullvad.net/json", wait=25)
    got = {}
    try:
        got = json.loads(out) if code == 0 else {}
    except ValueError:
        pass
    code, out, _ = run(*prefix, "getent", "ahostsv4", "whoami.akamai.net", wait=25)
    return {"ip": str(got.get("ip") or ""), "country": str(got.get("country") or ""), "dns": out.split()[0] if code == 0 and out else ""}


def leaktest(name=""):
    n = net()
    name = name or (first_tunnel(mine(), n) if n else "")
    if not name:
        raise Problem("tunnel")
    if not NAME.fullmatch(name):
        raise Problem("name")
    ask("run", name, "--", "/usr/bin/true")
    try:
        with ThreadPoolExecutor() as pool:
            direct, inside = pool.map(seen, ([], ["pkexec", NET, "run", name, "--"]))
    finally:
        run("pkexec", NET, "release", name)
    whole = n["state"]["everything"] == name
    verdict = "unknown" if not inside["ip"] else "good" if whole else "leak" if direct["ip"] == inside["ip"] else "dns" if direct["dns"] and direct["dns"] == inside["dns"] else "good"
    return {"tunnel": name, "direct": direct, "inside": inside, "verdict": verdict}


def ufw_enabled():
    """Its service runs also when it is switched off"""
    return re.search(r"^ENABLED=yes", hooks.read(Path("/etc/ufw/ufw.conf")), re.M | re.I) is not None


def check():
    """[{ id, good (true, false, null: only to know, or could not be read), detail }]"""
    n, out = net(), []

    def tell(ident, good, detail=""):
        out.append({"id": ident, "good": good, "detail": detail})

    with ThreadPoolExecutor() as pool:
        services = pool.submit(active, "--system", "ufw", "firewalld", "sshd", "opensnitchd")
        waiting = pool.submit(run, "ss", "-Hltunp")
        drives = pool.submit(run, "lsblk", "-J", "-o", "NAME,TYPE,MOUNTPOINTS")
        lookup = pool.submit(run, "resolvectl", "status")
        audit = pool.submit(run, "arch-audit", "-qu", wait=30) if shutil.which("arch-audit") else None

    state, units = n.get("state", {}), services.result()
    other = "ufw" if units.get("ufw") and ufw_enabled() else "firewalld" if units.get("firewalld") else ""
    ours = bool(state.get("firewall") and n.get("holds"))
    guarded = ours or bool(other)
    tell("firewall", True if guarded else False if units else None, "" if ours else other)
    code, rows, _ = waiting.result()
    heard = {}
    for row in rows.splitlines():
        f = row.split()
        where, _, port = f[4].rpartition(":")
        if not re.match(r"127\.|\[::1\]|.*%lo$", where):
            who = re.search(r'\(\("([^"]+)"', row)
            heard[f"{port}/{f[0]}"] = who[1] if who else ""
    tell("ports", None if code else guarded or not heard, ", ".join(f"{k} {v}".strip() for k, v in sorted(heard.items(), key=lambda x: int(x[0].split("/")[0]) if x[0][0].isdigit() else 0)[:12]))

    def crypt(tree, inside=False):
        for d in tree:
            now = inside or d.get("type") == "crypt"
            if "/" in (d.get("mountpoints") or []):
                return now
            deeper = crypt(d.get("children", []), now)
            if deeper is not None:
                return deeper
        return None

    try:
        disk = crypt(json.loads(drives.result()[1])["blockdevices"])
    except (ValueError, KeyError):
        disk = None
    tell("disk", disk)
    efi = next(iter(Path("/sys/firmware/efi/efivars").glob("SecureBoot-*")), None)
    try:
        tell("boot", None if efi is None else efi.read_bytes()[-1] == 1)
    except OSError:
        tell("boot", None)
    if audit:
        code, holes, _ = audit.result()
        tell("holes", None if code else holes == "", ", ".join(holes.split()[:12]))
    tell("restart", Path("/usr/lib/modules", os.uname().release).is_dir())
    if units.get("sshd"):
        tell("ssh", None)
    if units.get("opensnitchd"):
        tell("watch", True, "OpenSnitch")
    code, names, _ = lookup.result()
    tell("dns", True if state.get("dns") or "+DNSOverTLS" in names else None if code else False, state.get("dns", ""))
    return out


# ---- Files, recordings, vault, panic ----

def clean(*files):
    if not shutil.which("mat2"):
        raise Problem("missing:mat2")
    done, failed = [], []
    for f in files:
        path = Path(f.removeprefix("file://")).resolve()
        # mat2 writes NAME.cleaned.EXT beside it and leaves the file as it is
        (done if path.is_file() and run("mat2", "--", str(path), wait=120)[0] == 0 else failed).append(path.name)
    if failed:
        raise Problem("clean:" + ", ".join(failed))
    return {"cleaned": len(done)}


def cut(kind, who):
    """Ends what one program records of one kind, both named as privacy.py names them; it may ask again."""
    sys.path.append(str(HERE.parents[1] / "shell" / "profiles" / "services"))
    from privacy import program, recorders
    try:
        found = {number for number, what, p in recorders(json.loads(run("pw-dump")[1])) if what == kind and program(p) == who}
    except ValueError:
        raise Problem("missing:pipewire") from None
    for number in found:
        run("pw-cli", "destroy", str(int(number)))


@contextlib.contextmanager
def writable_only_for_the_mount(folder):
    """fusermount3 wants a folder one may write to. The descriptor stays the folder below the mount, so nothing is saved there unprotected once it is closed."""
    below = os.open(folder, os.O_RDONLY | os.O_DIRECTORY)
    try:
        os.fchmod(below, 0o700)
        yield
    finally:
        os.fchmod(below, 0o500)
        os.close(below)


def vault(verb):
    if not shutil.which("gocryptfs"):
        raise Problem("missing:gocryptfs")
    if verb == "close":
        if os.path.ismount(OPENED):
            unmount = shutil.which("fusermount3") or "fusermount"
            code, _, err = run(unmount, "-u", str(OPENED))
            if code:
                raise Problem("busy")
        return
    if verb == "open" and os.path.ismount(OPENED):
        return
    word = sys.stdin.readline().rstrip("\n")
    if len(word) < 8:
        raise Problem("short")
    OPENED.mkdir(mode=0o700, exist_ok=True)
    lying = sorted(os.listdir(OPENED))
    if lying:
        OPENED.chmod(0o700)
        raise Problem("plain:" + ", ".join(lying[:5]) + (" ..." if len(lying) > 5 else ""))
    if verb == "create":
        if (VAULT / "gocryptfs.conf").exists():
            raise Problem("taken")
        VAULT.mkdir(parents=True, exist_ok=True, mode=0o700)
        code, _, err = run("gocryptfs", "-init", "-q", "-passfile", "/dev/stdin", str(VAULT), feed=word + "\n", wait=60)
    if verb == "open" or code == 0:
        with writable_only_for_the_mount(OPENED):
            code, _, err = run("gocryptfs", "-q", "-idle", "15m", "-passfile", "/dev/stdin", str(VAULT), str(OPENED), feed=word + "\n", wait=60)
    if code:
        raise Problem("password" if code == 12 else last_line(err))


def panic():
    """Everything is tried; the worst of what did not work is said at the end."""
    offline = run("nmcli", "networking", "off")[0] == 0
    c = mine()
    close(*(a["id"] for a in table(c) if a["id"] != "daily" and a["kind"] != "web"))
    run("wl-copy", "--clear")
    stuck = None
    if os.path.ismount(OPENED):
        try:
            vault("close")
        except Problem as p:
            stuck = p
    if not offline:
        raise Problem("online")
    if stuck:
        raise stuck


# ---- Answers ----

def status():
    c, n, all_modes = mine(), net(), modes()
    if c["was"] is not None and not (n.get("until", 0) > time.time()):
        # Nobody said "keep" and muda-net went back by itself, or it was kept elsewhere
        if differs(all_modes.get(c["mode"], {}), n):
            c["mode"] = c["was"]
        c["was"] = None
        MINE.write(c)
    mode = all_modes.get(c["mode"], {})
    apps, running = [], scopes()
    for a in table(c):
        base = by_id(c, a["in"]) if a["kind"] == "web" else a
        lacks = False
        try:
            goes = tunnel_for(base, c, n)
        except Problem:
            goes, lacks = "", True
        lacks = lacks or bool(goes) and goes not in [t["name"] for t in n.get("tunnels", [])]
        apps.append({"id": a["id"], "name": a["name"], "kind": a["kind"], "present": program(base) is not None, "tunnel": base.get("tunnel", ""), "goes": goes, "lacks": lacks,
                     "isolated": base.get("run", [[""]])[0][0] == "flatpak", "camera": base.get("camera", True), "own": a["own"], "memory": a.get("home") == "memory",
                     "blocked": base["kind"] == "browser" and "only" in mode and base["id"] not in mode["only"],
                     "running": a["id"] in running})
    now = connections()
    here = home_here(n)
    wrong = differs(mode, n) if n else []
    return {"installed": bool(n), "placed": Path(NET).exists(), "outdated": bool(n) and (n.get("version") != VERSION or "closes" not in n or "here" not in n), "mode": c["mode"], "modes": list(all_modes), "wrong": wrong,
            "holds": n.get("holds", True) and not wrong, "net": n, "tunnel": first_tunnel(c, n) if n else "", "apps": apps,
            "mailDirect": c["mailDirect"], "links": c["links"], "menu": c["menu"], "auto": c["auto"], "sharing": c["sharing"],
            "network": names_of(now), "asked": ids_of(now), "home": bool(now) and all(u in here for u, _ in now), "open": any(without_password(u) for u, _ in now),
            "tools": {t: shutil.which(t) is not None for t in ("wgcf", "mat2", "gocryptfs")},
            "vault": "open" if os.path.ismount(OPENED) else "closed" if (VAULT / "gocryptfs.conf").exists() else "none"}


def forget(ident):
    c = mine()
    c["added"] = [a for a in c["added"] if a["id"] != ident]
    MINE.write(c)
    if c["menu"]:
        entries(c)


def main(args):
    verb, rest = (args[0], args[1:]) if args else ("status", [])
    if verb == "open" and rest or verb == "link":
        # From a menu or another program nobody reads the answer
        try:
            open_app(rest[0], rest[1:]) if verb == "open" else link(rest)
        except Problem as p:
            if not sys.stdout.isatty() and os.environ.get("MUDA_ANSWER") != "1":
                say("Not opened", {"tunnel": "It needs a tunnel, and there is none yet.", "only": "This mode only allows the strict browser.",
                                   "setup": "Security is not set up yet."}.get(str(p), str(p).replace("missing:", "Not installed: ")))
            raise
        return {}
    verbs = {
        "status": (0, 0, status), "mode": (1, 1, set_mode), "keep": (0, 0, lambda: settle("keep")), "back": (0, 0, lambda: settle("back")), "system": (2, 2, system),
        "ports": (0, 0, ports), "close": (1, 1, close), "app": (3, 3, set_app), "option": (2, 2, option), "tunnel-add": (2, 2, tunnel_add),
        "tunnel-remove": (1, 1, lambda t: ask("remove", t)), "tunnel-free": (0, 0, tunnel_free), "portal": (1, 1, lambda m: sign_in(int(m))),
        "check": (0, 0, lambda: {"items": check()}), "panic": (0, 0, panic), "calm": (0, 0, lambda: run("nmcli", "networking", "on") and None),
        "network": (0, 0, network), "refresh": (0, 0, lambda: ask("status") and None), "trust": (1, 2, lambda on, *asked: trust(on == "on", *asked)),
        "add": (2, 2, add, "mail", "browser"), "forget": (1, 1, forget), "leaktest": (0, 1, leaktest), "clean": (1, len(rest), clean),
        "cut": (2, 2, cut, "camera", "microphone", "screen"), "vault": (1, 1, vault, "create", "open", "close"),
    }
    if verb in verbs:
        least, most, work, *firsts = verbs[verb]
        if least <= len(rest) <= most and (not firsts or rest[0] in firsts):
            return work(*rest) or {}
    print(__doc__, file=sys.stderr)
    raise Problem("Unknown question")


if __name__ == "__main__":
    for number in (signal.SIGTERM, signal.SIGHUP):
        signal.signal(number, lambda *_: sys.exit(1))
    try:
        said = {"ok": True, **main(sys.argv[1:])}
    except Problem as p:
        said = {"ok": False, "error": str(p)}
    except (OSError, ValueError, LookupError) as e:
        said = {"ok": False, "error": f"{type(e).__name__}: {e}"}
    print(json.dumps(said))
    sys.exit(0 if said["ok"] else 1)
