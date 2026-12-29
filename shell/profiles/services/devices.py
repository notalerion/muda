#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Drives that can be taken out, and what this computer is made of.

  devices.py drives         JSON: { ok, drives: [{ id, name, usb, volumes: [{ device, label, fs, size, mount, locked }] }] }
  devices.py mount DEVICE   mounts a file system for the user: { ok, path }
  devices.py eject ID       unmounts all of a drive and switches it off: { ok, error }
  devices.py tree           JSON: { ok, computer, groups: [{ kind, devices: [{ name, driver, maker, place, bus }] }] }

UDisks2 over D-Bus (busctl) and the udev database. It reads, mounts and unmounts; it never formats
or writes to a drive. The permission question, if there is one, is polkit's.
Same file in shell/profiles/services and prototype/profiles/services.
"""

import json
import os
import pathlib
import re
import subprocess
import sys

U = "org.freedesktop.UDisks2"
ROOT = "/org/freedesktop/UDisks2"
SYSTEM = {"/", "/boot", "/boot/efi", "/efi", "/home", "/usr", "/var"}


def bus(path, interface, method, *args):
    done = subprocess.run(["busctl", "--json=short", "--system", "--timeout=120", "call", U, path, interface, method, *args],
                          capture_output=True, text=True)
    if done.returncode:
        raise OSError(done.stderr.strip().removeprefix("Call failed: ") or "UDisks2 does not answer")
    return json.loads(done.stdout)["data"] if done.stdout.strip() else None


def text(value):
    """A path comes as numbers with a zero at the end."""
    return os.fsdecode(bytes(value)).rstrip("\0") if isinstance(value, list) else str(value or "")


def objects():
    found = bus(ROOT, "org.freedesktop.DBus.ObjectManager", "GetManagedObjects")[0]
    return {path: {name.removeprefix(U + "."): {k: v["data"] for k, v in props.items()} for name, props in parts.items()}
            for path, parts in found.items()}


def drives():
    every = objects()
    out = []
    for path, parts in sorted(every.items()):
        drive = parts.get("Drive")
        if not drive or not (drive["Removable"] or drive["ConnectionBus"] in ("usb", "sdio")):
            continue
        volumes, system = [], False
        for own, block in sorted(every.items()):
            b = block.get("Block")
            if not b or b["Drive"] != path or b["HintIgnore"]:
                continue
            if b["HintSystem"] and drive["ConnectionBus"] not in ("usb", "sdio"):
                continue
            locked = "Encrypted" in block
            if locked:
                # Opened: the file system is on another device
                clear = next((o for o in every.values() if o.get("Block", {}).get("CryptoBackingDevice") == own), None)
                block, b, locked = (clear, clear["Block"], False) if clear else (block, b, True)
            if "Filesystem" not in block and not locked:
                continue
            mounts = [text(m) for m in block.get("Filesystem", {}).get("MountPoints", [])]
            volumes.append({"device": text(b["PreferredDevice"]), "label": b["IdLabel"], "fs": b["IdType"], "size": b["Size"],
                            "mount": mounts[0] if mounts else "", "locked": locked})
            system = system or bool(SYSTEM.intersection(mounts))
        # An empty card reader is not a drive to take out. Nor is the disk this system runs from
        if not volumes or system:
            continue
        out.append({"id": path, "name": " ".join(f"{drive['Vendor']} {drive['Model']}".split()) or "USB",
                    "usb": drive["ConnectionBus"] == "usb", "volumes": volumes})
    return {"ok": True, "drives": out}


def block_of(device):
    if not re.fullmatch(r"/dev/[\w./+:-]+", device):
        raise OSError("Not a drive")
    return f"{ROOT}/block_devices/" + re.sub(r"[^A-Za-z0-9]", lambda c: f"_{ord(c[0]):02x}", os.path.basename(os.path.realpath(device)))


def mount(device):
    return {"ok": True, "path": bus(block_of(device), U + ".Filesystem", "Mount", "a{sv}", "0")[0]}


def eject(drive):
    # Only what the list offers, never the disk the system is on
    mine = next((d for d in drives()["drives"] if d["id"] == drive), None)
    if not mine:
        raise OSError("This drive is not there any more")
    every = objects()
    for path, parts in every.items():
        b = parts.get("Block")
        if not b:
            continue
        behind = b["CryptoBackingDevice"]
        if every.get(behind, {}).get("Block", b)["Drive"] != drive:
            continue
        if parts.get("Filesystem", {}).get("MountPoints"):
            bus(path, U + ".Filesystem", "Unmount", "a{sv}", "0")
    for path, parts in every.items():
        if parts.get("Block", {}).get("Drive") == drive and parts.get("Encrypted", {}).get("CleartextDevice", "/") != "/":
            bus(path, U + ".Encrypted", "Lock", "a{sv}", "0")
    has = every[drive]["Drive"]
    # Some readers can do neither; unmounted is safe enough
    if has["CanPowerOff"]:
        bus(drive, U + ".Drive", "PowerOff", "a{sv}", "0")
    elif has["Ejectable"]:
        bus(drive, U + ".Drive", "Eject", "a{sv}", "0")
    return {"ok": True}


# ---- Device page ----

PCI = {"01": "storage", "02": "network", "03": "display", "04": "sound", "0c03": "usb", "06": "system", "05": "system",
       "08": "system", "0c": "system", "11": "system", "0b": "system", "0d": "network", "10": "system"}
ORDER = ["sound", "battery", "bluetooth", "camera", "disk", "display", "hid", "keyboard", "mouse", "monitor", "network",
         "printer", "processor", "storage", "system", "usb"]


def udev():
    done = subprocess.run(["udevadm", "info", "--export-db"], capture_output=True, text=True, errors="replace")
    for part in done.stdout.split("\n\n"):
        yield dict(line[3:].split("=", 1) for line in part.split("\n") if line.startswith("E: ") and "=" in line)


def read(path):
    try:
        return pathlib.Path(path).read_text(errors="replace").strip()
    except OSError:
        return ""


def driver_of(path):
    """The driver of a device, or of the one it hangs on."""
    at = pathlib.Path("/sys" + path)
    while len(at.parts) > 3:
        if (at / "driver").exists():
            return (at / "driver").resolve().name
        at = at.parent
    return ""


def usb_driver(path):
    """A USB device is run by the drivers of its parts."""
    found = {(d.resolve().name) for d in pathlib.Path("/sys" + path).glob("*:*/driver")}
    return ", ".join(sorted(found))


def monitor_name(edid):
    for at in range(54, min(len(edid), 126), 18):
        if edid[at:at + 4] == b"\0\0\0\xfc":
            return edid[at + 5:at + 18].decode("ascii", "replace").strip()
    return ""


def tree():
    groups = {}

    def add(kind, name, driver="", maker="", place="", bus=""):
        name = " ".join(str(name).replace("_", " ").replace('"', "").split())
        entry = {"name": name, "driver": driver, "maker": maker, "place": place, "bus": bus}
        if name and entry not in groups.setdefault(kind, []):
            groups[kind].append(entry)

    for d in udev():
        path, sub = d.get("DEVPATH", ""), d.get("SUBSYSTEM", "")
        name = d.get("ID_MODEL_FROM_DATABASE") or d.get("ID_MODEL", "")
        maker = d.get("ID_VENDOR_FROM_DATABASE") or d.get("ID_VENDOR", "").replace("_", " ")
        if sub == "pci":
            code = d.get("PCI_CLASS", "").zfill(6).lower()
            add(PCI.get(code[:4]) or PCI.get(code[:2], "system"), name or f"PCI {d.get('PCI_ID', '')}", d.get("DRIVER", ""), maker, d.get("PCI_SLOT_NAME", ""), "PCI")
        elif sub == "usb" and d.get("DEVTYPE") == "usb_device":
            kind = "printer" if ":0701" in d.get("ID_USB_INTERFACES", "") else "bluetooth" if ":e00101:" in d.get("ID_USB_INTERFACES", "") else "camera" if ":0e01" in d.get("ID_USB_INTERFACES", "") else "usb"
            own = d.get("ID_MODEL", "")
            add(kind, name if re.fullmatch(r"[0-9a-f]{4}", own) else own, usb_driver(path), maker, path.rsplit("/", 1)[-1], "USB")
        elif sub == "block" and d.get("DEVTYPE") == "disk" and "/virtual/" not in path:
            add("disk", d.get("ID_MODEL", "") or d.get("DEVNAME", ""), driver_of(path), "", d.get("DEVNAME", ""), d.get("ID_BUS", ""))
        elif sub == "input" and "NAME" in d and ("/virtual/" not in path or "/uhid/" in path): # uhid: Bluetooth
            kind = "mouse" if d.get("ID_INPUT_MOUSE") or d.get("ID_INPUT_TOUCHPAD") else "keyboard" if d.get("ID_INPUT_KEYBOARD") else "hid" if d.get("ID_INPUT_TABLET") or d.get("ID_INPUT_JOYSTICK") or d.get("ID_INPUT_TOUCHSCREEN") else ""
            if kind:
                add(kind, d["NAME"], driver_of(path), "", path.split("/")[-1], d.get("ID_BUS", ""))
        elif sub == "net" and "/virtual/" not in path and not d.get("ID_PCI_CLASS_FROM_DATABASE"):
            add("network", name or d.get("INTERFACE", ""), driver_of(path), maker, d.get("INTERFACE", ""), d.get("ID_BUS", ""))
        elif sub == "power_supply" and d.get("POWER_SUPPLY_TYPE") == "Battery":
            add("battery", d.get("POWER_SUPPLY_MODEL_NAME") or d.get("POWER_SUPPLY_NAME", ""), driver_of(path), d.get("POWER_SUPPLY_MANUFACTURER", ""))
    for edid in sorted(pathlib.Path("/sys/class/drm").glob("card*-*/edid")):
        try:
            data = edid.read_bytes()
        except OSError:
            data = b""
        if data:
            place = edid.parent.name.split("-", 1)[1]
            add("monitor", monitor_name(data) or place, "", "", place)
    names = re.findall(r"^(?:model name|Model)\s*:\s*(.+)$", read("/proc/cpuinfo"), re.M)
    for name in dict.fromkeys(names):
        add("processor", f"{name} ({names.count(name)}×)" if names.count(name) > 1 else name, read("/sys/devices/system/cpu/cpufreq/policy0/scaling_driver"))
    computer = " ".join(filter(None, [read("/sys/class/dmi/id/sys_vendor"), read("/sys/class/dmi/id/product_name")]))
    return {"ok": True, "computer": computer or os.uname().nodename,
            "groups": [{"kind": k, "devices": sorted(groups[k], key=lambda e: e["name"].lower())} for k in ORDER if groups.get(k)]}


if __name__ == "__main__":
    try:
        said = {"drives": drives, "mount": mount, "eject": eject, "tree": tree}[sys.argv[1]](*sys.argv[2:])
    except (OSError, ValueError, KeyError, TypeError, IndexError) as error:
        said = {"ok": False, "error": str(error)}
    print(json.dumps(said))
