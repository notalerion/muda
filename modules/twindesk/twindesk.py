#!/usr/bin/env -S python3 -I
# SPDX-License-Identifier: GPL-3.0-or-later
"""TwinDesk as a provider of the shared desk (docs/MODULES.md).

  twindesk.py apply|undo|check      module hooks; the engine's JSON on the standard input
  twindesk.py status                what the settings page shows, as JSON
  twindesk.py move ID X Y           put a computer with its top left there on the map of all screens; answers like status
  twindesk.py remove ID             forget a paired device that is gone
  twindesk.py window                open TwinDesk's own window: pairing, phones, looking for updates
  twindesk.py access                TwinDesk's Fix: its helper alone may read mouse and keyboard; asks for the password
  twindesk.py noaccess              takes that right away again; asks for the password
  twindesk.py run                   what the service runs: waits for the compositor, then listens (listen.py) or starts it
  twindesk.py awake                 becomes TwinDesk; a timer asks from then on whether it is still needed
  twindesk.py rest                  what that timer runs: nobody near and nobody looking, listen.py takes its place again
  twindesk.py forget                delete its data, pairings, keys, settings, and take the right away

The program is built by `build` next to this file and runs as a transient unit of the user's
systemd, so no file of ours is left in the user's configuration. All its data is in one folder.
"""

import filecmp
import grp
import json
import os
import pathlib
import re
import shutil
import signal
import socket
import stat
import subprocess
import sys
import time

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))
import hooks  # noqa: E402

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import listen  # noqa: E402

HERE = pathlib.Path(__file__).resolve().parent
UNIT = "muda-twindesk.service"
REST = "muda-twindesk-rest"
REST_EVERY = 90
ONLY_WAITED_FOR = ("waiting", "connecting", "reconnecting")
SWITCHES = {"pointer": True, "clipboard": True, "files": True, "phone": False}
HELPER = "macshare-linuxhelper"
SCOPED = pathlib.Path("/usr/local/libexec/twindesk")
PORTS = {"tcp": listen.TCP, "udp": listen.UDP}
WALL = pathlib.Path("/run/muda-net/status.json")
# Switch -> what TwinDesk calls it in its pairs. Off here stays off, whatever a paired computer says
# (patches/off-is-off.patch)
PAIRED = {"pointer": "cursor", "clipboard": "clipboard", "files": "files"}
WITHOUT_SWITCH = ("notifs", "apps", "audio", "mic", "rezume", "terminal")
FLAGS = {"pointer": ("kvm", ("mouse", "keyboard", "driveOther", "beDriven")), "clipboard": ("clipboard", ("enabled", "send", "receive", "images")),
         "files": ("files", ("shortcuts", "dropToMac", "acceptFromMac", "edgeDrag"))}
PAGES = {"pointer": {"cursor", "keyboard"}, "clipboard": {"clipboard"}, "files": {"files"}}
# Pages of TwinDesk that belong to what we use; every other module of it is off and not loaded
KEEP = {"cursor", "keyboard", "clipboard", "files", "multi"}
ALL = ("home explore share receive apps cursor keyboard remote activity clipboard notifications files edgeflick "
       "fileshelf mount audio camera controller rezume terminal calls messages media pfiles papps mirror deck drop "
       "debug web airplay iossign multi fullkvm phoneunlock").split()


class Problem(Exception):
    pass


class Asleep(Problem):
    """It has not said yet where it can be asked."""


def app_dir():
    return pathlib.Path(os.environ.get("MUDA_TWINDESK_DIR") or HERE.parent.parent / "build" / "twindesk" / "current")


def data_dir():
    state = os.environ.get("MUDA_STATE_DIR")
    if not state:
        state = pathlib.Path(os.environ.get("XDG_STATE_HOME") or pathlib.Path.home() / ".local" / "state") / "muda"
    return pathlib.Path(state) / "twindesk"


def read(name, default):
    return listen.read(data_dir(), name, default)


def is_damaged(path):
    try:
        json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        return False
    except ValueError:
        return True
    return False


def write(name, value):
    folder = data_dir()
    folder.mkdir(parents=True, exist_ok=True, mode=0o700)
    if is_damaged(folder / name):
        shutil.copy2(folder / name, folder / f"{name}.damaged-{time.strftime('%Y%m%d-%H%M%S')}")
    hooks.write(folder / name, json.dumps(value, indent=2), private=True)


# --- settings ---


def merge(old, new):
    """`new` over `old`, section by section: what the user set in TwinDesk's window stays."""
    out = dict(old)
    for key, value in new.items():
        out[key] = merge(out.get(key) if isinstance(out.get(key), dict) else {}, value) if isinstance(value, dict) else value
    return out


def wanted(switches, look):
    """settings.json and multi.json for these switches (its linux/settings.js has the meaning)."""
    on = {**SWITCHES, **{k: v for k, v in switches.items() if k in SWITCHES and isinstance(v, bool)}}
    phone = on["phone"]
    gone = set().union(*(PAGES[s] for s in PAGES if not on[s]))
    settings = {
        "kvm": {"mouse": on["pointer"], "keyboard": on["pointer"], "driveOther": on["pointer"], "beDriven": on["pointer"]},
        "clipboard": {"enabled": on["clipboard"], "send": on["clipboard"], "receive": on["clipboard"], "images": on["clipboard"], "skipConcealed": True, "historySize": 0,
                      "queue": False},
        "files": {"shortcuts": on["files"], "dropToMac": on["files"], "acceptFromMac": on["files"], "edgeDrag": on["files"],
                  "plain": False, "shareOn": False, "mountMac": False},
        "net": {"ble": phone, "blePc": False, "autoPhone": phone, "tailscale": False},
        # Its updater: only when the user presses the button in its window
        "updates": {"auto": False, "remind": False, "install": False},
        "app": {"localApi": True, "keepAwake": False, "keepAwakeAlways": False},
        "setup": {"done": True},
        "modules": {"off": [m for m in ALL if m in gone or m not in KEEP and not (phone and m == "mirror")], "was": []},
        "terminal": {"enabled": False, "allowMac": False},
        "remote": {"allow": phone},
        "notifs": {"send": False, "receive": False},
        "audio": {"send": False, "receive": False, "micReceive": False},
        "pcApps": {"allow": False},
        "macApps": {"on": False},
        "pcScreen": {"remote": False},
        "web": {"on": False},
        "drop": {"on": False},
        "deckOff": True,
        "ui": {"style": "simple", "theme": "system", **look},
        # The versions of its settings that move old choices around once
        "rev": 12,
    }
    # Several devices at once: the only way that has a layout, and a door for scripts
    multi = {"on": True, "mesh": {"autoJoin": False, "chosen": True, "shareLogs": False, "collectLogs": False}}
    return settings, multi, [name for switch, name in PAIRED.items() if not on[switch]]


def look_of(payload):
    """The accent of the active style. Light or dark it takes from the desktop by itself."""
    accent = (payload.get("tokens") or {}).get("accent")
    match = re.fullmatch(r"#(?:[0-9a-fA-F]{2})?([0-9a-fA-F]{6})", accent) if isinstance(accent, str) else None
    return {"accent": "#" + match[1].lower()} if match else {}


# --- the running program ---


def systemctl(*args):
    return subprocess.run(["systemctl", "--user", *args], capture_output=True, text=True, timeout=8)


def running():
    try:
        return systemctl("is-active", UNIT).stdout.strip() in ("active", "activating")
    except (OSError, subprocess.TimeoutExpired):
        return False


def alone():
    """Of stopping and resting one at a time: what was switched off must not be started again."""
    return hooks.locked(data_dir().with_name("twindesk.lock"))


def stop():
    with alone():
        end()


def end():
    systemctl("stop", REST + ".timer")
    if running():
        systemctl("stop", UNIT)
    systemctl("reset-failed", UNIT)
    if running():
        raise Problem("TwinDesk does not stop")
    left = own_pid()
    for sign, wait in ((signal.SIGTERM, 4), (signal.SIGKILL, 1)):
        until = time.monotonic() + wait
        if left and left == own_pid():
            os.kill(left, sign)
        while left and left == own_pid() and time.monotonic() < until:
            time.sleep(0.05)


def own_pid():
    """TwinDesk itself, or 0. Chromium moves into a systemd scope of its own, where stopping our unit does not reach it."""
    try:
        pid = int(os.readlink(data_dir() / "SingletonLock").rpartition("-")[2])
        words = pathlib.Path("/proc/%d/cmdline" % pid).read_bytes()
        state = pathlib.Path("/proc/%d/stat" % pid).read_text().rpartition(")")[2].split()[0]
    except (OSError, ValueError):
        return 0
    return pid if ("--user-data-dir=%s" % data_dir()).encode() in words and state != "Z" else 0


def hyprland(question):
    """Its answer, '' when it gives none; None when this is not Hyprland."""
    sign, folder = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"), os.environ.get("XDG_RUNTIME_DIR")
    if not sign or not folder:
        return None
    try:
        with socket.socket(socket.AF_UNIX) as s:
            s.settimeout(2)
            s.connect("%s/hypr/%s/.socket.sock" % (folder, sign))
            s.sendall(question.encode())
            return b"".join(iter(lambda: s.recv(65536), b"")).decode("utf-8", "replace")
    except OSError:
        return ""


def lets_in(ranges, port):
    return any(int(low) <= port <= int(high or low) for low, _, high in (r.partition("-") for r in ranges))


def wall():
    """What may keep the other computer out: "home" (Muda's firewall, and this is no home network), "shut" (Muda's firewall),
    the name of a foreign firewall, or ''. A foreign one is not asked whether it lets us in: it wants a password for that."""
    for unit in ("firewalld", "ufw"):
        if subprocess.run(["systemctl", "is-active", "--quiet", unit], timeout=8).returncode == 0:
            return unit
    try:
        said = json.loads(WALL.read_text(encoding="utf-8"))
        state = said["state"]
        if not state["firewall"]:
            return ""
        shown = subprocess.run(["nmcli", "-t", "-f", "UUID,TYPE", "connection", "show", "--active"], capture_output=True, text=True, timeout=8)
        here = {u for u, _, kind in (line.partition(":") for line in shown.stdout.splitlines()) if kind in ("802-3-ethernet", "802-11-wireless")}
        if not state["home"] or not here & set(said.get("here", state["trusted"])):
            return "home"
        return "" if all(lets_in(state[k], port) for k, port in PORTS.items()) else "shut"
    except (OSError, ValueError, KeyError, TypeError):
        return ""


def given():
    """Whether a copy of its helper with that right lies there, also one from an older build."""
    return (SCOPED / str(os.getuid()) / HELPER).exists()


def helper_group():
    """The group of the helper alone (Fix in TwinDesk, inputAccess in its linux/system.js), or None. The account is not in it."""
    copy = SCOPED / str(os.getuid()) / HELPER
    try:
        group, found = grp.getgrnam("input").gr_gid, copy.stat()
        ours = stat.S_ISREG(found.st_mode) and found.st_mode & stat.S_ISGID and found.st_gid == group and found.st_uid in (0, os.getuid())
        same = ours and filecmp.cmp(copy, app_dir().resolve() / "resources/app/linux-helper/bin" / HELPER, shallow=False)
    except (KeyError, OSError):
        return None
    return group if same else None


def hands():
    """The keyboards and mice of this computer. A gamepad, which every account may read, says nothing about them."""
    try:
        text = pathlib.Path("/proc/bus/input/devices").read_text()
    except OSError:
        text = ""
    handlers = [line.split("=", 1)[1].split() for line in text.splitlines() if line.startswith("H: Handlers=")]
    named = {word for words in handlers if any(re.fullmatch(r"kbd|mouse\d+", w) for w in words) for word in words}
    events = list(pathlib.Path("/dev/input").glob("event*"))
    return [e for e in events if e.name in named] or events


def input_problem():
    """Why it could not move the pointer here, or ''. Its helper reads and makes input devices."""
    group = helper_group()

    def may(path, mode, bit):
        try:
            return os.access(path, mode) or (group is not None and path.stat().st_gid == group and bool(path.stat().st_mode & bit))
        except OSError:
            return False

    if not may(pathlib.Path("/dev/uinput"), os.W_OK, stat.S_IWGRP):
        return "TwinDesk may not move the pointer yet"
    if not all(may(e, os.R_OK, stat.S_IRGRP) for e in hands()):
        return "TwinDesk may not read the mouse and keyboard yet"
    return ""


def command():
    program = app_dir() / "twindesk"
    if not program.is_file():
        raise Problem("TwinDesk is not built yet: run muda twindesk build")
    # Chromium fetches spelling dictionaries from there at every start, unasked. The last one: when its GPU process
    # dies twice, as when it is stopped, it does not start itself again as an X11 program, which knows no monitors here
    return [str(program.resolve()), "--host-rules=MAP *.gvt1.com ~NOTFOUND", "--user-data-dir=%s" % data_dir(),
            "--twindesk-gpu-fallback", "--disable-background-networking", "--disable-component-update",
            "--disable-domain-reliability", "--no-pings", "--renderer-process-limit=2"]


def transient(unit, options, todo):
    keep = ("WAYLAND_DISPLAY", "DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE", "XDG_CURRENT_DESKTOP", "XDG_SESSION_TYPE",
            "XDG_RUNTIME_DIR", "XDG_STATE_HOME", "MUDA_STATE_DIR", "MUDA_TWINDESK_DIR", "PATH")
    env = ["--setenv=%s=%s" % (k, os.environ[k]) for k in keep if os.environ.get(k)]
    # Without it TwinDesk takes the session for X11 and gets the monitors and the pointer wrong
    if os.environ.get("WAYLAND_DISPLAY"):
        env.append("--setenv=XDG_SESSION_TYPE=wayland")
    return subprocess.run(["systemd-run", "--user", "--quiet", "--collect", "--unit=" + unit, *options, *env, "--", *ourselves(todo)],
                          capture_output=True, text=True, timeout=8)


def ourselves(todo):
    return [sys.executable, "-I", str(pathlib.Path(__file__).resolve()), todo]


def start():
    done = transient(UNIT, ["--description=Shared desk (TwinDesk)", "--property=Restart=on-failure", "--property=RestartSec=2",
                            "--property=StartLimitIntervalSec=60", "--property=StartLimitBurst=5", "--property=TimeoutStopSec=5",
                            "--property=KillMode=mixed"], "run")
    if done.returncode:
        raise Problem((done.stderr.strip().splitlines() or ["systemd-run failed"])[0])


def with_phone():
    return (read("settings.json", {}).get("remote") or {}).get("allow") is True


def off_in_pairs():
    return [*read("off.json", []), *WITHOUT_SWITCH, *([] if with_phone() else ["remote"])]


def environment():
    """It adds "Send to" entries to file managers and to the login; in its own folder nobody reads them."""
    return {**os.environ, "XDG_DATA_HOME": str(data_dir() / "share"), "MUDA_OFF": " ".join(off_in_pairs())}


def exec_listener():
    folder = data_dir()
    pulse = HERE.parent.parent / "build" / "plugins" / "muda-pulse"
    me = listen.introduction(folder)
    if pulse.is_file() and os.access(pulse, os.X_OK) and me is not None:
        others = {k: e for k, e in listen.paired(folder).items() if e.get("os") not in listen.PHONES}
        addrs = [e["address"] for e in others.values() if listen.is_address(e.get("address"))]
        tcp, udps = listen.ports(folder)
        u1 = udps[0] if udps else listen.UDP
        u2 = udps[1] if len(udps) > 1 else 0
        argv = [str(pulse), "listen", me["id"], json.dumps(me), str(tcp), str(u1), str(u2), ",".join(others), ",".join(addrs), *ourselves("awake")]
        os.execve(str(pulse), argv, {**os.environ, "BLOOD_THREADS": "1"})
    os.execv(sys.executable, [sys.executable, "-I", listen.__file__, str(folder), *ourselves("awake")])


def run():
    until = time.monotonic() + 60
    while hyprland("j/monitors") == "":
        if time.monotonic() > until:
            return 0
        time.sleep(0.25)
    for left in (data_dir() / "local-api.json", idle_before()):
        left.unlink(missing_ok=True)
    if can_rest():
        exec_listener()
    awake()


def can_rest():
    """Not before its first start, which makes the key of this computer, and not with a phone, which comes over Bluetooth."""
    return listen.introduction(data_dir()) is not None and not with_phone()


def awake():
    if not with_phone():
        transient(REST, ["--on-active=%d" % REST_EVERY, "--on-unit-active=%d" % REST_EVERY, "--timer-property=AccuracySec=30"], "rest")
    for ignored in (signal.SIGPIPE, signal.SIGXFSZ):
        signal.signal(ignored, signal.SIG_DFL)
    words = command() + ["--hidden"]
    os.execve(words[0], words, environment())


def in_use(pid):
    """A computer is connected or told to stay away, a window of TwinDesk is open, or a page of ours was open a moment ago."""
    try:
        clients = json.loads(hyprland("j/clients") or "null")
        states = [d.get("state") for d in api("debug/devices") if d.get("id") in listen.paired(data_dir())]
    except (Problem, ValueError):
        return True
    return clients is None or looked_ago() < 60 or any(c["pid"] == pid for c in clients) or any(s not in ONLY_WAITED_FOR for s in states)


def looked_ago():
    try:
        return time.time() - (data_dir() / "looked").stat().st_mtime
    except OSError:
        return float("inf")


def idle_before():
    """There when the last look found nobody. One look may fall into a moment without a network; the second comes REST_EVERY later."""
    return data_dir() / "idle"


def rest():
    pid = own_pid()
    if not pid:
        systemctl("stop", REST + ".timer")
        return
    if in_use(pid) or not can_rest():
        idle_before().unlink(missing_ok=True)
        return
    if not idle_before().exists():
        idle_before().touch()
        return
    if listen.near(data_dir(), listen.GONE_AFTER):
        idle_before().unlink(missing_ok=True)
        return
    with alone():
        if pid == own_pid() and not in_use(pid):
            try:
                end()
            finally:
                start()


def wake():
    """A connection is what the listener gives its place for; to TwinDesk itself it is nothing."""
    try:
        socket.create_connection(("127.0.0.1", listen.ports(data_dir())[0]), timeout=1).close()
    except OSError:
        pass


def api(path, body=None):
    import urllib.error
    import urllib.request

    door = read("local-api.json", {})
    if not door:
        raise Asleep("TwinDesk is not running")
    request = urllib.request.Request(
        "http://127.0.0.1:%d/v1/%s" % (int(door["port"]), path), None if body is None else json.dumps(body).encode(),
        {"Authorization": "Bearer " + door["key"], "Content-Type": "application/json"})
    # Never through a proxy: this is a door on this computer
    try:
        with urllib.request.build_opener(urllib.request.ProxyHandler({})).open(request, timeout=3) as answer:
            return json.load(answer)
    except urllib.error.HTTPError as e:
        raise Problem("TwinDesk refused: %s" % e.read(200).decode("utf-8", "replace")) from e
    except (OSError, ValueError) as e:
        raise Problem("TwinDesk does not answer") from e


# --- commands ---


def payload():
    try:
        value = json.loads(sys.stdin.read() or "{}")
    except ValueError as e:
        raise Problem("invalid JSON from the module engine") from e
    if not isinstance(value, dict):
        raise Problem("invalid JSON from the module engine")
    return value


def apply():
    told = payload()
    command()  # built?
    settings, multi, off = wanted(told.get("settings") or {}, look_of(told))
    session = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", "")
    # What decides whether it has to start again. Colours alone never interrupt mouse and keyboard
    key = json.dumps([str(app_dir().resolve()), stamp(), session, {k: v for k, v in settings.items() if k != "ui"}, multi], sort_keys=True)
    if running() and read("muda.json", {}).get("applied") == key:
        return
    stop()
    old, was_off = read("settings.json", {}), read("off.json", []) if read("muda.json", {}).get("finer") else list(PAIRED.values())
    for switch, (section, flags) in FLAGS.items():
        if PAIRED[switch] not in off and PAIRED[switch] not in was_off and section in old:
            settings[section] = {k: v for k, v in settings[section].items() if k not in flags}
    if not (old.get("ui") or {}).get("language"):
        settings["ui"]["language"] = "en"
    came_on = {name: {"out": True, "in": True} for name in was_off if name not in off}
    settings["pairSync"] = {device: came_on for device in old.get("pairSync") or {}}
    write("settings.json", merge(old, settings))
    write("multi.json", merge(read("multi.json", {}), multi))
    write("off.json", off)
    start()
    write("muda.json", {"applied": key, "finer": True})


def stamp():
    """Which build it is: another patch gives another program in the same folder."""
    try:
        return (app_dir() / "muda-stamp").read_text(encoding="utf-8").strip()
    except OSError:
        return ""


def undo():
    stop()


def check():
    payload()
    command()
    if not running():
        raise Problem("TwinDesk is not running")


def devices():
    """Paired devices: from its files, so they show while it is off too."""
    return {known: {"id": known, "name": str(e.get("macName") or e.get("name") or known[:8]), "phone": e.get("os") in listen.PHONES,
                    "connected": False} for known, e in listen.paired(data_dir()).items()}


def size_text(screen):
    """Its pixels. Halved and doubled: the size in points was rounded. Without a scale nobody told it, so nothing is said."""
    scale = screen.get("scale")
    return "%d × %d" % tuple(2 * round(screen[k] * scale / 2) for k in ("w", "h")) if scale else ""


def computers(told, names, me, connected):
    """The map of TwinDesk as our pages draw it: every computer with its screens."""
    out = []
    for known, at in told["world"].items():
        screens = [{**{k: m[k] for k in ("x", "y", "w", "h")}, "mm": m.get("mm"), "size": size_text(m)}
                   for m in told["monitors"] if m["dev"] == known]
        out.append({"id": known, "name": names.get(known) or known[:8], "me": known == me, "connected": known == me or known in connected,
                    "x": at["x"], "y": at["y"], "screens": screens})
    return sorted(out, key=lambda c: (not c["me"], c["name"], c["id"]))


def status():
    found, own = devices(), read("device.json", {})
    me = own.get("id", "")
    out = {"built": (app_dir() / "twindesk").is_file(), "running": running(), "problem": "", "access": True, "given": given(), "wall": "", "old": False,
           "devices": [], "computers": [], "ways": []}
    if out["running"]:
        if looked_ago() > REST_EVERY / 5:
            (data_dir() / "looked").touch()
        if not own_pid():
            wake()
        try:
            told = api("layout").get("map")
            seen = [d for d in api("debug/devices") if isinstance(d.get("id"), str)]
            connected = {d["id"] for d in seen if d.get("state") == "connected"}
            for known in connected & found.keys():
                found[known]["connected"] = True
            names = {**{d["id"]: d.get("name") for d in seen}, **{k: d["name"] for k, d in found.items()}, me: own.get("name") or socket.gethostname()}
            if told:
                out["computers"], out["ways"] = computers(told, names, me, connected), told["ways"]
            out["old"] = not told
        except Asleep:
            pass
        except Problem as e:
            out["problem"] = str(e)
        closed = input_problem()
        out["problem"], out["access"] = closed or out["problem"], not closed
        if not any(d["connected"] for d in found.values()):
            out["wall"] = wall()
    out["devices"] = sorted(found.values(), key=lambda d: d["name"])
    return out


def move(device, x, y):
    try:
        to = {"id": device, "x": int(x), "y": int(y), "snap": 0}
    except ValueError as e:
        raise Problem("a place is two whole numbers") from e
    api("layout", {"move": to})


def remove(device):
    if device not in devices():
        raise Problem("unknown device")
    api("layout", {"forget": device})


def window():
    if not running():
        raise Problem("switch the shared desk on first")
    if not own_pid():
        wake()
        until = time.monotonic() + 20
        while not read("local-api.json", {}) and time.monotonic() < until:
            time.sleep(0.1)
    # A second start only tells the first one to show its window. Without a first one it would itself be the
    # program, outside our unit, and "off" would not stop it: the unit may still wait or start again
    api("layout")
    subprocess.Popen(command(), env=environment(), stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                     start_new_session=True)


def own_call(function):
    """One of the functions in linux/system.js of TwinDesk, by its own program: it asks for the password."""
    system = app_dir().resolve() / "resources/app/linux/system.js"
    call = "require(process.argv[1])[process.argv[2]]().catch((e) => { console.error(e.message); process.exit(1); })"
    done = subprocess.run([command()[0], "-e", call, str(system), function], env={**environment(), "ELECTRON_RUN_AS_NODE": "1"},
                          stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=150)
    if done.returncode:
        raise Problem((done.stderr.strip().splitlines() or ["TwinDesk could not change the access"])[-1])


def access():
    """The Fix of TwinDesk itself, which its own window hides once `setup` is done."""
    if not running():
        raise Problem("switch the shared desk on first")
    own_call("fixInput")
    stop()
    start()


def no_access():
    was_on = running()
    stop()
    try:
        own_call("removeInput")
    finally:
        if was_on:
            start()


def forget():
    stop()
    try:
        if given():
            own_call("removeInput")
    finally:
        if data_dir().exists():
            shutil.rmtree(data_dir())  # keys are in there: an error must be seen


def main(args):
    todo = args[0] if args else ""
    try:
        if todo in ("apply", "undo", "check") and len(args) == 1:
            {"apply": apply, "undo": undo, "check": check}[todo]()
        elif todo in ("run", "awake", "rest") and len(args) == 1:
            return {"run": run, "awake": awake, "rest": rest}[todo]()
        elif todo == "status" and len(args) == 1:
            print(json.dumps(status()))
        elif todo == "move" and len(args) == 4:
            move(*args[1:])
            print(json.dumps({"ok": True, **status()}))
        elif todo == "remove" and len(args) == 2:
            remove(args[1])
            print('{"ok": true}')
        elif todo in ("window", "access", "noaccess", "forget") and len(args) == 1:
            {"window": window, "access": access, "noaccess": no_access, "forget": forget}[todo]()
            print('{"ok": true}')
        else:
            print(__doc__.strip(), file=sys.stderr)
            return 2
    except (Problem, OSError, subprocess.TimeoutExpired) as e:
        if todo in ("move", "remove", "window", "access", "noaccess", "forget"):
            print(json.dumps({"ok": False, "error": str(e)}))
        print(e, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
