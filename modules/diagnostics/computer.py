#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# From: https://github.com/linuxhw/hw-probe and https://github.com/smxi/inxi (which parts are asked, not their code)
"""What works on this computer. Reads only, needs no root, sends nothing: `muda doctor --computer [--json]`.

  computer.py [--json]   { format, made, version, lines: [{ part, name, state, text }] }
                         state: fact, works, fault (does not work), unknown (cannot say)
  computer.py keep       the same list, and it stays for the ones below
  computer.py list       the one that stayed; looks when there is none
  computer.py heard yes|no   what the person says of the test sound goes into the list
  computer.py sound      the test sound: left, then right
  computer.py sticks     [{ path, name, size }] of the USB sticks a file can go to, never a disk inside or the Muda USB
  computer.py save home|PATH   the list as a text file there; { ok, path }
  computer.py send       the list to the address of the reports; { ok, id }
  computer.py fault      stdin { log, names }: the list and the log of the installer without what is private in them; { ok, text }
                         names: what was typed or belongs to the disks. The text stays for the two below, so what is shown is what goes
  computer.py save home|PATH fault
  computer.py send fault
  computer.py drawing    the name of the driver that draws, on its own because a broken driver ends the program that asks
"""
import array
import contextlib
import ctypes
import json
import math
import os
import re
import sys
import time
import unicodedata
import wave
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import diagnostics as d

SYS = Path("/sys")
SIGNS = {"fact": " ", "works": "+", "fault": "!", "unknown": "?"}
SOFTWARE = ("llvmpipe", "swrast", "softpipe", "kms_swrast")
SMBIOS_PORTABLE = {"8", "9", "10", "14", "30", "31", "32"}
PLACEHOLDER = re.compile(r"(?i)to be filled|default string|system (product|manufacturer|version)|not (applicable|specified)|^(o\.?e\.?m\.?|none|n/?a|x+|0+)$")
NEEDS_DRIVER = {"01": "Disk controller", "02": "Network card", "03": "Graphics card", "04": "Sound or video card", "0c03": "USB controller", "0d": "Wireless card"}
RUNS_WITHOUT = ("05", "06", "08", "0b", "0c05", "11", "13")
ERRORS = 5000
KERNEL_TELLS = r"error, dev \w+|remapped NVMe devices|Direct firmware load for"
SHOWN = 12
KEPT = d.STORE / "computer.json"
FAULT = d.STORE / "installer-fault.txt"
FAULT_BYTES = 48000
DISK_ID = re.compile(r"(?<![0-9A-Za-z-])[0-9A-F]{4}-[0-9A-F]{4}(?![0-9A-Za-z-])|(?<=\"id\": \")0x[0-9a-fA-F]+|(?<=\"id\":\")0x[0-9a-fA-F]+|(?<=identifier: )0x[0-9a-fA-F]+")
TONE = d.RUNTIME / "muda-test-sound.wav"
RATE = 48000
STICK_FORMATS = ("vfat", "exfat", "ntfs", "ext4", "btrfs")


def line(part, state, text, name=""):
    return {"part": part, "name": name, "state": state, "text": text}


def value(path):
    return d.read(path).strip()


def number(path):
    text = value(path)
    return int(text) if re.fullmatch(r"-?\d+", text) else None


def size(count):
    return f"{count / 1e12:.1f} TB" if count >= 1e12 else f"{count / 1e9:.0f} GB" if count >= 1e9 else f"{count / 1e6:.0f} MB"


def several(count, one, many=""):
    return f"{count} {one if count == 1 else many or one + 's'}"


def catalogue(kind):
    names, maker = {}, ""
    for entry in d.read(f"/usr/share/hwdata/{kind}.ids").splitlines():
        if entry.startswith("C "):
            break
        if found := re.match(r"([0-9a-f]{4})  (.+)", entry):
            maker = found[1]
            names[maker] = found[2]
        elif found := re.match(r"\t([0-9a-f]{4})  (.+)", entry):
            names[f"{maker}:{found[1]}"] = found[2]
    return names


def driver(device):
    link = device / "driver"
    return link.resolve().name if link.exists() else ""


def pci_devices():
    return [{"path": path.resolve(), "class": value(path / "class")[2:], "id": f"{value(path / 'vendor')[2:]}:{value(path / 'device')[2:]}", "driver": driver(path)}
            for path in sorted((SYS / "bus/pci/devices").glob("*"))]


def title(names, ident):
    maker = re.sub(r",? \(?(Inc|Corporation|Corp|Co|Ltd|Limited|Semiconductor|Technology)\b.*", "", names.get(ident[:4], ""))
    return f"{maker} {names.get(ident, 'unknown part')} [{ident}]".strip()


def part_of(device, names):
    """The name and the driver of what a network card, a radio or a disk hangs on"""
    device = device.resolve()
    for folder in (device, *device.parents):
        if (folder / "idVendor").exists():
            return title(names["usb"], f"{value(folder / 'idVendor')}:{value(folder / 'idProduct')}"), driver(device)
        if (folder / "vendor").exists() and (folder / "class").exists():
            return title(names["pci"], f"{value(folder / 'vendor')[2:]}:{value(folder / 'device')[2:]}"), driver(device)
    return "unknown part", driver(device)


def udev(device):
    return dict(entry[2:].split("=", 1) for entry in d.read(f"/run/udev/data/c{value(device / 'dev')}").splitlines() if entry.startswith("E:") and "=" in entry)


def machine(_):
    dmi = SYS / "class/dmi/id"
    told = [text for name in ("sys_vendor", "product_name", "product_version", "board_vendor", "board_name") if (text := value(dmi / name)) and not PLACEHOLDER.search(text)]
    yield line("Model", "fact", " / ".join(dict.fromkeys(plain_names(text) for text in told)) or "The maker did not write it down")
    yield line("Kind", "fact", "laptop or tablet" if portable() else "desktop")
    cpu = re.search(r"^model name\s*:\s*(.+)", d.read("/proc/cpuinfo"), re.M)
    yield line("Processor", "fact", f"{cpu[1] if cpu else os.uname().machine}, {several(os.cpu_count(), 'thread')}")
    total = re.search(r"MemTotal:\s*(\d+)", d.read("/proc/meminfo"))
    yield line("Memory", "fact", f"{int(total[1]) / 1048576:.1f} GB can be used" if total else "not told")
    yield line("System", "fact", f"Muda {d.VERSION}, Linux {os.uname().release}")
    yield line("Firmware", "fact", f"{'UEFI' if (SYS / 'firmware/efi').exists() else 'BIOS (old way of starting)'}, version {plain_names(value(dmi / 'bios_version')) or 'not told'}, {value(dmi / 'bios_date') or 'no date'}")
    yield line("Secure Boot", "fact", secure_boot())


def plain_names(text):
    for name in d.NAMES:
        text = name.sub("…", text)
    return text


def portable():
    return value(SYS / "class/dmi/id/chassis_type") in SMBIOS_PORTABLE


def secure_boot():
    for path in (SYS / "firmware/efi/efivars").glob("SecureBoot-*"):
        with contextlib.suppress(OSError):
            return "on" if path.read_bytes()[4:5] == b"\1" else "off"
    return "not there" if not (SYS / "firmware/efi").exists() else "not told"


def drawing():
    """https://registry.khronos.org/EGL/extensions/MESA/EGL_MESA_query_driver.txt"""
    surfaceless, vendor = 0x31DD, 0x3053
    egl = ctypes.CDLL("libEGL.so.1")
    egl.eglGetProcAddress.restype = ctypes.c_void_p
    egl.eglGetPlatformDisplay.restype = ctypes.c_void_p
    egl.eglGetPlatformDisplay.argtypes = [ctypes.c_uint, ctypes.c_void_p, ctypes.c_void_p]
    egl.eglInitialize.argtypes = [ctypes.c_void_p] * 3
    egl.eglQueryString.restype = ctypes.c_char_p
    egl.eglQueryString.argtypes = [ctypes.c_void_p, ctypes.c_int]
    display = egl.eglGetPlatformDisplay(surfaceless, None, None)
    if not display or not egl.eglInitialize(display, None, None):
        return ""
    ask = egl.eglGetProcAddress(b"eglGetDisplayDriverName")
    named = ctypes.CFUNCTYPE(ctypes.c_char_p, ctypes.c_void_p)(ask)(display) if ask else None
    return (named or egl.eglQueryString(display, vendor) or b"").decode(errors="replace")


def graphics(seen):
    cards = [p for p in seen["pci"] if p["class"].startswith("03")]
    for card in cards:
        if not card["driver"]:
            continue
        screens = sum(value(path) == "connected" for path in card["path"].glob("drm/card*/card*-*/status"))
        state, text = ("works", f"{several(screens, 'screen')} on it") if screens else ("unknown", "no screen on it")
        yield line("Graphics", state, f"driver {card['driver']}, {text}", title(seen["names"]["pci"], card["id"]))
    if not cards:
        yield line("Graphics", "unknown", "No graphics card on the usual bus")
    draws = d.run(sys.executable, "-B", __file__, "drawing").strip()
    if not draws:
        yield line("Drawing", "unknown", "The driver that draws did not answer")
    elif draws in SOFTWARE:
        yield line("Drawing", "fault", f"The processor draws, not the graphics card ({draws}): slow")
    else:
        yield line("Drawing", "works", f"The graphics card draws ({draws})")


def blocked(kind):
    for path in (SYS / "class/rfkill").glob("*"):
        if value(path / "type") == kind:
            if value(path / "hard") == "1":
                return "switched off by a switch or key of the computer"
            if value(path / "soft") == "1":
                return "switched off in the settings"
    return ""


def network(seen):
    told = dict(entry.split(":", 1) for entry in d.run("nmcli", "-t", "-f", "DEVICE,STATE", "device").splitlines() if ":" in entry)
    cards = [path for path in sorted((SYS / "class/net").glob("*")) if (path / "device").exists()]
    for path in cards:
        name, uses = part_of(path / "device", seen["names"])
        connected = told.get(path.name, "") == "connected"
        if (path / "wireless").exists() or (path / "phy80211").exists():
            yield wifi(path.name, connected, name, uses)
        elif value(path / "type") == "1":
            cable = value(path / "carrier") == "1"
            yield line("Cable network", "works" if connected and cable else "unknown", f"driver {uses}, {'connected' if connected and cable else 'cable is in, not connected' if cable else 'no cable is in it'}", name)
    for card in seen["pci"]:
        if card["class"].startswith("02") and card["driver"] and not any(card["path"] in (path / "device").resolve().parents or card["path"] == (path / "device").resolve() for path in cards):
            yield line("Wi-Fi" if card["class"].startswith("0280") else "Cable network", "fault", f"driver {card['driver']} is there, but it gives no network; often its firmware is missing", title(seen["names"]["pci"], card["id"]))


def wifi(device, connected, name, uses):
    networks = len({entry for entry in d.run("nmcli", "-t", "-f", "SSID", "device", "wifi", "list", "ifname", device, "--rescan", "no").splitlines() if entry})
    if connected or networks:
        return line("Wi-Fi", "works", f"driver {uses}, sees {several(networks, 'network')}{', connected' if connected else ''}", name)
    return line("Wi-Fi", "unknown", f"driver {uses}, {blocked('wlan') or 'sees no network; look again in a minute'}", name)


def bluetooth(seen):
    for path in sorted((SYS / "class/bluetooth").glob("hci*")):
        if ":" in path.name:
            continue
        name, uses = part_of(path / "device", seen["names"])
        powered = d.run("busctl", "--system", "--auto-start=no", "get-property", "org.bluez", f"/org/bluez/{path.name}", "org.bluez.Adapter1", "Powered").strip()
        if powered == "b true":
            yield line("Bluetooth", "works", f"driver {uses}, it is on and answers", name)
        else:
            yield line("Bluetooth", "unknown", f"driver {uses}, {blocked('bluetooth') or 'it is off' if powered else 'the Bluetooth service does not answer'}", name)


def sound_card(node, more):
    if not node.get("node.name", "").startswith("alsa_"):
        return "not a card of this computer"
    return d.hide(re.sub(r" Pro( \d+)?$", "", node.get("node.description", "")), more)


def sound(seen):
    try:
        nodes = [node["info"]["props"] for node in json.loads(d.run("pw-dump") or "[]") if node.get("type") == "PipeWire:Interface:Node" and (node.get("info") or {}).get("props")]
    except ValueError:
        nodes = []
    cards = len(list((SYS / "class/sound").glob("card*")))
    if not nodes:
        yield line("Sound", "unknown", f"The sound service does not answer; {several(cards, 'sound card')} there")
        return
    for part, kind, ask in (("Sound", "Audio/Sink", "listen"), ("Microphone", "Audio/Source", "speak")):
        found = [node for node in nodes if node.get("media.class") == kind and node.get("node.name") != "auto_null"]
        cards_with = Counter(sound_card(node, seen["private"]) for node in found)
        for name, ways in cards_with.items():
            yield line(part, "unknown", f"there, {ask}{f' ({ways} ways out)' if ways > 1 and part == 'Sound' else ''}", name)
        if not found:
            missing = part == "Sound" and cards or part == "Microphone" and portable()
            yield line(part, "fault" if missing else "unknown", "none found" + (f", with {several(cards, 'sound card')} there" if part == "Sound" else ""))


def inputs(_):
    found = Counter()
    for path in (SYS / "class/input").glob("event*"):
        if "/devices/virtual/" in str(path.resolve()):
            continue
        told = udev(path)
        for part, key in (("Touchpad", "ID_INPUT_TOUCHPAD"), ("Touch screen", "ID_INPUT_TOUCHSCREEN")):
            found[part] += told.get(key) == "1"
    if found["Touchpad"]:
        yield line("Touchpad", "unknown", "there, try it")
    elif portable():
        yield line("Touchpad", "fault", "none found")
    if found["Touch screen"]:
        yield line("Touch screen", "unknown", "there, try it")
    if lights := [path for path in (SYS / "class/leds").glob("*") if "kbd" in path.name]:
        yield line("Keyboard light", "unknown", f"there, {'on' if any(number(path / 'brightness') for path in lights) else 'off'}; try its key")


def cooling(_):
    speeds = [speed for path in (SYS / "class/hwmon").glob("hwmon*/fan*_input") if (speed := number(path)) is not None]
    turning = [speed for speed in speeds if speed > 0]
    if turning:
        yield line("Fans", "works", f"{several(len(turning), 'fan')} of {len(speeds)} turning, {', '.join(map(str, sorted(turning)))} rpm")
    else:
        yield line("Fans", "unknown", "all standing still" if speeds else "the computer does not tell their speed")


def power(_):
    batteries = [path for path in sorted((SYS / "class/power_supply").glob("*")) if value(path / "type") == "Battery" and value(path / "scope") != "Device"]
    for path in batteries:
        charge = number(path / "capacity")
        full, new = next(((number(path / f"{kind}_full"), number(path / f"{kind}_full_design")) for kind in ("energy", "charge") if (path / f"{kind}_full").exists()), (None, None))
        health = f", holds {min(100, round(100 * full / new))} % of what it did when new" if full and new else ""
        yield line("Battery", "unknown" if charge is None else "works", "there, but its charge is not told" if charge is None else f"{charge} %, {value(path / 'status').lower()}{health}")
    if not batteries and portable():
        yield line("Battery", "fault", "none found")
    panels = [path.name for path in (SYS / "class/backlight").glob("*")]
    if panels:
        yield line("Brightness", "unknown", f"can be set ({', '.join(sorted(panels))}); try its keys")
    elif portable():
        yield line("Brightness", "fault", "the brightness of the screen cannot be set")
    kinds = value(SYS / "power/mem_sleep")
    if "mem" in value(SYS / "power/state").split() and kinds:
        yield line("Sleep", "unknown", f"offered: {'deep sleep' if 'deep' in kinds else 'light sleep only'}; not tried")
    else:
        yield line("Sleep", "fault", "the computer does not offer it")


def disk_kind(path):
    where = str(path.resolve())
    if "/usb" in where:
        return "USB"
    if path.name.startswith("nvme"):
        return "SSD (NVMe)"
    if path.name.startswith("mmcblk"):
        return "memory card or eMMC"
    return "hard disk" if value(path / "queue/rotational") == "1" else "SSD"


def disks(seen):
    broken = {}
    for when, name in re.findall(r"^(\S+) .*error, dev (\w+)", seen["kernel"], re.M):
        broken.setdefault(name, []).append(when[:16].replace("T", " "))
    own = 0
    for path in sorted((SYS / "block").glob("*")):
        room = (number(path / "size") or 0) * 512
        if "/devices/virtual/" in str(path.resolve()) or not room or re.search(r"boot\d|rpmb|^sr\d", path.name):
            continue
        kind = disk_kind(path)
        own += kind != "USB"
        faults = broken.get(path.name, [])
        was_read = not value(path / "stat").startswith("0 ")
        state, text = ("fault", f"{several(len(faults), 'error')} while reading or writing, the first {min(faults)}, the last {max(faults)}: save what is on it") if faults else ("works", "is read") if was_read else ("unknown", "nothing was read from it yet")
        yield line("Disk", state, f"{size(room)}, {text}", f"{kind}, {path.name}")
    hidden = re.search(r"Found (\d+) remapped NVMe devices", seen["kernel"])
    raid = [card for card in seen["pci"] if card["class"].startswith("0104")]
    if hidden or raid and not own:
        yield line("Hidden disks", "fault", "The firmware hides disks. In its setup change RAID, RST or VMD to AHCI; an installed Windows must be prepared for that first")
    elif raid:
        yield line("Disk controller", "unknown", f"It is set to RAID or VMD (driver {', '.join(sorted({card['driver'] or 'none' for card in raid}))}): more disks may be hidden")
    if not own:
        yield line("Disk", "fault", "No disk inside the computer was found")


def without_driver(seen):
    names = seen["names"]
    for card in seen["pci"]:
        kind = card["class"]
        if card["driver"] or kind.startswith(RUNS_WITHOUT):
            continue
        need = next((text for code, text in NEEDS_DRIVER.items() if kind.startswith(code)), "")
        yield line("Without a driver", "fault" if need else "unknown", need or "nobody knows whether it needs one", title(names["pci"], card["id"]))
    for path in sorted((SYS / "bus/usb/devices").glob("*")):
        faces = [face for face in path.glob(f"{path.name}:*") if face.is_dir()]
        if faces and not any(driver(face) for face in faces):
            yield line("Without a driver", "unknown", "USB; some work through a program, such as fingerprint readers", title(names["usb"], f"{value(path / 'idVendor')}:{value(path / 'idProduct')}"))
    for path in sorted((SYS / "bus/i2c/devices").glob("i2c-*:*")):
        if not driver(path):
            yield line("Without a driver", "unknown", "built in; often a touchpad, a touch screen or a sensor", path.name.removeprefix("i2c-"))
    if missing := sorted(set(re.findall(r"Direct firmware load for (\S+) failed", seen["kernel"]))):
        yield line("Firmware not found", "unknown", f"{', '.join(missing[:SHOWN])}; a driver often asks for several and needs one")


def absent(lines):
    there = {entry["part"] for entry in lines}
    gone = [part for part in ("Wi-Fi", "Cable network", "Bluetooth", "Touchpad", "Keyboard light", "Battery", "Brightness") if part not in there]
    return [line("Not found", "unknown", f"{', '.join(gone)}: right if this computer has none")] if gone else []


def journal(*what):
    return d.run("journalctl", "-b", "-q", "--no-pager", "-n", str(ERRORS), *what)


def first_errors(text, more):
    """The same words with other numbers are the same error"""
    count, sample = Counter(), {}
    for entry in text.splitlines():
        with contextlib.suppress(ValueError):
            told = json.loads(entry)
            message = told.get("MESSAGE")
            if isinstance(message, str) and message.strip():
                who = d.scrub(told.get("SYSLOG_IDENTIFIER") or "?")
                said = d.scrub(d.hide(message.strip().splitlines()[0], more))
                same = re.sub(r"[0-9a-f]*\d[0-9a-f]*", "", f"{who} {said}")
                count[same] += 1
                sample.setdefault(same, (who, said))
    return [(*sample[same], times) for same, times in count.most_common()]


def errors(seen):
    if not seen["readable"]:
        yield line("Errors", "unknown", "The journal of this start cannot be read")
        return
    found = first_errors(seen["errors"], seen["private"])
    for who, said, times in found[:SHOWN]:
        yield line("Error", "fact", f"{said}{f' ({times} times)' if times > 1 else ''}", who)
    if len(found) > SHOWN:
        yield line("Error", "fact", f"and {len(found) - SHOWN} more kinds")
    if not found:
        yield line("Errors", "works", "none since the start")


PARTS = (machine, graphics, network, bluetooth, sound, inputs, cooling, power, disks, without_driver, errors)


def look():
    with ThreadPoolExecutor() as pool:
        asked = {"pci": pool.submit(pci_devices), "private": pool.submit(d.private), "kernel": pool.submit(journal, "-k", "-o", "short-iso", "-g", KERNEL_TELLS), "readable": pool.submit(journal, "-k", "-o", "cat", "-n", "1"),
                 "errors": pool.submit(journal, "-p", "3", "-o", "json", "--output-fields=MESSAGE,SYSLOG_IDENTIFIER")}
        names = {kind: pool.submit(catalogue, kind) for kind in ("pci", "usb")}
        seen = {**{key: job.result() for key, job in asked.items()}, "names": {kind: job.result() for kind, job in names.items()}}
        lines = [entry for found in pool.map(lambda part: list(part(seen)), PARTS) for entry in found]
    return {"format": 1, "made": time.strftime("%Y-%m-%d %H:%M"), "version": d.VERSION, "lines": lines + absent(lines)}


def as_text(told):
    lines = told["lines"]
    faults = list(dict.fromkeys(entry["part"] for entry in lines if entry["state"] == "fault"))
    head = [f"This computer, {told['made']}", f"Does not work: {', '.join(faults)}" if faults else "Nothing was found that does not work", "+ works   ! does not   ? cannot say, try it yourself", ""]
    return "\n".join(head + [f"{SIGNS[e['state']]} {e['part']:<18}{': '.join(filter(None, (e['name'], e['text'])))}" for e in lines])


def keep(told):
    d.write(KEPT, told)
    return told


def kept():
    return d.load(KEPT, {}) or keep(look())


def heard(yes):
    told = kept()
    answer = line("Test sound", "works" if yes else "fault", "a person heard it" if yes else "a person did not hear it")
    return keep({**told, "lines": [entry for entry in told["lines"] if entry["part"] != "Test sound"] + [answer]})


def play():
    side = [int(9000 * math.sin(2 * math.pi * 523 * i / RATE) * min(1, i / 2400, (RATE - i) / 2400)) for i in range(RATE)]
    frames = array.array("h", [value for tone in side for value in (tone, 0)] + [value for tone in side for value in (0, tone)])
    with wave.open(str(TONE), "wb") as file:
        file.setparams((2, 2, RATE, 0, "NONE", ""))
        file.writeframes(frames.tobytes())
    done = d.subprocess.run(["pw-play", str(TONE)], capture_output=True, timeout=10, check=False).returncode
    TONE.unlink()
    if done:
        raise OSError(0, "The sound could not be played")
    return {}


def ventoy_twin(part):
    """Ventoy keeps the partition of its images busy and gives it this second name, the only one that can be mounted: ventoy_iso_part_dm_cmd in its ventoy-hook-lib.sh"""
    return next((held for held in part.get("children", []) if held["name"] == "VentoyPart"), part)


def partitions():
    """Asks what udev knows; no disk is read"""
    asked = json.loads(d.run("lsblk", "-J", "-b", "-o", "NAME,PATH,TRAN,FSTYPE,LABEL,SIZE,MOUNTPOINTS,RO") or "{}")
    for disk in asked.get("blockdevices", []):
        inside = [disk, *disk.get("children", [])]
        if disk.get("tran") == "usb" and not any(part["fstype"] == "iso9660" for part in inside):
            yield from (part for part in map(ventoy_twin, inside) if part["fstype"] in STICK_FORMATS and not part["ro"] and part["label"] != "VTOYEFI")


def sticks():
    return [{"path": part["path"], "name": part["label"] or "USB", "size": size(part["size"])} for part in partitions()]


def mounted(path):
    return next((place for part in partitions() if part["path"] == path for place in part["mountpoints"] if place), "")


def new_file(folder, text):
    name = f"muda-computer-{time.strftime('%Y-%m-%d-%H%M%S')}.txt"
    with open(Path(folder) / name, "x", encoding="utf-8") as file:
        file.write(text)
        file.flush()
        os.fsync(file.fileno())
    return str(Path(folder) / name)


def save(where, text):
    if where == "home":
        return {"path": new_file(d.HOME, text)}
    if where not in [stick["path"] for stick in sticks()]:
        raise OSError(0, "This USB stick is not there any more")
    there = mounted(where)
    if not there:
        d.run("udisksctl", "mount", "--no-user-interaction", "-b", where)
    place = mounted(where)
    if not place:
        raise OSError(0, "This USB stick cannot be opened")
    try:
        return {"path": new_file(place, text)}
    finally:
        if not there:
            d.run("udisksctl", "unmount", "--no-user-interaction", "-b", where)


def send(text):
    ident = os.urandom(4).hex()
    body = json.dumps({"format": 1, "number": ident, "made": time.strftime("%Y-%m-%d %H:%M"), "kind": "computer", "text": text}, ensure_ascii=False, indent=2)
    d.send({"id": ident, "body": body})
    return {"id": ident}


def plain(name):
    return unicodedata.normalize("NFKD", name).encode("ascii", "ignore").decode()


def spellings(names):
    """Also in a longer word that _ or - holds together, as a serial number in the name of a disk, and as muda-install makes a user of it"""
    found = {piece for name in names for whole in (name, plain(name), *name.replace("_", " ").split("/")) for piece in (whole, whole.replace(" ", ""), *re.split(r"[\s/]+", whole))}
    found |= {re.sub(r"[^a-z0-9]", "", plain(piece).lower())[:31] for piece in found}
    return [re.compile(rf"(?<![^\W_]){re.escape(piece)}1?(?![^\W_])", re.I) for piece in sorted(found, key=len, reverse=True) if len(piece) > 1]


def without_names(log, names, more):
    typed = spellings(names)
    for entry in log.splitlines():
        for name in typed:
            entry = name.sub("…", entry)
        yield d.hide(DISK_ID.sub("…", entry), more)[:300]


def newest(lines, room):
    kept_lines = []
    for entry in reversed(lines):
        room -= len(entry.encode()) + 1
        if room < 0:
            break
        kept_lines.append(entry)
    return kept_lines[::-1]


def fault(asked):
    names = [str(name).strip() for name in asked.get("names", []) if name]
    head = as_text(kept()) + "\n\nThe log of the installer\n"
    lines = list(without_names(str(asked.get("log") or "There is none"), names, d.private()))
    text = head + "\n".join(newest(lines, FAULT_BYTES - len(head.encode()))) + "\n"
    FAULT.parent.mkdir(parents=True, exist_ok=True)
    FAULT.unlink(missing_ok=True)
    with open(os.open(FAULT, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "w", encoding="utf-8") as file:
        file.write(text)
    return {"text": text}


ACTIONS = {
    ("list",): kept,
    ("fault",): lambda: fault(json.load(sys.stdin)),
    ("send", "fault"): lambda: send(FAULT.read_text(encoding="utf-8")),
    ("keep",): lambda: keep(look()),
    ("heard", "yes"): lambda: heard(True),
    ("heard", "no"): lambda: heard(False),
    ("sound",): play,
    ("sticks",): lambda: {"sticks": sticks()},
    ("send",): lambda: send(as_text(kept())),
}


def main(args):
    if args == ["drawing"]:
        print(drawing())
        return 0
    os.environ["LC_ALL"] = "C.UTF-8"
    if args == []:
        print(as_text(look()))
        return 0
    if args == ["--json"]:
        print(json.dumps(look(), ensure_ascii=False))
        return 0
    action = ACTIONS.get(tuple(args))
    if args[0] == "save" and len(args) == 2:
        action = lambda: save(args[1], as_text(kept()) + "\n")
    elif args[0] == "save" and args[2:] == ["fault"]:
        action = lambda: save(args[1], FAULT.read_text(encoding="utf-8"))
    if not action:
        print(__doc__, file=sys.stderr)
        return 2
    try:
        print(json.dumps({"ok": True, **action()}, ensure_ascii=False))
        return 0
    except OSError as problem:
        print(json.dumps({"ok": False, "error": problem.strerror or "It did not work"}))
        return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
