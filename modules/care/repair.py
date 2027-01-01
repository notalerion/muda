#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Something is wrong: looks for the cause step by step and repairs what is safe.

  repair.py look AREA         a line for each step as it is known: { id, state, detail, fix }, then { ok, done }
                              act instead of fix: a press that repairs nothing (care.qml, press)
  repair.py fix AREA ID...    repairs these, a line each: { did, ok, detail }, then { ok, done }

AREA: sound network bluetooth printer screen updates slow
state: good, bad, or note (worth knowing, not the cause). fix: "" when only the user can do it.
Steps stop where the rest makes no sense: without a network card nobody asks for an address.

Safe means: switch on, start again, unmute, reconnect. Nothing is installed, deleted or set up here. The one exception is
the lock that a stopped pacman leaves behind, and only while no program holds it and no pacman runs.
Rights are asked for by polkit, one question each.
"""

import glob
import json
import os
import re
import shutil
import socket
import sys
import time
import urllib.parse
from pathlib import Path

import drops
import heat
import line
import start

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import hooks
from metered import metered

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "disk-management"))
try:
    import disks
except ImportError:
    disks = None

LOCK = "/var/lib/pacman/db.lck"
SOUND = ("pipewire.service", "pipewire-pulse.service", "wireplumber.service")


def run(*args, wait=8):
    return hooks.ran(*args, within=wait)


def out(*args, **more):
    return run(*args, **more)[1]


def data(*args):
    try:
        return json.loads(out(*args))
    except ValueError:
        return []


def number(path, other=None):
    try:
        return int(Path(path).read_text())
    except (OSError, ValueError):
        return other


def say(**what):
    print(json.dumps(what), flush=True)


def step(name, good, detail="", fix="", note=False):
    """good None: could not be read, so nothing is said."""
    if good is not None:
        say(id=name, state="good" if good else "note" if note else "bad", detail=str(detail), fix="" if good else fix)
    return good


def active(unit, user=False):
    return out("systemctl", *(["--user"] if user else []), "is-active", unit) == "active"


def exists(unit, user=False):
    return bool(out("systemctl", *(["--user"] if user else []), "list-unit-files", "--no-legend", unit))


def blocked(kind):
    """(by software, by a hardware switch)"""
    soft = hard = False
    for folder in glob.glob("/sys/class/rfkill/*"):
        try:
            if Path(folder, "type").read_text().strip() == kind:
                soft |= Path(folder, "soft").read_text().strip() == "1"
                hard |= Path(folder, "hard").read_text().strip() == "1"
        except OSError:
            pass
    return soft, hard


def reach(host, port, wait=3):
    try:
        with socket.create_connection((host, port), wait):
            return True
    except OSError:
        return False


# --- Sound ---

def loud(entry):
    return max((v["value"] for v in entry.get("volume", {}).values()), default=65536) / 65536


def plugged(sink):
    """False only when the device itself says that nothing is in its socket."""
    ports = {p["name"]: p.get("availability", "") for p in sink.get("ports") or []}
    return ports.get(sink.get("active_port")) != "not available"


def real(sinks):
    return [s for s in sinks if s["name"] != "auto_null" and s.get("properties", {}).get("node.virtual") != "true"]


def elsewhere(streams, sinks, chosen):
    """["Program: output"] of those that play now and not on the chosen one; our own filters stand before an output."""
    outputs = {s["index"]: s for s in sinks}
    names = {s["name"]: s.get("description", s["name"]) for s in sinks}
    found = set()
    for i in streams:
        output = re.sub(r"^muda-(eq|both)\.", "", outputs.get(i["sink"], {}).get("name", ""))
        ours = i["properties"].get("node.name", "").startswith("muda-")
        if output in names and output != chosen and not i.get("corked") and not ours:
            found.add(f"{i['properties'].get('application.name', '?')}: {names[output]}")
    return sorted(found)


def look_unheard(sinks):
    """What keeps a sound that plays from being heard: the same as shell/profiles/services/unheard.qml"""
    chosen = out("pactl", "get-default-sink")
    now = next((s for s in sinks if s["name"] == chosen), None)
    other = next((s for s in real(sinks) if s["name"] != chosen and plugged(s) and s.get("ports")), None)
    streams = data("pactl", "-f", "json", "list", "sink-inputs")
    silent = [i for i in streams if i["mute"] or loud(i) < 0.01]
    step("programs", not silent, ", ".join(sorted({i["properties"].get("application.name", "?") for i in silent})), "programs")
    if now:
        name = now.get("description", chosen)
        step("muted", not now["mute"], name, "muted")
        step("quiet", loud(now) >= 0.05, f"{round(loud(now) * 100)} %", "quiet")
        away = elsewhere(streams, sinks, chosen)
        step("elsewhere", not away, ", ".join(away), note=True)
        step("plugged", plugged(now), other["description"] if other and not plugged(now) else name, "plugged" if other else "")
    else:
        step("plugged", False, other["description"] if other else "", "plugged" if other else "")


def look_sound():
    cards = Path("/proc/asound/cards")
    if not step("card", "no soundcards" not in cards.read_text() if cards.exists() else False):
        return
    here = [u for u in SOUND if exists(u, True)]
    stopped = [u.removesuffix(".service") for u in here if not active(u, True)]
    able = shutil.which("pactl")
    # pactl would start a server that stands still, through its socket
    sinks = data("pactl", "-f", "json", "list", "sinks") if able and not {"pipewire", "pipewire-pulse"} & set(stopped) else []
    if real(sinks):
        look_unheard(sinks)
    if here and not step("server", not stopped, ", ".join(stopped), "server"):
        return
    if not able:
        step("tool", False, "libpulse", note=True)
        return
    if not step("output", bool(real(sinks)), "", "server"):
        return
    source = next((s for s in data("pactl", "-f", "json", "list", "sources") if s["name"] == out("pactl", "get-default-source")), None)
    if source and not source["name"].endswith(".monitor"):
        step("microphone", not source["mute"], source.get("description", ""), "microphone", note=True)


def fix_sound(what):
    if what == "server":
        units = [u for u in SOUND if exists(u, True)]
        if not units:
            return 1, "", ""
        done = run("systemctl", "--user", "restart", *units, wait=20)
        time.sleep(2)
        return done
    if what == "plugged":
        chosen = out("pactl", "get-default-sink")
        for s in real(data("pactl", "-f", "json", "list", "sinks")):
            if s["name"] != chosen and plugged(s) and s.get("ports"):
                return *run("pactl", "set-default-sink", s["name"])[:2], s.get("description", "")
        return 1, "", ""
    if what == "programs":
        for i in data("pactl", "-f", "json", "list", "sink-inputs"):
            if i["mute"]:
                run("pactl", "set-sink-input-mute", str(i["index"]), "0")
            if loud(i) < 0.01:
                run("pactl", "set-sink-input-volume", str(i["index"]), "100%")
        return 0, "", ""
    return run(*{"muted": ("pactl", "set-sink-mute", "@DEFAULT_SINK@", "0"),
                 "quiet": ("pactl", "set-sink-volume", "@DEFAULT_SINK@", "40%"),
                 "microphone": ("pactl", "set-source-mute", "@DEFAULT_SOURCE@", "0")}[what])


# --- Network ---

def cards():
    """[(device, kind, state, connection)] that lead outside."""
    rows = [re.split(r"(?<!\\):", line) for line in out("nmcli", "-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device").splitlines()]
    return [r for r in rows if len(r) == 4 and r[1] in ("wifi", "ethernet", "gsm")]


def finds_names():
    done = run("getent", "ahosts", "archlinux.org", wait=6)
    return done[0] == 0


def look_network():
    if not shutil.which("nmcli"):
        step("tool", False, "networkmanager", note=True)
        return
    if not step("service", active("NetworkManager.service"), "", "service"):
        return
    found = cards()
    if not step("card", bool(found)):
        return
    if not step("switched", out("nmcli", "networking") == "enabled", "", "switched"):
        return
    soft, hard = blocked("wlan")
    online = [c for c in found if c[2].startswith("connected")]
    if any(c[1] == "wifi" for c in found) and not online:
        if not step("switch", not hard):
            return
        if not step("wifi", out("nmcli", "radio", "wifi") == "enabled" and not soft, "", "wifi"):
            return
    # A known network that only needs to be taken again, or the user has to choose one
    if not step("connected", bool(online), ", ".join(c[3] for c in online), "connected" if any(c[2] == "disconnected" for c in found) else ""):
        return
    look_drops(online)
    route = re.search(r"default via (\S+) dev (\S+)", out("ip", "route")) or re.search(r"default via (\S+) dev (\S+)", out("ip", "-6", "route"))
    if not step("address", route is not None, "", "again"):
        return
    state = out("nmcli", "networking", "connectivity", "check")
    if state == "portal":
        step("portal", False)
        return
    far = state == "full" or reach("9.9.9.9", 443) or reach("1.1.1.1", 443)
    if not far:
        near = run("ping", "-c", "2", "-W", "2", "-I", route[2], route[1])[0] == 0
        step("router", near, route[1], "again")
        step("internet", False)
        return
    step("internet", True)
    step("names", finds_names(), "", "names")
    clock = out("timedatectl", "show", "-p", "NTPSynchronized", "--value")
    if clock:
        step("clock", clock == "yes" or out("timedatectl", "show", "-p", "NTP", "--value") == "yes", "", "clock", note=True)
    look_speed(online)


def wifi_in_use(found):
    return next((c[0] for c in found if c[1] == "wifi" and c[2].startswith("connected")), "")


def look_drops(online):
    device = wifi_in_use(online)
    uuid = line.profile(out, device) if device else ""
    if uuid:
        say(**drops.seen(out, device, uuid, next((n["signal"] for n in line.networks(out, device) if n["active"]), None)))


def look_speed(online):
    for device, kind, _state, _name in online:
        router = re.search(r"default via (\S+)", out("ip", "route", "show", "default", "dev", device) or out("ip", "-6", "route", "show", "default", "dev", device))
        if router:
            for told in line.seen(out, device, kind, router[1], metered()):
                say(**told)
            return


def fix_network(what):
    if what == "band":
        return line.join_faster(run, out, wifi_in_use(cards()))
    if what == "awake":
        uuid = line.profile(out, wifi_in_use(cards()))
        return drops.keep_awake(run, out, uuid) if uuid else (1, "", "")
    if what == "measure" and metered():
        return 1, "", "counts"
    if what in ("measure", "measure-anyway"):
        return line.measure()
    if what == "service":
        done = run("systemctl", "restart", "NetworkManager.service", wait=60)
        time.sleep(4)
        return done
    if what == "switched":
        return run("nmcli", "networking", "on")
    if what == "wifi":
        run("rfkill", "unblock", "wlan")
        done = run("nmcli", "radio", "wifi", "on")
        time.sleep(5)
        return done
    if what in ("connected", "again"):
        done = 1, "", ""
        for device, _kind, state, _name in cards():
            if state == "disconnected" or what == "again" and state.startswith("connected"):
                tried = run("nmcli", "--wait", "25", "device", "connect", device, wait=30)
                done = tried if tried[0] == 0 or done[0] else done
        return done
    if what == "names":
        run("resolvectl", "flush-caches")
        if active("systemd-resolved.service") and not finds_names():
            run("systemctl", "restart", "systemd-resolved.service", wait=60)
        return (0, "", "") if finds_names() else fix_network("again")
    return run("timedatectl", "set-ntp", "true", wait=60)


# --- Bluetooth ---

def known_devices():
    rows = [line.split(" ", 2) for line in out("bluetoothctl", "devices", "Paired").splitlines()]
    return [(r[1], r[2]) for r in rows if len(r) == 3 and r[0] == "Device"]


def look_bluetooth():
    if not step("card", bool(glob.glob("/sys/class/bluetooth/hci*")) or any(blocked("bluetooth"))):
        return
    if not shutil.which("bluetoothctl"):
        step("tool", False, "bluez-utils", note=True)
        return
    soft, hard = blocked("bluetooth")
    if not step("switch", not hard):
        return
    if not step("service", active("bluetooth.service"), "", "service"):
        return
    if not step("power", not soft and "Powered: yes" in out("bluetoothctl", "show"), "", "power"):
        return
    paired = known_devices()
    if not step("paired", bool(paired)):
        return
    linked = [name for mac, name in paired if "Connected: yes" in out("bluetoothctl", "info", mac)]
    step("connected", bool(linked), ", ".join(linked or [n for _m, n in paired]), "connected")


def fix_bluetooth(what):
    if what == "service":
        done = run("systemctl", "start", "bluetooth.service", wait=60)
        time.sleep(2)
        return done
    if what == "power":
        run("rfkill", "unblock", "bluetooth")
        time.sleep(1)
        return run("bluetoothctl", "power", "on")
    names = [name for mac, name in known_devices()[:6] if run("bluetoothctl", "--timeout", "8", "connect", mac, wait=12)[0] == 0]
    return (0, "", ", ".join(names)) if names else (1, "", "")


# --- Printer ---

def queues():
    """{ name: (paused, address) }"""
    found = {}
    for line in out("lpstat", "-v").splitlines():
        if m := re.match(r"device for (.+?): (.+)", line):
            found[m[1]] = [False, m[2]]
    for line in out("lpstat", "-p").splitlines():
        if (m := re.match(r"printer (\S+) disabled", line)) and m[1] in found:
            found[m[1]][0] = True
    return found


def look_printer():
    if not shutil.which("lpstat"):
        step("tool", False, "cups", note=True)
        return
    if not step("service", active("cups.socket") or active("cups.service") or "is running" in out("lpstat", "-r"), "", "service"):
        return
    found = queues()
    if not step("printer", bool(found)):
        return
    paused = [n for n, q in found.items() if q[0]]
    step("paused", not paused, ", ".join(paused), "paused")
    refuses = re.findall(r"^(\S+) not accepting", out("lpstat", "-a"), re.M)
    step("refuses", not refuses, ", ".join(refuses), "refuses")
    away = []
    for name, (_paused, address) in found.items():
        url = urllib.parse.urlsplit(address)
        if url.scheme in ("ipp", "ipps", "http", "https", "socket", "lpd") and url.hostname:
            if not reach(url.hostname, url.port or {"socket": 9100, "lpd": 515, "https": 443, "http": 80}.get(url.scheme, 631)):
                away.append(name)
        elif url.scheme == "usb" and shutil.which("lsusb") and "07" not in "".join(
                Path(p).read_text() for p in glob.glob("/sys/bus/usb/devices/*/bInterfaceClass")):
            away.append(name)
    step("away", not away, ", ".join(away))
    jobs = out("lpstat", "-o").splitlines()
    step("jobs", not jobs, len(jobs), note=True)


def fix_printer(what):
    if what == "service":
        return run("systemctl", "start", "cups.socket", "cups.service", wait=60)
    if what == "paused":
        names = [n for n, q in queues().items() if q[0]]
        if not names:
            return 0, "", ""
        # cupsenable for members of the group, pkexec for everybody else
        done = run("cupsenable", "--", *names)
        return done if done[0] == 0 else run("pkexec", "/usr/bin/cupsenable", "--", *names, wait=90)
    names = re.findall(r"^(\S+) not accepting", out("lpstat", "-a"), re.M)
    if not names:
        return 0, "", ""
    done = run("cupsaccept", "--", *names)
    return done if done[0] == 0 else run("pkexec", "/usr/bin/cupsaccept", "--", *names, wait=90)


# --- Screen ---

def look_screen():
    used = [m for m in data("hyprctl", "-j", "monitors", "all") if isinstance(m, dict)]
    cables = [re.sub(r"^card\d+-", "", Path(f).parent.name) for f in glob.glob("/sys/class/drm/card*-*/status") if Path(f).read_text().strip() == "connected"]
    if used:
        on = {m["name"] for m in used if not m.get("disabled")}
        missing = [c for c in cables if c not in on]
        step("unused", not missing, ", ".join(missing))
        slow = []
        for m in used:
            same = [float(x.split("@")[1].removesuffix("Hz")) for x in m.get("availableModes", []) if x.startswith(f"{m['width']}x{m['height']}@")]
            if not m.get("disabled") and same and max(same) - m["refreshRate"] > 5:
                slow.append(f"{m['name']}: {round(m['refreshRate'])} → {round(max(same))} Hz")
        step("rate", not slow, ", ".join(slow), note=True)
    lights = [f for f in glob.glob("/sys/class/backlight/*") if number(f"{f}/max_brightness")]
    if lights:
        dark = [f for f in lights if number(f"{f}/brightness", 1) / number(f"{f}/max_brightness") < 0.03]
        step("dark", not dark, "", "dark" if shutil.which("brightnessctl") else "")
    drivers = [d for d in (os.path.basename(os.path.realpath(f)) for f in glob.glob("/sys/class/drm/card*/device/driver")) if d != "faux_driver"]
    step("driver", bool(drivers) and not set(drivers) <= {"simple-framebuffer", "simpledrm"}, ", ".join(sorted(set(drivers))))


def fix_screen(_what):
    return run("brightnessctl", "--class=backlight", "set", "50%")


# --- Updates ---

def lock_is_dead():
    """pacman does not run, and nobody holds the file."""
    if run("pgrep", "-x", "pacman|pamac.*|yay|paru|packagekitd")[0] == 0:
        return False
    return run("fuser", LOCK)[0] != 0 if shutil.which("fuser") else True


def room(path):
    disk = shutil.disk_usage(path)
    return disk.free


def look_updates():
    if not shutil.which("pacman"):
        step("tool", False, "pacman", note=True)
        return
    if os.path.exists(LOCK):
        dead = lock_is_dead()
        step("lock" if dead else "running", False, "", "lock" if dead else "", note=not dead)
    else:
        step("lock", True)
    step("room", room("/") > 5 << 30, f"{room('/') / (1 << 30):.1f} GB")
    boot = next((p for p in ("/boot", "/efi") if os.path.ismount(p)), None)
    if boot:
        try:
            step("boot", room(boot) > 60 << 20, f"{room(boot) >> 20} MB")
        except OSError:
            pass
    servers = []
    try:
        servers = re.findall(r"^\s*Server\s*=\s*(\S+)", Path("/etc/pacman.d/mirrorlist").read_text(), re.M)
    except OSError:
        pass
    if step("mirrors", bool(servers)) and shutil.which("curl"):
        address = servers[0].replace("$repo", "core").replace("$arch", os.uname().machine)
        name = urllib.parse.urlsplit(servers[0]).hostname or ""
        step("mirror", run("curl", "-sfIL", "--max-time", "6", f"{address}/core.db")[0] == 0, name)
    keys = Path("/etc/pacman.d/gnupg/pubring.gpg")
    step("keys", keys.exists() or keys.with_name("pubring.kbx").exists(), "", "keys")
    step("restart", os.path.isdir(f"/usr/lib/modules/{os.uname().release}"), "", note=True)


def fix_updates(what):
    if what == "lock":
        # Looked at again, before the question and after it: an update may have started since
        return run("pkexec", "/usr/bin/sh", "-c", 'pgrep -x pacman >/dev/null || rm -f "$1"', "sh", LOCK, wait=90) if lock_is_dead() else (1, "", "")
    names = [Path(f).stem for f in glob.glob("/usr/share/pacman/keyrings/*.gpg")]
    return run("pkexec", "/usr/bin/pacman-key", "--init", wait=120) if not names else run(
        "pkexec", "/usr/bin/sh", "-c", 'pacman-key --init && pacman-key --populate "$@"', "sh", *names, wait=300)


# --- Slow ---

def ticks():
    found = {}
    for stat in glob.glob("/proc/[0-9]*/stat"):
        try:
            text = Path(stat).read_text()
            rest = text[text.rindex(")") + 2:].split()
            found[int(stat.split("/")[2])] = (text[text.index("(") + 1:text.rindex(")")], int(rest[11]) + int(rest[12]))
        except (OSError, ValueError, IndexError):
            pass
    return found


def memory():
    with open("/proc/meminfo", encoding="ascii") as file:
        return {line.split(":")[0]: int(line.split()[1]) * 1024 for line in file}


def look_slow():
    hot = heat.begin()
    before = ticks()
    time.sleep(2)
    per = os.sysconf("SC_CLK_TCK") * 2
    busy = {}
    for pid, (name, used) in ticks().items():
        if pid in before and pid != os.getpid():
            busy[name] = busy.get(name, 0) + (used - before[pid][1]) / per * 100
    warm = [t for t in (number(f"{z}/temp", 0) // 1000 for z in glob.glob("/sys/class/thermal/thermal_zone*")) if 0 < t < 150]
    mode = out("powerprofilesctl", "get")
    held = heat.held_back(hot)
    if held:
        say(**held)
    name, most = max(busy.items(), key=lambda b: b[1], default=("", 0))
    step("processor", most < 80, f"{name}: {round(most)} %" if name else "", note=most < 80 * (os.cpu_count() or 1) / 2 and most < 150)
    mem = memory()
    low = mem["MemAvailable"] < mem["MemTotal"] * 0.08
    if low:
        sizes = {}
        for f in glob.glob("/proc/[0-9]*/statm"):
            try:
                sizes_name = Path(f).with_name("comm").read_text().strip()
                fields = Path(f).read_text().split()
                sizes[sizes_name] = sizes.get(sizes_name, 0) + (int(fields[1]) - int(fields[2])) * os.sysconf("SC_PAGE_SIZE")
            except (OSError, ValueError, IndexError):
                pass
        top = max(sizes.items(), key=lambda s: s[1], default=("", 0))
        step("memory", False, f"{top[0]}: {top[1] / (1 << 30):.1f} GB")
    else:
        step("memory", True, f"{mem['MemAvailable'] / (1 << 30):.1f} GB")
    step("swap", mem["SwapTotal"] > 0 or mem["MemTotal"] > 30 << 30, note=True)
    disk = shutil.disk_usage(Path.home())
    step("disk", disk.free > min(disk.total * 0.05, 10 << 30), f"{disk.free / (1 << 30):.1f} GB")
    if mode:
        step("saving", mode != "power-saver", "", "saving")
    if warm:
        step("heat", max(warm) < 92, f"{max(warm)} °C")
    health()
    began = start.last()
    if began:
        say(id="start", state="bad" if began["slow"] else "good", detail=f"{began['took']} s", **{key: began[key] for key in ("fix", "took", "before", "part", "who", "name")})
    if exists("fstrim.timer") and any(number(f) == 0 for f in glob.glob("/sys/block/[sn][dv]*/queue/rotational")):
        step("trim", active("fstrim.timer"), "", "trim", note=True)
    failed = [line.split()[0] for line in out("systemctl", "--failed", "--no-legend", "--plain").splitlines() if line]
    failed += [line.split()[0] for line in out("systemctl", "--user", "--failed", "--no-legend", "--plain").splitlines() if line]
    step("failed", not failed, ", ".join(failed[:4]), note=True)


def health():
    if disks is None:
        return
    try:
        told = [d for d in disks.state(disks.seen("5"))["disks"] if d["health"] != "unknown"]
    except (OSError, ValueError, KeyError):
        return
    ill = list(dict.fromkeys(d["name"] or d["device"] for d in told if d["fault"]))
    if told:
        step("health", not ill, ", ".join(ill))


def fix_slow(what):
    if what == "waiting":
        return run("systemctl", "disable", "NetworkManager-wait-online.service", wait=90)
    if what == "saving":
        return run("powerprofilesctl", "set", "balanced")
    return run("systemctl", "enable", "--now", "fstrim.timer", wait=90)


AREAS = {"sound": (look_sound, fix_sound), "network": (look_network, fix_network), "bluetooth": (look_bluetooth, fix_bluetooth),
         "printer": (look_printer, fix_printer), "screen": (look_screen, fix_screen), "updates": (look_updates, fix_updates),
         "slow": (look_slow, fix_slow)}


def main(verb, area, *ids):
    look, fix = AREAS[area]
    if verb == "look":
        look()
    else:
        for name in ids:
            status, _text, detail = fix(name)
            say(did=name, ok=status == 0, detail=detail)
    say(ok=True, done=True)


if __name__ == "__main__":
    try:
        main(*sys.argv[1:])
    except (OSError, ValueError, KeyError, TypeError, IndexError) as error:
        say(ok=False, done=True, error=str(error))
