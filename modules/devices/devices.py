#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Lights, fans, charge limit and keys of any computer. What a device can is written in drivers/<id>/device.json
and ~/.config/muda/devices/<id>/device.json (docs/DEVICES.md); how it is reached in backends/.

For people:
  devices.py new             look at this computer and write a device.json for it
  devices.py check [ID]      what is wrong in the files of the user, in words
  devices.py share [ID]      one file without names or serial numbers, to send to others
  devices.py list            which devices match this computer
  devices.py use ID          this computer is that model, when it does not tell by itself
  devices.py needs           what to install for this computer: packages, services, groups
  devices.py job [CODE]      let the lights tell that a job has ended: make; muda device job $?
For the desktop, one line of JSON each:
  devices.py status          everything the pages show
  devices.py light ID JSON   { on, level (0-100), effect, color, color2, speed, zones: {id: colour} }
  devices.py level ID STEP   +1 or -1: one step of the light, 0: only tell
  devices.py mode NAME       quiet, balanced or performance; "next" and "prev" too
  devices.py fans            speeds and temperatures now
  devices.py curves          { fans, points } of the mode that is on
  devices.py glow            draws effects, see glow.py
  devices.py stay            sleeps; tells what the kernel changes; holds the curves it gets on stdin
  devices.py charge [N|full]
Never asks for a password. MUDA_DEVICES_ROOT: a made-up /sys and /proc.
"""

import contextlib
import errno
import fcntl
import fnmatch
import getpass
import importlib
import json
import os
import pathlib
import re
import select
import signal
import socket
import subprocess
import sys
import tempfile
import time

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.dont_write_bytecode = True

import glow  # noqa: E402
from backends import Failed  # noqa: E402
from backends import file as files  # noqa: E402

ROOT = files.ROOT
CONFIG = pathlib.Path(os.environ.get("MUDA_USER_DIR") or pathlib.Path(os.environ.get("XDG_CONFIG_HOME") or "~/.config").expanduser() / "muda")
STATE = pathlib.Path(os.environ.get("XDG_STATE_HOME") or "~/.local/state").expanduser() / "muda"
OURS, THEIRS = HERE / "drivers", CONFIG / "devices"
FORMAT = 1
LEVELS = ("model", "family", "maker", "generic")
BACKENDS = ("file", "dbus", "command", "openrgb")
MODES = ("quiet", "balanced", "performance")
PARTS = ("light", "fans", "charge", "keys")
SYSTEM = ("packages", "services", "groups")
DMI = ("sys_vendor", "product_name", "product_family", "board_vendor", "board_name", "chassis_type")  # no serial numbers
ID = re.compile(r"[a-z0-9][a-z0-9-]{0,47}")
# At least this much, in percent, from this temperature on. No device.json and no setting goes below it
FLOOR = ((60, 15), (70, 30), (80, 50), (90, 75), (100, 100))


# --- Ways -----------------------------------------------------------------------------------------------------------

def backend(way):
    name = next(iter(way))
    if name not in BACKENDS:
        raise Failed(f"There is no way called {name}")
    return importlib.import_module("backends." + name)


def fill(value, words):
    if isinstance(value, str):
        return re.sub(r"\{(\w+)\}", lambda m: str(words.get(m[1], m[0])), value)
    if isinstance(value, list):
        return [fill(v, words) for v in value]
    if isinstance(value, dict):
        return {k: fill(v, words) for k, v in value.items()}
    return value


def several(way):
    """(all of them?, the ways)"""
    if isinstance(way, dict) and "all" in way:
        return True, way["all"]
    return False, way if isinstance(way, list) else [way] if way else []


def there(way, words):
    return any(there(w, words) if isinstance(w, list) or "all" in w else backend(w).there(fill(w, words)) for w in several(way)[1])


def refused(way, words):
    """Why nothing of it can be done; "" when something can"""
    why = "Nothing can change it here"
    for w in several(way)[1]:
        if isinstance(w, list) or "all" in w:
            why = refused(w, words)
        else:
            w = fill(w, words)
            why = backend(w).refused(w) if backend(w).there(w) else why
            if why == "Nothing can change it here":
                continue
        if not why:
            return ""
    return why


def read(way, words):
    why = "Nothing can tell it"
    for w in several(way)[1]:
        try:
            w = fill(w, words)
            return backend(w).read(w)
        except Failed as problem:
            why = str(problem)
    raise Failed(why)


def write(way, words):
    """The first one that works; with "all" every one, and one that works is enough"""
    every, ways = several(way)
    said, done = [], 0
    for w in ways:
        try:
            if "all" in w or isinstance(w, list):
                write(w, words)
            else:
                w = fill(w, words)
                backend(w).write(w)
            done += 1
            if not every:
                return
        except Failed as problem:
            said.append(str(problem))
    if not done:
        # The first is the usual one; what an old form of a command complains about helps nobody
        raise Failed(said[0] if said else "Nothing can change it here")


# --- This computer --------------------------------------------------------------------------------------------------

def dmi():
    return {key: files.text(f"{ROOT}/sys/class/dmi/id/{key}") for key in DMI}


def usb():
    """{ "0b05:19b6", ... }"""
    found = set()
    for path in files.places("/sys/bus/usb/devices/*/idVendor"):
        found.add(f"{files.text(path)}:{files.text(path.replace('idVendor', 'idProduct'))}")
    return found


def keyboards():
    """[{ name, hypr, usb, internal }]: what has letter keys"""
    found = []
    for block in files.text(ROOT + "/proc/bus/input/devices").split("\n\n"):
        name = re.search(r'^N: Name="(.*)"$', block, re.M)
        ids = re.search(r"^I: Bus=(\w+) Vendor=(\w+) Product=(\w+)", block, re.M)
        keys = re.search(r"^B: KEY=(.+)$", block, re.M)
        if not (name and ids and keys and "kbd" in block):
            continue
        words = [int(w, 16) for w in keys[1].split()][::-1]
        if not all(c // 64 < len(words) and words[c // 64] >> c % 64 & 1 for c in (16, 30, 44, 50)):  # Q A Z M
            continue
        entry = {"name": name[1], "virtual": "S: Sysfs=/devices/virtual/" in block, "hypr": re.sub(r"[ \n]", "-", name[1].lower()), "usb": f"{ids[2]}:{ids[3]}", "internal": ids[1] == "0011"}
        if entry not in found:
            found.append(entry)
    return found


def computer():
    d = dmi()
    battery = bool(files.places("/sys/class/power_supply/BAT*"))
    laptop = battery or d["chassis_type"] in ("8", "9", "10", "11", "14", "30", "31", "32")
    maker, name = d["sys_vendor"], d["product_name"]
    empty = re.compile(r"(?i)to be filled|default string|system (manufacturer|product name)|^intel$|not applicable|^$")
    if empty.search(name):
        maker, name = d["board_vendor"], d["board_name"]
    name = re.sub(r"^(.*?)(\w+)_\2$", r"\1\2", name)  # "ROG Strix G513RC_G513RC"
    title = name if name.lower().startswith(maker.lower().split(" ")[0]) else f"{maker} {name}".strip()
    return {"kind": "laptop" if laptop else "desktop", "name": title, "maker": maker, "family": d["product_family"], "product": name,
            "board": d["board_name"], "battery": battery}


# --- Devices --------------------------------------------------------------------------------------------------------

def load(path):
    try:
        data = json.loads(path.read_text())
    except (OSError, UnicodeDecodeError) as problem:
        raise Failed(f"It cannot be read: {problem}") from None
    except json.JSONDecodeError as problem:
        raise Failed(f"Line {problem.lineno}, column {problem.colno}: {problem.msg}. Often a comma is missing or there is one too many") from None
    if not isinstance(data, dict):
        raise Failed("It must begin with { and end with }")
    if data.get("format") != FORMAT:
        raise Failed(f'"format" must be {FORMAT}' if not isinstance(data.get("format"), int) or data["format"] < FORMAT else "It was made for a newer Muda")
    return data


class Facts:
    """Looked up once for all devices, and only if one asks"""

    def __init__(self):
        self.kept = {}

    def get(self, name, how):
        if name not in self.kept:
            self.kept[name] = how()
        return self.kept[name]

    def fits(self, entry):
        """All that one entry of "match" says must be true"""
        if not isinstance(entry, dict) or not entry:
            return False
        for key, want in entry.items():
            if key == "dmi":
                have = self.get("dmi", dmi)
                ok = bool(want) and all(k in DMI and have[k] and fnmatch.fnmatch(have[k].lower(), str(v).lower()) for k, v in want.items())
            elif key == "usb":
                ok = any(fnmatch.fnmatch(u, str(want).lower()) for u in self.get("usb", usb))
            elif key == "path":
                ok = bool(files.places(str(want)))
            elif key == "dbus":
                kind, _, service = str(want).partition(":")
                ok = self.get(want, lambda k=kind, s=service: backend({"dbus": k}).there({"dbus": k, "service": s}))
            elif key == "openrgb":
                ok = self.get(want, lambda w=want: backend({"openrgb": w}).there({"openrgb": w}))
            elif key == "keyboards":
                ok = any(fnmatch.fnmatch(k["hypr"], str(p)) for k in self.get("keyboards", keyboards) for p in want)
            elif key == "always":
                ok = want is True
            else:
                ok = False
            if not ok:
                return False
        return True


def needs():
    """What the devices of this computer want installed. The installer asks this; graphics and Wi-Fi are the work of chwd"""
    found = drivers()
    return {"ok": True, "computer": computer(), "devices": [{"id": d["id"], "name": d["name"], "level": d["level"], "keys": len(d["data"].get("keys", [])),
            "parts": [p for p in PARTS if d["data"].get(p)]} for d in found if d["level"] != "generic"],
            **{part: sorted({str(v) for d in found for v in d["data"].get("system", {}).get(part, [])}) for part in SYSTEM}}


def folders():
    """{ id: [our path or None, the user's or None] }"""
    found = {}
    for which, base in enumerate((OURS, THEIRS)):
        for path in sorted(base.glob("*/device.json")):
            if ID.fullmatch(path.parent.name):
                found.setdefault(path.parent.name, [None, None])[which] = path
    return found


def merged(ours, theirs):
    """The user's file over ours, part by part; keys one by one"""
    out = {**ours, **{k: v for k, v in theirs.items() if k != "keys"}}
    if "keys" in theirs:
        mine = {k.get("code") or k.get("event"): k for k in theirs["keys"]}
        out["keys"] = [mine.pop(k.get("code") or k.get("event"), k) for k in ours.get("keys", [])] + list(mine.values())
    return out


def drivers():
    """[{ id, name, level, tried, source, path, data }] of this computer, the most exact first. A broken file is left out."""
    facts, found = Facts(), []
    for name, paths in folders().items():
        data, source, used = None, "", None
        for path, which in zip(paths, ("muda", "user")):
            if path is None:
                continue
            try:
                part = load(path)
                data = part if data is None else merged(data, part)
                source, used = which, path
            except Failed as problem:
                print(f"{path}: {problem}", file=sys.stderr)
        try:
            if data and any(facts.fits(e) for e in data.get("match", [])):
                level = data.get("level") if data.get("level") in LEVELS else "generic"
                found.append({"id": name, "name": str(data.get("name", name)), "level": level, "tried": bool(data.get("tried")),
                              "note": str(data.get("note", "")), "source": source, "path": str(used), "data": data})
        except (AttributeError, TypeError, KeyError) as problem:
            print(f"{name}: {problem!r}", file=sys.stderr)
    return sorted(found, key=lambda d: (LEVELS.index(d["level"]), d["source"] != "user", d["id"]))


def user_device(create=False):
    """The user's own file for this computer; with create it is made when missing"""
    own = [p[1] for p in folders().values() if p[1]]
    matching = [pathlib.Path(d["path"]) for d in drivers() if d["source"] == "user"]
    if matching or not create:
        return matching[0] if matching else None
    d, pc = dmi(), computer()
    name = re.sub(r"[^a-z0-9]+", "-", (d["board_name"] or pc["name"] or "my-computer").lower()).strip("-")[:40] or "my-computer"
    path = THEIRS / name / "device.json"
    n = 2
    while path in own or path.exists() or (OURS / path.parent.name).exists():
        path, n = THEIRS / f"{name}-{n}" / "device.json", n + 1
    known = {k: d[k] for k in ("sys_vendor", "board_name") if d[k]}
    save(path, {"format": FORMAT, "id": path.parent.name, "name": pc["name"] or "My computer", "level": "model", "tried": True,
                "match": [{"dmi": known} if known else {"always": True}]})
    return path


def save(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=path.parent, prefix=f".{path.name}.")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write(json.dumps(data, indent=2, ensure_ascii=False) + "\n")
        os.replace(tmp, path)
    except BaseException:
        with contextlib.suppress(OSError):
            os.unlink(tmp)
        raise


def write_user(part, value):
    """One part of the user's own device.json"""
    path = user_device(create=True)
    save(path, {**load(path), part: value})
    return path


@contextlib.contextmanager
def alone():
    """One change at a time, also with two programs"""
    STATE.mkdir(parents=True, exist_ok=True)
    with open(STATE / "devices.lock", "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        yield


# --- Lights ---------------------------------------------------------------------------------------------------------

def lights(found):
    """Every light once, from the most exact device that has it. The entries keep their ways in "_spec"."""
    out, taken = [], set()
    for driver in found:
        for spec in driver["data"].get("light", []):
            try:
                ids = list(one_light(driver, spec, taken))
            except (Failed, KeyError, TypeError, ValueError, AttributeError) as problem:
                print(f"{driver['id']}: a light is left out: {problem!r}", file=sys.stderr)
                continue
            out += ids
        taken |= {(light["_id"], light["_path"]) for light in out} | {(light["_id"], "") for light in out if light["_single"]}
    return out


def reported(entries, way, words, otherwise):
    """Those whose "value" the device itself lists; all of them when device.json names no such list"""
    if not way or not entries:
        return entries
    try:
        have = re.findall(r"\w+", read(way, words))
    except Failed:
        return otherwise
    return [e for e in entries if str(e.get("value")) in have]


def one_light(driver, spec, taken):
    base = str(spec["id"])
    if (base, "") in taken:
        return
    paths = backend(spec["each"]).find(spec["each"]) if "each" in spec else [""]
    if paths and "each" in spec and spec.get("skip"):
        paths = [p for p in paths if not re.search(spec["skip"], p)]
    for n, path in enumerate(paths):
        if (base, path) in taken:
            continue
        words = {"path": path}
        about = {}
        if spec.get("describe"):
            way = fill(spec["describe"], words)
            about = backend(way).describe(way)
        name = about.get("name") or str(spec.get("name", base))
        if "name_from" in spec:
            with contextlib.suppress(Failed):
                name = read(spec["name_from"], words) or name
        effects = {}
        template = spec.get("described_effect")
        for key, effect in {**spec.get("effects", {}), **{k: {**template, **e} for k, e in about.get("effects", {}).items() if template}}.items():
            if there(effect.get("set"), {**words, "effect": key}):
                effects[key] = {**effect, "id": key}
        spare = effects.get("static")
        effects = {e["id"]: e for e in reported(list(effects.values()), spec.get("effects_from"), words, list(effects.values()))}
        level = spec.get("level")
        if level and not level.get("scale") and not there(level.get("set"), words):
            level = None
        if not effects and not level:
            continue
        steps, now = 100, None
        if level and not level.get("scale"):
            steps = max(1, len(level.get("names", [])) - 1) if level.get("names") else 100
            with contextlib.suppress(Failed, ValueError):
                top = level.get("max", 100)
                steps = int(float(read(top, words) if isinstance(top, dict) else top))
            if "get" in level:
                with contextlib.suppress(Failed, ValueError):
                    now = round(float(read(level["get"], words)))
        zones = about.get("zones") or reported(spec.get("zones", []), spec.get("zones_from"), words, [])
        why = refused(level["set"], words) if level and "set" in level else ""
        if not why and effects:
            why = refused(next(iter(effects.values()))["set"], words)
        # A light that is only partly allowed keeps the part that works
        if why and level and "set" in level and not refused(level["set"], words):
            effects, why = {}, why
        places = about.get("places") or [{"id": str(z["id"]), "name": str(z["name"]), "box": [i / len(zones), 0, 1 / len(zones), 1]} for i, z in enumerate(zones)]
        frames = fill(spec["frames"], words) if "frames" in spec else None
        # A map that names four places does not fit a keyboard with one
        if frames and (not there(spec["frames"], words) or refused(spec["frames"], words) or ("map" in frames and max(frames["map"]) + 1 != len(places))):
            frames = None
        if frames and spare:
            effects.setdefault("static", spare)
        yield {"id": base if n == 0 else f"{base}-{n + 1}", "name": name, "kind": about.get("kind") or spec.get("kind", "light"),
               "driver": driver["id"], "through": str(driver["data"].get("through") or driver.get("name", "")), "tried": driver["tried"], "steps": max(1, steps), "now": now, "hasLevel": bool(level),
               "scaled": bool(level and level.get("scale")),
               "zones": [{"id": str(z["id"]), "name": str(z["name"])} for z in zones] if any(e.get("zone_set") for e in effects.values()) else [],
               "effects": [{"id": k, "name": e.get("name", k), "colors": int(e.get("colors", 0)), "speed": bool(e.get("speed")),
                            "zones": bool(e.get("zone_set")) and bool(zones)} for k, e in effects.items()],
               "places": places, "keys": len(places) > 12, "draws": bool(frames),
               "why": why, "usable": not refused(level["set"], words) if level and "set" in level else not why,
               "_frames": frames, "_id": base, "_path": path, "_single": "each" not in spec, "_level": level, "_effects": effects, "_zones": zones, "_words": words}


def colour(value, other="ffffff"):
    value = str(value or "").lstrip("#").lower()
    value = value[2:] if len(value) == 8 else value
    return value if re.fullmatch(r"[0-9a-f]{6}", value) else other


def scaled(hexed, part):
    return "".join(f"{round(int(hexed[i:i + 2], 16) * part):02x}" for i in (0, 2, 4))


def colour_words(first, second):
    words = {"hex": first, "hex2": second}
    for end, hexed in (("", first), ("2", second)):
        words.update({name + end: int(hexed[i:i + 2], 16) for name, i in (("r", 0), ("g", 2), ("b", 4))})
        words["short" + end] = "".join(f"{int(hexed[i:i + 2], 16) >> 4:02x}" for i in (0, 2, 4))  # 0 to 15 for each colour
        words["rgb" + end] = " ".join(str(int(hexed[i:i + 2], 16)) for i in (0, 2, 4))
    return words


def public(light):
    return {k: v for k, v in light.items() if not k.startswith("_")}


def light_level(light, step):
    """The step of the device itself, 0 to steps"""
    names = light["_level"].get("names") or []
    write(light["_level"]["set"], {**light["_words"], "level": step, "percent": round(step * 100 / light["steps"]),
                                   "level_name": names[step] if step < len(names) else step})


def find_light(name):
    light = next((entry for entry in lights(drivers()) if entry["id"] == name), None)
    if light is None:
        raise Failed("This light is not there any more")
    return light


def set_light(name, look, keep_level=False):
    light = find_light(name)
    on, percent = look.get("on", True) is not False, min(100, max(0, float(look.get("level", 100))))
    level = light["_level"]
    real = level and not level.get("scale")
    unsupported = ""
    if not on or percent == 0:
        if real:
            light_level(light, 0)
            return ""
        percent = 0
    effect = str(look.get("effect", ""))
    spec = light["_effects"].get(effect) or (light["_effects"].get("static") if effect or percent == 0 else None)
    if spec:
        part = 1 if real else percent / 100
        first, second = (scaled(colour(look.get(k), d), part) for k, d in (("color", "ffffff"), ("color2", "000000")))
        speed = look.get("speed") if look.get("speed") in ("low", "med", "high") else "med"
        words = {**light["_words"], **colour_words(first, second), "effect": effect or "static",
                 "speed": spec.get("speeds", {}).get(speed, speed)}
        zones = look.get("zones") if spec.get("zone_set") and isinstance(look.get("zones"), dict) else None
        try:
            if zones and light["_zones"]:
                for zone in light["_zones"]:
                    its = scaled(colour(zones.get(str(zone["id"])), colour(look.get("color"))), part)
                    its = {**words, **colour_words(its, second), "zone": zone["value"]}
                    try:
                        write(spec["zone_set"], its)
                    except Failed:  # asusd now and then misses one: once more
                        write(spec["zone_set"], its)
            else:
                write(spec["set"], words)
        except Failed as problem:
            if not re.search(r"(?i)not supported|unsupported|invalid", str(problem)):
                raise
            unsupported = effect  # this board does not have it; the level may still be set
    if real and not keep_level:
        light_level(light, max(1, round(percent * light["steps"] / 100)))
    return unsupported


def step_light(name, by):
    light = find_light(name)
    if not light["_level"] or light["_level"].get("scale"):
        raise Failed("This light has no steps")
    step = min(light["steps"], max(0, (light["now"] or 0) + by))
    if by and step != light["now"]:
        light_level(light, step)
    return step * 100 / light["steps"]


# --- Fans -----------------------------------------------------------------------------------------------------------

def modes(found):
    """(driver, its "modes", { mode: value }, the one that is on) of the most exact device that has some"""
    for driver in found:
        spec = driver["data"].get("fans", {}).get("modes")
        try:
            if not spec or not there(spec["set"], {}) or refused(spec["set"], {}):
                continue
            offered = read(spec["choices"], {}).split() if "choices" in spec else None
            values = {}
            for mode in MODES:
                many = spec["values"].get(mode, [])
                for value in many if isinstance(many, list) else [many]:
                    if mode not in values and (offered is None or value in offered):
                        values[mode] = value
            if len(values) > 1:
                return driver, spec, values, now_mode(spec)
        except (Failed, KeyError, TypeError, AttributeError) as problem:
            print(f"{driver['id']}: no fan modes: {problem!r}", file=sys.stderr)
    return None, None, {}, ""


def now_mode(spec):
    said = read(spec["get"], {}).strip().lower()
    for mode in MODES:
        many = spec.get("read", {}).get(mode, spec["values"].get(mode, []))
        if said in [str(v).lower() for v in (many if isinstance(many, list) else [many])]:
            return mode
    return ""


def set_mode(name):
    _, spec, values, now = modes(drivers())
    if not spec:
        raise Failed("This computer has no fan modes that can be set")
    if name in ("next", "prev"):
        have = [m for m in MODES if m in values]
        at = have.index(now) if now in have else have.index("balanced") if "balanced" in have else 0
        name = have[(at + (1 if name == "next" else -1)) % len(have)]
    if name not in values:
        raise Failed(f"This computer has no mode {name}")
    names = {k: v[name] for k, v in spec.get("words", {}).items() if name in v}
    write(spec["set"], {"mode": values[name], **names})
    # They say yes before the firmware has changed, or without changing it
    for _ in range(6):
        now = now_mode(spec)
        if now in (name, ""):
            return name
        time.sleep(0.25)
    raise Failed(f"The computer stays in the mode {now}")


def fan_speeds():
    out = {"fans": [], "temps": []}
    for path in files.places("/sys/class/hwmon/*/fan*_input"):
        speed = files.text(path)
        if speed.isdigit() and int(speed) < 20000:
            number = re.search(r"fan(\d+)_input$", path)[1]
            out["fans"].append({"name": files.text(path.replace("_input", "_label")).replace("_", " ") or f"Fan {number}",
                                "chip": files.text(os.path.dirname(path) + "/name"), "rpm": int(speed)})
    # An input without a fan always says 0
    if any(f["rpm"] for f in out["fans"]):
        out["fans"] = [f for f in out["fans"] if f["rpm"] or not re.match(r"nct|it8|w83", f["chip"])]
    for chip, name in (("k10temp", "Processor"), ("zenpower", "Processor"), ("coretemp", "Processor"), ("cpu_thermal", "Processor"), ("amdgpu", "Graphics")):
        for path in files.places(f"/sys/class/hwmon/name={chip}/temp1_input")[:1]:
            with contextlib.suppress(ValueError):
                out["temps"].append({"name": name, "degrees": round(int(files.text(path)) / 1000)})
    return out


def floor(degrees):
    """The least percent at this temperature, between two points of FLOOR in a straight line"""
    if degrees < FLOOR[0][0]:
        return 0
    for (t1, p1), (t2, p2) in zip(FLOOR, FLOOR[1:]):
        if degrees < t2:
            return p1 + (p2 - p1) * (degrees - t1) / (t2 - t1)
    return 100


def safe_curve(points, count):
    """Exactly `count` points that rise, and never under the floor. Some firmware keeps the speed of a point
    until the next one is reached, so each point must be enough for the temperature just before the next."""
    points = sorted((min(100, max(20, int(t))), min(100, max(0, int(p)))) for t, p in points)
    if len(points) != count or len({t for t, _ in points}) != count:
        raise Failed(f"A curve has {count} points with different temperatures")
    out, before = [], 0
    for n, (t, p) in enumerate(points):
        until = points[n + 1][0] if n + 1 < count else 100
        before = max(before, p, -(-floor(until) // 1))
        out.append((t, int(before)))
    # Below its first point a fan may stand still
    if out[0][0] > 50:
        raise Failed("The first point must be at 50 °C or less")
    return out


def curve_spec(found):
    for driver in found:
        spec = driver["data"].get("fans", {}).get("curves")
        with contextlib.suppress(Failed, KeyError, TypeError):
            if spec and there(spec["set"], {}) and not refused(spec["set"], {}):
                return spec
    return None


def curves_now(spec):
    """What the device has in the mode that is on: { fan: [[degrees, percent]] }"""
    said, out = read(spec["get"], {}), {}
    for line in said.splitlines():
        hit = re.search(spec["fan_find"], line)
        points = re.findall(spec["point_find"], line)
        if hit and len(points) == spec["points"]:
            out[hit[1].lower()] = [[int(t), int(p)] for t, p in points]
    return out


def put_curves(spec, wanted):
    """wanted: { mode: { fan: points } }"""
    for mode, fans in wanted.items():
        for fan, points in fans.items():
            if mode not in spec["modes"] or not re.fullmatch(r"[a-z0-9]{1,12}", fan):
                raise Failed("This fan has no curve")
            points = safe_curve(points, spec["points"])
            data = ",".join(fill(spec["point"], {"degrees": t, "percent": p}) for t, p in points)
            words = {"mode": spec["modes"][mode], "fan": fan, "data": data}
            write(spec["set"], words)
            write(spec["on"], words)


def automatic(spec, which):
    for mode in which:
        write(spec["off"], {"mode": spec["modes"][mode]})


# --- The process that stays -----------------------------------------------------------------------------------------

WATCHED = {"mode": "/sys/firmware/acpi/platform_profile", "light": "/sys/class/leds/*kbd_backlight/brightness_hw_changed"}


def stay():
    """Wakes only when the kernel or the shell says something. Each line on stdin is all curves that shall hold:
    { mode: { fan: points } }. When stdin ends (the shell is gone) or we are told to stop, the fans are automatic again."""
    held, spec = set(), None

    def tell(**what):
        print(json.dumps(what), flush=True)

    def stop(*_):
        raise SystemExit

    for number in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
        signal.signal(number, stop)
    poller, opened = select.poll(), {}
    for name, pattern in WATCHED.items():
        for path in files.places(pattern)[:1]:
            with contextlib.suppress(OSError):
                handle = open(path, "rb", buffering=0)
                if not ROOT:  # a plain file always says that it is ready
                    poller.register(handle, select.POLLPRI | select.POLLERR)
                opened[handle.fileno()] = (name, handle)
    poller.register(0, select.POLLIN | select.POLLHUP)

    def value(handle):
        try:
            handle.seek(0)
            return handle.read(64).decode().strip(), True
        except OSError as problem:  # ENODATA: it has not changed yet
            return None, problem.errno == errno.ENODATA

    last = {fd: value(handle)[0] for fd, (_, handle) in opened.items()}
    rest, burst, since = b"", 0, time.monotonic()
    try:
        tell(ok=True)
        while True:
            for fd, event in poller.poll():
                if fd != 0:
                    name, handle = opened[fd]
                    now, alive = value(handle)
                    if not alive or event & select.POLLNVAL:
                        poller.unregister(fd)
                        opened.pop(fd, None)
                        last.pop(fd, None)
                        with contextlib.suppress(OSError):
                            handle.close()
                        continue
                    # The light key at its end changes nothing and still was pressed
                    if now is not None and (now != last[fd] or name == "light"):
                        tell(what=name, value=now)
                    last[fd] = now
                    continue
                part = os.read(0, 65536)
                if not part:
                    return
                *lines, rest = (rest + part).split(b"\n")
                for line in filter(None, lines[-1:]):  # only the newest counts
                    try:
                        wanted = json.loads(line)
                        with alone():
                            spec = spec or curve_spec(drivers())
                            if spec is None:
                                raise Failed("The fans of this computer have no curves that can be set")
                            gone = held - set(wanted)
                            held |= set(wanted)
                            automatic(spec, gone)
                            held -= gone
                            put_curves(spec, wanted)
                        tell(what="curves", ok=True, error="")
                    except (Failed, ValueError, TypeError, AttributeError) as problem:
                        tell(what="curves", ok=False, error=str(problem))
            burst += 1  # a driver that never stops talking must not cost a processor
            if time.monotonic() - since >= 1:
                burst, since = 0, time.monotonic()
            elif burst > 40:
                time.sleep(1)
    finally:
        # Nothing may stop this part half way
        for number in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
            signal.signal(number, signal.SIG_IGN)
        for _, handle in opened.values():
            with contextlib.suppress(OSError):
                handle.close()
        for mode in held:
            with contextlib.suppress(Failed):
                automatic(spec, [mode])


# --- Charge limit ---------------------------------------------------------------------------------------------------

def charge(found=None):
    """{ way: driver or "", limit, choices } of the most exact device that can limit the charge"""
    for driver in drivers() if found is None else found:
        spec = driver["data"].get("charge")
        with contextlib.suppress(Failed, KeyError, TypeError, ValueError):
            if not spec or not there(spec["set"], {}) or refused(spec["set"], {}):
                continue
            said = read(spec["get"], {})
            limit = spec["read"][said] if "read" in spec else int(said)
            return {"way": driver["id"], "limit": int(limit), "choices": [int(c) for c in spec["choices"]], "_spec": spec}
    return {"way": "", "limit": 100, "choices": []}


def set_charge(value):
    now = charge()
    if not now["way"]:
        raise Failed("Nothing here can limit the charge")
    spec = now["_spec"]
    if value == "full":
        write(spec.get("full") or spec["set"], {"limit": spec.get("values", {}).get("100", 100)})
        return
    if int(value) not in now["choices"]:
        raise Failed(f"{value} % is not possible here")
    write(spec["set"], {"limit": spec.get("values", {}).get(str(value), int(value))})


# --- For the pages --------------------------------------------------------------------------------------------------

def merged_keys(found):
    out, taken = [], set()
    for driver in found:
        for key in driver["data"].get("keys", []):
            if not isinstance(key, dict) or not key.get("name"):
                continue
            mark = (key.get("code") or key.get("event"), key.get("on", ""))
            if mark not in taken:
                taken.add(mark)
                out.append({**key, "driver": driver["id"]})
    return out


def hidden_models(found):
    """Some systems hide the model from programs. Then the user may say it: [{ id, name }]"""
    d = dmi()
    if d["board_name"] or d["product_name"] or any(x["level"] == "model" for x in found):
        return []
    out = []
    for name, (path, _) in folders().items():
        with contextlib.suppress(Failed):
            data = load(path) if path else {}
            if data.get("level") == "model":
                out.append({"id": name, "name": data["name"]})
    return out


def status():
    found = drivers()
    driver, spec, values, now = modes(found)
    curves = curve_spec(found)
    limit = charge(found)
    drawn = glow.effects(THEIRS / "effects")
    return {"ok": True, "error": "", "effects": [glow.told(n, m) for n, m in drawn.items()], "board": list(glow.boxes().values()), "machine": {**computer(), "models": hidden_models(found)}, "drivers": [{k: v for k, v in d.items() if k != "data"} for d in found],
            "keys": merged_keys(found), "keyboards": keyboards(), "lights": [public(light) for light in lights(found)],
            "fans": {"modes": list(values), "mode": now, "driver": driver["id"] if driver else "", "own": bool(spec) and spec.get("own", True),
                     "curves": sorted(set(curves["modes"]) & set(values), key=MODES.index) if curves else [], "points": curves["points"] if curves else 0,
                     "floor": [list(p) for p in FLOOR], **fan_speeds()},
            "charge": {k: v for k, v in limit.items() if k != "_spec"}}


# --- For people -----------------------------------------------------------------------------------------------------

def make_new():
    """Fills in what this computer has and none of the exact devices knows. An existing file is only told."""
    before = user_device()
    if before:
        return before, ["You have a file for this computer already."]
    known = [d for d in drivers() if d["level"] != "generic"]
    found = [d for d in known if d["level"] == "model"]
    # What an exact device does better must not be covered by a plain file of the kernel
    done = {light["_id"] for light in lights(known)}
    path = user_device(create=True)
    data, said = load(path), []
    if found:
        said.append(f"{found[0]['name']} is known already; your file comes before it, part by part.")
    leds, light = files.find({"file": "/sys/class/leds/*"}), []
    for led in [p for p in leds if re.search(r"(?i)backlight|rgb|::(lightbar|logo)", p)]:
        name = led.rsplit("/", 1)[1]
        keyboard = "kbd" in name or "keyboard" in name
        if keyboard and "keyboard" in done:
            said.append(f"Light found: {name}, known already")
            continue
        entry = {"id": "keyboard" if keyboard and not any(e["id"] == "keyboard" for e in light) else re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-"),
                 "name": "Keyboard" if keyboard else name, "kind": "keyboard" if keyboard else "light",
                 "level": {"max": {"file": f"{led}/max_brightness"}, "get": {"file": f"{led}/brightness"}, "set": {"file": f"{led}/brightness", "text": "{level}"}}}
        if files.places(led + "/multi_intensity"):
            entry["effects"] = {"static": {"name": "One colour", "colors": 1,
                                           "set": {"file": f"{led}/multi_intensity", "text": "{rgb}", "order": f"{led}/multi_index"}}}
        light.append(entry)
        said.append(f"Light found: {name}" + (", in any colour" if "effects" in entry else ""))
    if light:
        data["light"] = light
    offered = files.text(ROOT + "/sys/firmware/acpi/platform_profile_choices").split()
    if offered:
        said.append(f"Fan modes found: {', '.join(offered)}. They are used through power-profiles-daemon.")
    for fan in fan_speeds()["fans"]:
        said.append(f"Fan found: {fan['name']} ({fan['chip']}), {fan['rpm']} turns a minute")
    if not light and not done:
        said.append("No light was found in /sys/class/leds. If it has one, it may need OpenRGB or a program of the maker.")
    said.append("Special keys: Settings, Special keys, Press the key.")
    save(path, data)
    return path, said


def ways_of(value):
    """Every way in a part, wherever it is"""
    if isinstance(value, list):
        for v in value:
            yield from ways_of(v)
    elif isinstance(value, dict):
        if value and next(iter(value)) in BACKENDS:
            yield value
        else:
            for v in value.values():
                yield from ways_of(v)


def check(path):
    """(errors, notes) about one file, in words"""
    try:
        data = load(path)
    except Failed as problem:
        return [str(problem)], []
    wrong, notes = [], []
    if data.get("id") != path.parent.name:
        wrong.append(f'"id" must be the name of its folder, {path.parent.name}')
    if not ID.fullmatch(path.parent.name):
        wrong.append("The name of the folder may have small letters, digits and - only")
    if not data.get("name"):
        wrong.append('"name" is missing: what people call this device')
    if data.get("level") not in LEVELS:
        wrong.append(f'"level" must be one of {", ".join(LEVELS)}')
    for key in data:
        if key not in ("format", "id", "name", "through", "level", "tried", "note", "match", "system", *PARTS):
            wrong.append(f'"{key}" is not known and does nothing')
    match = data.get("match")
    if not isinstance(match, list) or not match:
        wrong.append('"match" is missing: how the device is recognised')
    else:
        for entry in match:
            for key in entry if isinstance(entry, dict) else ["?"]:
                if key not in ("dmi", "usb", "path", "dbus", "openrgb", "keyboards", "always"):
                    wrong.append(f'"match" does not know "{key}"')
                if key == "dmi" and isinstance(entry[key], dict):
                    wrong += [f'"dmi" does not know "{k}"; it knows {", ".join(DMI)}' for k in entry[key] if k not in DMI]
        if not wrong and not any(Facts().fits(e) for e in match):
            notes.append("It does not match this computer, so the rest cannot be looked at here")
    system = data.get("system", {})
    if not isinstance(system, dict) or any(k not in SYSTEM or not isinstance(v, list) or not all(re.fullmatch(r"[a-z0-9][a-z0-9@._+-]*", str(n), re.I) for n in v) for k, v in system.items()):
        wrong.append(f'"system" may have {", ".join(SYSTEM)}, each a list of names')
    if wrong:
        return wrong, notes
    here = any(Facts().fits(e) for e in match)
    shapes = {"light": list, "fans": dict, "charge": dict, "keys": list}
    for part, shape in shapes.items():
        if part in data and not isinstance(data[part], shape):
            wrong.append(f'"{part}" must be a {"list [ ]" if shape is list else "group { }"}')
    for part in PARTS:
        if not isinstance(data.get(part), shapes[part]):
            continue
        for way in ways_of(data[part]):
            name = next(iter(way))
            try:
                if name == "command":
                    notes.append(f"It runs the program {way['command'][0]}")
                    if "/" in way["command"][0]:
                        wrong.append(f"{way['command'][0]}: write only the name of a program, not its folder")
                if name == "file" and "{path}" not in way["file"] and not files.places(way["file"]) and here:
                    wrong.append(f"{way['file']} is not there on this computer")
                if name == "file" and not way["file"].startswith(("/sys/", "{path}")):
                    wrong.append(f"{way['file']}: only files below /sys may be used")
                missing = [k for k in ("service", "path", "interface") if name == "dbus" and k not in way and way is not data.get("each")]
                if missing and "method" in way:
                    wrong.append(f"A D-Bus way needs {', '.join(missing)}")
            except (TypeError, IndexError, AttributeError):
                wrong.append(f'A "{name}" in "{part}" is not written as it should be')
    for key in data.get("keys", []) if isinstance(data.get("keys"), list) else []:
        if not isinstance(key, dict) or not key.get("name") or not (key.get("code") or key.get("event")):
            wrong.append('Each key needs a "name" and a "code" (or an "event")')
    if here and not wrong and isinstance(data.get("light"), list):
        shown = lights([{"id": data["id"], "tried": False, "data": data}])
        for spec in data["light"]:
            mine = [light for light in shown if light["_id"] == spec.get("id")]
            if not mine:
                wrong.append(f"The light {spec.get('name') or spec.get('id')} does not work: nothing it uses is there")
            for light in mine:
                if light["why"]:
                    notes.append(f"{light['name']}: {light['why']}. A udev rule can allow it; docs/DEVICES.md has one to copy")
    return list(dict.fromkeys(wrong)), list(dict.fromkeys(notes))


def personal():
    """Words that must not leave this computer"""
    words = {getpass.getuser(), socket.gethostname(), str(pathlib.Path.home())}
    with contextlib.suppress(KeyError, ImportError):
        import pwd
        words |= {w for w in re.split(r"[ ,]+", pwd.getpwuid(os.getuid()).pw_gecos) if len(w) > 2}
    return {w.lower() for w in words if len(w) > 2 and w.lower() not in ("user", "root", "localhost")}


def share(path):
    data = load(path)
    wrong, _ = check(path)
    if wrong:
        raise Failed("First repair this: " + "; ".join(wrong))
    out = {k: v for k, v in data.items() if k in ("format", "id", "name", "through", "level", "note", "match", "light", "fans", "charge")}
    out["tried"] = True
    if "keys" in data:
        out["keys"] = [{k: v for k, v in key.items() if k in ("name", "code", "event", "on", "place", "by", "action") and isinstance(v, str)} for key in data["keys"]]
    text = json.dumps(out, indent=2, ensure_ascii=False)
    lines = [line.strip() for line in text.splitlines()
             if any(re.search(rf"(?<!\w){re.escape(w)}(?!\w)", line.lower()) for w in personal())
             or re.search(r"(?i)\b([0-9a-f]{2}:){5}[0-9a-f]{2}\b|/home/|[\w.]+@[\w-]+\.\w", line)]
    if lines:
        raise Failed("This looks personal; change it first: " + "; ".join(lines))
    try:
        folder = pathlib.Path(subprocess.run(["xdg-user-dir", "DOWNLOAD"], capture_output=True, text=True, timeout=5).stdout.strip() or "~").expanduser()
    except (OSError, subprocess.TimeoutExpired):
        folder = pathlib.Path.home()
    folder.mkdir(parents=True, exist_ok=True)
    target, n = folder / f"muda-device-{data['id']}.json", 2
    while target.exists():
        target, n = folder / f"muda-device-{data['id']}-{n}.json", n + 1
    target.write_text(text + "\n")
    return target


def own_files(name):
    mine = [p[1] for i, p in sorted(folders().items()) if p[1] and name in ("", i)]
    if not mine and name:
        raise Failed(f"There is no device {name} in {THEIRS}")
    return mine


def people(command, name):
    """{ ok, text, path } for the four commands that people use"""
    if command == "new":
        path, said = make_new()
        return {"ok": True, "text": "\n".join([*said, f"Your file: {path}"]), "path": str(path)}
    if command == "check":
        lines, ok, last = [], True, ""
        for path in own_files(name):
            wrong, notes = check(path)
            ok, last = ok and not wrong, str(path)
            lines += [f"{path.parent.name}: " + ("this must change" if wrong else "it is right"), *[f"  - {w}" for w in wrong], *[f"  · {n}" for n in notes]]
        return {"ok": ok, "text": "\n".join(lines) or "You have no device files of your own. Make one with: muda device new", "path": last}
    if command == "share":
        mine = [user_device()] if not name and user_device() else own_files(name)
        if not mine:
            raise Failed("You have no device file of your own yet. Make one with: muda device new")
        target = share(mine[0])
        return {"ok": True, "text": f"{target}\nNo names and no serial numbers are in it. docs/DEVICES.md says where to send it.", "path": str(target)}
    if command == "use":
        paths = folders().get(name)
        if not paths or not paths[0]:
            raise Failed(f"There is no device {name}. All of them: {', '.join(sorted(folders()))}")
        path = paths[1] or THEIRS / name / "device.json"
        ours = load(paths[0])
        save(path, {**({k: ours[k] for k in ("format", "id", "name", "level")} if not paths[1] else load(path)), "match": [{"always": True}]})
        return {"ok": True, "text": f"This computer is now: {ours['name']}. To undo it, delete {path}", "path": str(path)}
    lines = [computer()["name"] or "This computer"]
    for d in drivers():
        lines.append(f"  {d['id']:18} {d['level']:8} {d['name']}" + ("" if d["tried"] or d["level"] == "generic" else "  (not tried on a real one)") + ("  (yours)" if d["source"] == "user" else ""))
    return {"ok": True, "text": "\n".join(lines), "path": ""}


def main(args):
    command, rest = (args or ["help"])[0], args[1:]
    as_json = "--json" in rest
    rest = [a for a in rest if a != "--json"]
    if command in ("help", "-h", "--help"):
        print(__doc__.split("For the desktop")[0].strip().replace("devices.py", "muda device"))
        return 0
    if command in ("new", "check", "share", "list", "use"):
        try:
            said = people(command, rest[0] if rest else "")
        except (Failed, OSError) as problem:
            said = {"ok": False, "text": str(problem), "path": ""}
        print(json.dumps(said) if as_json else said["text"])
        return 0 if said["ok"] else 1
    if command == "job":
        failed = bool(rest) and rest[0] not in ("0", "ok")
        subprocess.run(["hyprctl", "dispatch", f'hl.dsp.event("muda-shell>>event>>hardware.job{"Failed" if failed else "Done"}")'], capture_output=True, check=False)
        return int(rest[0]) if rest and rest[0].isdigit() and int(rest[0]) < 256 else int(failed)
    if command == "glow":
        signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
        glow.Glow(sys.modules[__name__]).run()
        return 0
    if command == "stay":
        stay()
        return 0
    try:
        if command == "status":
            said = status()
        elif command == "needs":
            said = needs()
        elif command == "fans":
            said = {"ok": True, **fan_speeds()}
        elif command == "curves":
            spec = curve_spec(drivers())
            said = {"ok": True, "fans": curves_now(spec) if spec else {}}
        elif command == "charge" and not rest:
            said = {"ok": True, **{k: v for k, v in charge().items() if k != "_spec"}}
        else:
            with alone():
                if command == "light":
                    said = {"ok": True, "unsupported": set_light(rest[0], json.loads(rest[1]))}
                elif command == "level":
                    said = {"ok": True, "level": step_light(rest[0], int(rest[1]))}
                elif command == "mode":
                    said = {"ok": True, "mode": set_mode(rest[0])}
                elif command == "charge":
                    set_charge(rest[0])
                    said = {"ok": True}
                else:
                    raise Failed(f"There is no command {command}")
    except (Failed, OSError, ValueError, IndexError) as problem:
        said = {"ok": False, "error": str(problem)}
    print(json.dumps(said))
    return 0 if said["ok"] else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
