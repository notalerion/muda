#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""TwinDesk as a provider of the shared desk (docs/MODULES.md).

  twindesk.py apply|undo|check      module hooks; the engine's JSON on the standard input
  twindesk.py status                what the settings page shows, as JSON
  twindesk.py place ID SIDE         put a paired device left, right, above or below this computer
  twindesk.py window                open TwinDesk's own window: pairing, phones, looking for updates
  twindesk.py run                   what the service runs: waits for the compositor, then starts it
  twindesk.py forget                delete its data: pairings, keys, settings

The program is built by `build` next to this file and runs as a transient unit of the user's
systemd, so no file of ours is left in the user's configuration. All its data is in one folder.
"""

import json
import os
import pathlib
import re
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request

HERE = pathlib.Path(__file__).resolve().parent
UNIT = "muda-twindesk.service"
SWITCHES = {"pointer": True, "clipboard": True, "files": False, "phone": False}
SIDES = {"left": (-1, 0), "right": (1, 0), "top": (0, -1), "bottom": (0, 1)}
# Switch -> what TwinDesk calls it in its pairs. Off here stays off, whatever a paired computer says
# (patches/off-is-off.patch)
PAIRED = {"pointer": "cursor", "clipboard": "clipboard", "files": "files"}
PHONES = ("android", "ios")
# Pages of TwinDesk that belong to what we use; every other module of it is off and not loaded
KEEP = {"cursor", "keyboard", "clipboard", "files", "multi"}
ALL = ("home explore share receive apps cursor keyboard remote activity clipboard notifications files edgeflick "
       "fileshelf mount audio camera controller rezume terminal calls messages media pfiles papps mirror deck drop "
       "debug web airplay iossign multi fullkvm phoneunlock").split()


class Problem(Exception):
    pass


def app_dir():
    return pathlib.Path(os.environ.get("MUDA_TWINDESK_DIR") or HERE.parent.parent / "build" / "twindesk" / "current")


def data_dir():
    state = os.environ.get("MUDA_STATE_DIR")
    if not state:
        state = pathlib.Path(os.environ.get("XDG_STATE_HOME") or pathlib.Path.home() / ".local" / "state") / "muda"
    return pathlib.Path(state) / "twindesk"


def read(name, default):
    try:
        value = json.loads((data_dir() / name).read_text(encoding="utf-8"))
        return value if isinstance(value, type(default)) else default
    except (OSError, ValueError):
        return default


def write(name, value):
    folder = data_dir()
    folder.mkdir(parents=True, exist_ok=True, mode=0o700)
    fd, tmp = tempfile.mkstemp(dir=folder, prefix=f".{name}.")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write(json.dumps(value, indent=2))
        os.chmod(tmp, 0o600)
        os.replace(tmp, folder / name)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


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
        "modules": {"off": [m for m in ALL if m not in KEEP and not (phone and m == "mirror")], "was": []},
        "terminal": {"enabled": False, "allowMac": False},
        "remote": {"allow": phone},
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


def stop():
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


def compositor_answers():
    """True or False; None when this is not Hyprland, which has no such question."""
    sign, folder = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"), os.environ.get("XDG_RUNTIME_DIR")
    if not sign or not folder:
        return None
    try:
        with socket.socket(socket.AF_UNIX) as s:
            s.settimeout(2)
            s.connect("%s/hypr/%s/.socket.sock" % (folder, sign))
            s.sendall(b"j/monitors")
            return s.recv(1) == b"["
    except OSError:
        return False


def input_problem():
    """Why it could not move the pointer here, or ''. It reads and makes input devices itself."""
    if not os.access("/dev/uinput", os.W_OK):
        return "TwinDesk has no access to /dev/uinput; open its window: Setup, Input access"
    events = [e for e in pathlib.Path("/dev/input").glob("event*")]
    if events and not any(os.access(e, os.R_OK) for e in events):
        return "TwinDesk may not read the mouse and keyboard; open its window: Setup, Input access"
    return ""


def command():
    program = app_dir() / "twindesk"
    if not program.is_file():
        raise Problem("TwinDesk is not built yet: run muda twindesk build")
    # Chromium fetches spelling dictionaries from there at every start, unasked. The last one: when its GPU process
    # dies twice, as when it is stopped, it does not start itself again as an X11 program, which knows no monitors here
    return [str(program.resolve()), "--host-rules=MAP *.gvt1.com ~NOTFOUND", "--user-data-dir=%s" % data_dir(),
            "--twindesk-gpu-fallback"]


def start():
    keep = ("WAYLAND_DISPLAY", "DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE", "XDG_CURRENT_DESKTOP", "XDG_SESSION_TYPE",
            "XDG_RUNTIME_DIR", "XDG_STATE_HOME", "MUDA_STATE_DIR", "MUDA_TWINDESK_DIR", "PATH")
    env = ["--setenv=%s=%s" % (k, os.environ[k]) for k in keep if os.environ.get(k)]
    # Without it TwinDesk takes the session for X11 and gets the monitors and the pointer wrong
    if os.environ.get("WAYLAND_DISPLAY"):
        env.append("--setenv=XDG_SESSION_TYPE=wayland")
    done = subprocess.run(
        ["systemd-run", "--user", "--quiet", "--collect", "--unit=" + UNIT, "--description=Shared desk (TwinDesk)",
         "--property=Restart=on-failure", "--property=RestartSec=2", "--property=StartLimitIntervalSec=60",
         "--property=StartLimitBurst=5", "--property=TimeoutStopSec=5", "--property=KillMode=mixed", *env,
         "--", sys.executable, "-I", str(pathlib.Path(__file__).resolve()), "run"],
        capture_output=True, text=True, timeout=8)
    if done.returncode:
        raise Problem((done.stderr.strip().splitlines() or ["systemd-run failed"])[0])


def environment():
    """It adds "Send to" entries to file managers and to the login; in its own folder nobody reads them."""
    return {**os.environ, "XDG_DATA_HOME": str(data_dir() / "share"), "MUDA_OFF": " ".join(read("off.json", []))}


def run():
    until = time.monotonic() + 60
    while compositor_answers() is False:
        if time.monotonic() > until:
            raise Problem("the compositor does not answer")
        time.sleep(0.25)
    program = subprocess.Popen(command() + ["--hidden"], env=environment())
    # Only we are told to stop (KillMode); it then ends its own processes in order
    signal.signal(signal.SIGTERM, lambda *_: program.terminate())
    code = program.wait()
    # The compositor went first: the next session starts it again
    return 0 if compositor_answers() is False else code


def api(path, body=None):
    door = read("local-api.json", {})
    if not door:
        raise Problem("TwinDesk is not running")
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
    key = json.dumps([str(app_dir().resolve()), session, {k: v for k, v in settings.items() if k != "ui"}, multi], sort_keys=True)
    if running() and read("muda.json", {}).get("applied") == key:
        return
    stop()
    write("settings.json", merge(read("settings.json", {}), settings))
    write("multi.json", merge(read("multi.json", {}), multi))
    write("off.json", off)
    start()
    write("muda.json", {"applied": key})


def undo():
    stop()


def check():
    payload()
    command()
    if not running():
        raise Problem("TwinDesk is not running")


def devices():
    """Paired devices: from its files, so they show while it is off too."""
    found = {}
    for entry in read("pairings.json", []) + read("paired-mesh.json", []):
        if isinstance(entry, dict):
            known = entry.get("macId") or entry.get("id")
            if isinstance(known, str) and known:
                found[known] = {"id": known, "name": str(entry.get("macName") or entry.get("name") or known[:8]),
                                "phone": entry.get("os") in PHONES, "connected": False, "side": ""}
    return found


def side_of(me, other):
    dx, dy = other["x"] - me["x"], other["y"] - me["y"]
    if abs(dx) >= abs(dy):
        return "left" if dx < 0 else "right"
    return "top" if dy < 0 else "bottom"


def status():
    found, me = devices(), read("device.json", {}).get("id", "")
    out = {"built": (app_dir() / "twindesk").is_file(), "running": running(), "problem": "", "devices": []}
    cells = []
    if out["running"]:
        try:
            cells = api("layout").get("cells", [])
            for d in api("debug/devices"):
                if d.get("id") in found:
                    found[d["id"]]["connected"] = d.get("state") == "connected"
        except Problem as e:
            out["problem"] = str(e)
        out["problem"] = input_problem() or out["problem"]
    else:
        kept = (read("multi.json", {}).get("layout") or {}).get("cells") or {}
        cells = [{"id": k, **v} for k, v in kept.items() if isinstance(v, dict)]
    at = {c["id"]: c for c in cells}
    for d in found.values():
        if me in at and d["id"] in at:
            d["side"] = side_of(at[me], at[d["id"]])
    out["devices"] = sorted(found.values(), key=lambda d: d["name"])
    return out


def place(device, side):
    if side not in SIDES:
        raise Problem("the side is left, right, top or bottom")
    me = read("device.json", {}).get("id", "")
    at = {c["id"]: (c["x"], c["y"]) for c in api("layout")["cells"]}
    if device not in at or me not in at or device == me:
        raise Problem("unknown device")
    to = (at[me][0] + SIDES[side][0], at[me][1] + SIDES[side][1])
    other = next((k for k, v in at.items() if v == to), None)
    if other:
        at[other] = at[device]
    at[device] = to
    api("layout", {"cells": [{"id": k, "x": x, "y": y} for k, (x, y) in at.items()]})


def window():
    if not running():
        raise Problem("switch the shared desk on first")
    # A second start only tells the first one to show its window. Without a first one it would itself be the
    # program, outside our unit, and "off" would not stop it: the unit may still wait or start again
    api("layout")
    subprocess.Popen(command(), env=environment(), stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                     start_new_session=True)


def forget():
    stop()
    if data_dir().exists():
        shutil.rmtree(data_dir())  # keys are in there: an error must be seen


def main(args):
    todo = args[0] if args else ""
    try:
        if todo in ("apply", "undo", "check") and len(args) == 1:
            {"apply": apply, "undo": undo, "check": check}[todo]()
        elif todo == "run" and len(args) == 1:
            return run()
        elif todo == "status" and len(args) == 1:
            print(json.dumps(status()))
        elif todo == "place" and len(args) == 3:
            place(*args[1:])
            print('{"ok": true}')
        elif todo in ("window", "forget") and len(args) == 1:
            {"window": window, "forget": forget}[todo]()
            print('{"ok": true}')
        else:
            print(__doc__.strip(), file=sys.stderr)
            return 2
    except (Problem, OSError, subprocess.TimeoutExpired) as e:
        if todo in ("place", "window", "forget"):
            print(json.dumps({"ok": False, "error": str(e)}))
        print(e, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
