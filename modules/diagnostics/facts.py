# SPDX-License-Identifier: GPL-3.0-or-later
# New: looked at computer.py, reports.py and diagnostics.py, which each read the cards, their drivers and the names of the maker
"""What is known of this computer, and whether it may leave it. A new fact is one line in FACTS.

  NOWHERE    diagnostics.hide() takes it out of every text that somebody may get
  BY_HAND    in a report that a person sees and sends or saves
  BY_ITSELF  in a report of reports.py too, which lets through only what fits its FIELDS
"""
import contextlib
import getpass
import glob
import json
import os
import pwd
import re
import subprocess
from pathlib import Path
from typing import Callable, NamedTuple

NOWHERE, BY_HAND, BY_ITSELF = "nowhere", "by hand", "by itself"
HERE = Path(__file__).resolve().parent
VERSION = HERE.parents[1].name if HERE.parents[2].name == "releases" else "dev"
SYS = Path("/sys")
DMI = SYS / "class/dmi/id"
MAKER_NAMES = ("sys_vendor", "product_name", "product_version", "board_vendor", "board_name")
NOT_FILLED_IN = re.compile(r"(?i)to be filled|default string|system (product|manufacturer|version)|not (applicable|specified)|^(o\.?e\.?m\.?|none|n/?a|x+|0+)$")
NEEDS_DRIVER = {"01": "Disk controller", "02": "Network card", "03": "Graphics card", "04": "Sound or video card", "0c03": "USB controller", "0d": "Wireless card"}
RUNS_WITHOUT = ("05", "06", "08", "0b", "0c05", "11", "13")


def read(path, limit=-1):
    try:
        with open(path, encoding="utf-8", errors="replace") as file:
            return file.read(limit)
    except OSError:
        return ""


def value(path):
    return read(path).strip()


def run(*command):
    try:
        return subprocess.run(command, capture_output=True, text=True, errors="replace", timeout=10, check=False).stdout
    except (OSError, subprocess.TimeoutExpired):
        return ""


def first_line(*command):
    return (run(*command).splitlines() or ["unknown"])[0]


def names_of(account):
    full = account.pw_gecos.split(",")[0]
    return [account.pw_name, full, *(part for part in full.split() if len(part) > 3)]


def people():
    names = [getpass.getuser(), os.uname().nodename]
    with contextlib.suppress(KeyError):
        names += names_of(pwd.getpwuid(os.getuid()))
    return names


def other_people():
    return [name for account in pwd.getpwall() if 1000 <= account.pw_uid < 60000 for name in names_of(account)]


def spoken_name():
    return re.findall(r'^PRETTY_HOSTNAME="?([^"\n]+)', read("/etc/machine-info"), re.M)


def network_names(shown):
    """Of `nmcli -t connection show`: names, those of the Wi-Fi itself and where a VPN leads"""
    names = []
    for line in shown.splitlines():
        key, _, text = line.partition(":")
        text = re.sub(r"\\(.)", r"\1", text)
        if key == "vpn.data":
            names += [host.rpartition(":")[0] or host for host in re.findall(r"(?:^|, )(?:gateway|remote|address|host|server) = ([^,\s]+)", text)]
            names += re.findall(r"(?:^|, )(?:Xauth )?user(?:name)? = ([^,]+)", text)
        elif text != "lo":
            names.append(text)
    return names


def networks():
    saved = run("nmcli", "-g", "UUID", "connection", "show").split()
    return network_names(run("nmcli", "-t", "-f", "connection.id,802-11-wireless.ssid,vpn.user-name,vpn.data", "connection", "show", *saved)) if saved else []


def bluetooth_names(answer):
    """Of GetManagedObjects of BlueZ"""
    with contextlib.suppress(ValueError, KeyError, TypeError, IndexError, AttributeError):
        return [part[name]["data"] for thing in json.loads(answer)["data"][0].values() if (part := thing.get("org.bluez.Device1")) for name in ("Name", "Alias") if name in part]
    return []


def devices():
    known = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "kdeconnect"
    phones = [name for file in ("config", "trusted_devices") for name in re.findall(r"^name=(.+)$", read(known / file), re.M)]
    return phones + bluetooth_names(run("busctl", "--system", "--auto-start=no", "--json=short", "call", "org.bluez", "/", "org.freedesktop.DBus.ObjectManager", "GetManagedObjects"))


def values(*places):
    return [value(path) for place in places for path in glob.glob(place)]


def serials():
    """Those of USB devices and disks can be a plain "0001", which would also take numbers out of every text"""
    long = values("/sys/class/nvme/*/serial", "/sys/bus/usb/devices/*/serial")
    long += [number for path in glob.glob("/run/udev/data/b*") for number in re.findall(r"^E:ID_SERIAL_SHORT=(.+)$", read(path), re.M)]
    found = values("/sys/class/dmi/id/*_serial", "/sys/class/power_supply/*/serial_number") + [number for number in long if re.search(r"\w{5}", number)]
    with contextlib.suppress(ValueError, TypeError):
        found += [str(screen.get("serial") or "") for screen in json.loads(run("hyprctl", "-j", "monitors", "all"))]
    return found


def maker():
    return {name: value(DMI / name) for name in MAKER_NAMES}


def driver(device):
    link = device / "driver"
    return link.resolve().name if link.exists() else ""


def pci_devices():
    return [{"path": path.resolve(), "class": value(path / "class")[2:], "id": f"{value(path / 'vendor')[2:]}:{value(path / 'device')[2:]}", "driver": driver(path)}
            for path in sorted((SYS / "bus/pci/devices").glob("*"))]


def without_driver(cards):
    """[(card, what it is or "")] of those that may need one"""
    return [(card, next((name for code, name in NEEDS_DRIVER.items() if card["class"].startswith(code)), ""))
            for card in cards if not card["driver"] and not card["class"].startswith(RUNS_WITHOUT)]


def chip(bus, ident, uses):
    module = uses and (SYS / "module" / uses.replace("-", "_")).exists()
    return f"{bus} {ident}{f' {uses}' if module else ''}"


def pci_chips(kind):
    return [chip("pci", card["id"], card["driver"]) for card in pci_devices() if card["class"].startswith(kind)]


def graphics():
    return pci_chips("03")


def wifi():
    faces = [(path.parent / "device").resolve() for path in (SYS / "class/net").glob("*/phy80211")]
    return pci_chips("0280") + [chip("usb", f"{value(face.parent / 'idVendor')}:{value(face.parent / 'idProduct')}", driver(face)) for face in faces if (face.parent / "idVendor").exists()]


class Fact(NamedTuple):
    leaves: str
    read: Callable


FACTS = {
    "people": Fact(NOWHERE, people),
    "other people": Fact(NOWHERE, other_people),
    "spoken name": Fact(NOWHERE, spoken_name),
    "networks": Fact(NOWHERE, networks),
    "devices": Fact(NOWHERE, devices),
    "serials": Fact(NOWHERE, serials),
    "Version": Fact(BY_HAND, lambda: VERSION),
    "Hyprland": Fact(BY_HAND, lambda: first_line("Hyprland", "--version")[:60]),
    "Shell": Fact(BY_HAND, lambda: first_line("qs", "--version")[:80]),
    "Kernel": Fact(BY_HAND, lambda: os.uname().release),
    "Graphics": Fact(BY_HAND, lambda: ", ".join(graphics()) or "unknown"),
    "maker": Fact(BY_ITSELF, maker),
    "graphics": Fact(BY_ITSELF, graphics),
    "wifi": Fact(BY_ITSELF, wifi),
}


def told(leaves):
    return {name: fact.read() for name, fact in FACTS.items() if fact.leaves == leaves}
