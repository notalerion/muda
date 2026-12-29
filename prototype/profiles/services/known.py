#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""What is plugged in and where this computer is, for known.qml.

  known.py look           { ok, screens: [{ connector, sum, weak, maker, model, width, height, mm: [w, h], kind }], network, docks }
                          sum: start of the SHA-256 of the EDID; weak: no serial of its own, so the sum must tell it apart
                          kind: "panel", "monitor", "tv" or "projector"; mm: [0, 0] when the screen does not say
                          network: of the address of the router, never the address itself; docks: the same way
  known.py files          { ok, files: [{ path, name, when }] }: exported files in Documents, Downloads and on drives
  known.py export HIDE    what stands in STDIN goes to a new file in Documents; { ok, path }. HIDE 1: without serials
  known.py import PATH    { ok, displays, known }: read and checked, nothing is written

MUDA_DRM: another folder than /sys/class/drm, for tests.
Same file in shell/profiles/services and prototype/profiles/services.
"""

import glob
import hashlib
import json
import os
import re
import subprocess
import sys
import time

HOME = os.path.expanduser("~")
LARGEST = 2_000_000
TV = re.compile(r"\bTV\b|BRAVIA|VIERA|AQUOS|\bROKU\b|HISENSE|\bVIZIO\b", re.I)
PROJECTOR = re.compile(r"PROJECTOR|\bPJ\b|\bEPSON\b|OPTOMA|\bXGIMI\b", re.I)


def short(text):
    return hashlib.sha256(text if isinstance(text, bytes) else text.encode()).hexdigest()[:12]


def weak(serial):
    """Nothing, all the same digit, or one of the numbers that factories leave in"""
    plain = re.sub(r"^0x", "", serial.strip().lower())
    return len(set(plain)) < 2 or plain in ("01010101", "16843009", "123456789", "1234567890", "12345678", "0123456789", "demoset-1")


def edid(data):
    """The few facts needed from an EDID, or None when it is not one"""
    if len(data) < 128 or data[:8] != b"\x00\xff\xff\xff\xff\xff\xff\x00":
        return None
    code = data[8] << 8 | data[9]
    maker = "".join(chr(64 + (code >> shift & 31)) for shift in (10, 5, 0))
    texts, sizes, modes = {}, [], []
    for at in range(54, 126, 18):
        d = data[at:at + 18]
        if d[0] or d[1]:
            modes.append((d[2] | (d[4] & 0xF0) << 4, d[5] | (d[7] & 0xF0) << 4))
            sizes.append((d[12] | (d[14] & 0xF0) << 4, d[13] | (d[14] & 0x0F) << 8))
        elif d[3] in (0xFC, 0xFF):
            texts[d[3]] = d[5:18].split(b"\n")[0].decode("latin-1").strip()
    number = int.from_bytes(data[12:16], "little")
    serial = texts.get(0xFF, "") or (str(number) if number else "")
    # Many TVs put the shape here instead of the size: 16 x 9, 160 x 90
    size = next((s for s in sizes if s[0] > 100 and s not in ((160, 90), (160, 100))), (0, 0))
    if size == (0, 0) and data[21] > 16 and data[22]:
        size = (data[21] * 10, data[22] * 10)
    sound = any(data[at] == 2 and data[at + 3] & 0x40 for at in range(128, len(data) - 127, 128))
    name = texts.get(0xFC, "")
    inches = (size[0] ** 2 + size[1] ** 2) ** 0.5 / 25.4
    if PROJECTOR.search(name) or (data[21] == 0 and data[22] == 0 and not TV.search(name)):
        kind = "projector"
    elif TV.search(name) or sound and inches >= 40 and size[0] / size[1] < 1.9:
        kind = "tv"
    else:
        kind = "monitor"
    return {"sum": short(data)[:8], "weak": weak(serial), "maker": maker, "model": name,
            "width": modes[0][0] if modes else 0, "height": modes[0][1] if modes else 0, "mm": list(size), "kind": kind}


def read(path, mode="r"):
    try:
        with open(path, mode) as f:
            return f.read(LARGEST)
    except (OSError, UnicodeDecodeError):
        return b"" if "b" in mode else ""


def screens():
    out = []
    for folder in sorted(glob.glob(os.path.join(os.environ.get("MUDA_DRM") or "/sys/class/drm", "card*-*"))):
        if read(folder + "/status").strip() != "connected":
            continue
        connector = os.path.basename(folder).split("-", 1)[1]
        facts = edid(read(folder + "/edid", "rb"))
        if facts:
            if re.match(r"eDP|LVDS|DSI", connector):
                facts["kind"] = "panel"
            out.append({"connector": connector, **facts})
    return out


def ip(*args):
    try:
        done = subprocess.run(["ip", "-j", *args], capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=5)
        return json.loads(done.stdout or "[]")
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return []


def network():
    for _ in range(3):
        route = next((r for r in ip("route", "show", "default") if r.get("gateway") and r.get("dev")), None)
        if not route:
            return ""
        near = next((n for n in ip("neigh", "show", "to", route["gateway"], "dev", route["dev"]) if n.get("lladdr")), None)
        if near:
            return short(near["lladdr"])
        time.sleep(0.5)  # just connected: the router has not answered yet
    return ""


def docks():
    out = set()
    for path in glob.glob("/sys/bus/thunderbolt/devices/*-*/unique_id"):
        if not path.split("/")[-2].endswith("-0"):  # that is this computer
            out.add(short(read(path).strip()))
    for folder in glob.glob("/sys/bus/usb/devices/*"):
        if re.search(r"\bdock", read(folder + "/product"), re.I):
            out.add(short("|".join(read(f"{folder}/{part}").strip() for part in ("idVendor", "idProduct", "serial"))))
    return sorted(out)


def documents():
    text = read(os.path.join(os.environ.get("XDG_CONFIG_HOME") or HOME + "/.config", "user-dirs.dirs"))
    found = re.search(r'^XDG_DOCUMENTS_DIR="(.+)"', text, re.M)
    folder = found[1].replace("$HOME", HOME) if found else HOME + "/Documents"
    return folder if os.path.isdir(folder) else HOME


def files():
    places = [documents(), HOME + "/Downloads", HOME, *glob.glob("/run/media/*/*")]
    found = {os.path.realpath(p) for place in places for p in glob.glob(glob.escape(place) + "/muda-screens*.json")}
    out = [{"path": p, "name": os.path.basename(p), "when": int(os.path.getmtime(p))} for p in found if os.path.isfile(p)]
    return sorted(out, key=lambda f: -f["when"])


def hidden(data):
    """Keys of screens hold the serial: only their MD5 stays, enough to know the screen again"""
    keys = {k for part in ("displays", "known") for k in (data[part].get("screens") or {})}
    keys |= {k for place in data["known"].get("places") or [] for k in place.get("screens") or []}
    for each in (data["displays"].get("sets") or {}).values():
        keys |= set(each.get("screens") or {})
    text = json.dumps(data)
    for key in sorted(filter(None, keys), key=len, reverse=True):
        inner = json.dumps(key)[1:-1]
        text = text.replace(inner, "md5:" + hashlib.md5(key.encode()).hexdigest())
    return json.loads(text)


def export(hide):
    data = json.loads(sys.stdin.read(LARGEST))
    displays, known = data["displays"], data["known"]
    # States of this moment stay here
    for part in ("before", "panelOff"):
        displays.pop(part, None)
    out = {"what": "muda-screens", "version": 1, "displays": displays, "known": known}
    if hide:
        # Names of sound devices hold serials too
        known.pop("sound", None)
        known.pop("input", None)
        for place in known.get("places") or []:
            (place.get("set") or {}).pop("sound", None)
        out = hidden(out)
    base = os.path.join(documents(), time.strftime("muda-screens-%Y-%m-%d"))
    for n in range(1, 100):
        path = base + (f"-{n}" if n > 1 else "") + ".json"
        try:
            with open(path, "x") as f:  # never over another file
                json.dump(out, f, indent=2)
            return path
        except FileExistsError:
            continue
    raise OSError("Too many files with this name")


def number(value, low, high):
    return isinstance(value, (int, float)) and not isinstance(value, bool) and low <= value <= high


def fits(s):
    return isinstance(s, dict) and all(number(s.get(k), 1, 20000) for k in ("width", "height", "rate")) \
        and all(number(s.get(k), -100000, 100000) for k in ("x", "y")) and number(s.get("scale"), 0.25, 10) and s.get("transform") in range(8)


def table(value):
    return {str(k)[:300]: v for k, v in value.items() if k and isinstance(v, dict)} if isinstance(value, dict) else {}


def modes(value):
    """Keys go to Hyprland as the name of an output: only one screen, never a rule for all"""
    return {k: s for k, s in table(value).items() if fits(s) and re.fullmatch(r"desc:.*\w.*|md5:[0-9a-f]{32}|[A-Za-z]+(-[A-Za-z0-9]+)+", k)}


def take(path):
    data = json.loads(read(path) or "{}")
    if not isinstance(data, dict) or data.get("what") != "muda-screens":
        raise ValueError("This is not a file with known screens")
    if data.get("version") != 1:
        raise ValueError("This file comes from a newer version")
    d, k = data.get("displays"), data.get("known")
    d, k = d if isinstance(d, dict) else {}, k if isinstance(k, dict) else {}
    sets = {}
    for name, each in table(d.get("sets")).items():
        sets[name] = {"screens": modes(each.get("screens"))}
        if isinstance(each.get("main"), str):
            sets[name]["main"] = each["main"]
        if not sets[name]["screens"]:
            del sets[name]["screens"]
    places = [p for p in k.get("places") or [] if isinstance(p, dict) and isinstance(p.get("id"), str) and isinstance(p.get("name"), str)]
    for p in places:
        p["screens"] = [s for s in p.get("screens") or [] if isinstance(s, str)]
        p["set"] = p["set"] if isinstance(p.get("set"), dict) else {}
    return {"displays": {"screens": modes(d.get("screens")), "sets": sets},
            "known": {**{part: table(k.get(part)) for part in ("screens", "sets", "sound", "input")}, "places": places}}


def main(args):
    if args == ["look"]:
        return {"screens": screens(), "network": network(), "docks": docks()}
    if args == ["files"]:
        return {"files": files()}
    if len(args) == 2 and args[0] == "export":
        return {"path": export(args[1] == "1")}
    if len(args) == 2 and args[0] == "import":
        return take(args[1])
    raise ValueError(__doc__)


if __name__ == "__main__":
    try:
        print(json.dumps({"ok": True, **main(sys.argv[1:])}))
    except (OSError, ValueError, KeyError, AttributeError, TypeError) as e:
        print(json.dumps({"ok": False, "error": str(e)}))
