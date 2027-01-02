#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# New: looked at KDE's KUserFeedback, Ubuntu's apport and hw-probe: all send free text or an id of the computer. Sending, the
# box and the switch are diagnostics.py; here is only what may go out by itself. No id either: `first` in a fault counts the computers.
"""Reports that go by themselves. FIELDS is all that can be in one: what does not fit is not sent and not taken in.
Every fault of ours in the book (diagnostics.py) goes: FAULT is all that can be told of one, many go in one message of the kind
`faults`. At once when it is the first of its kind in this version on this computer, after that its count once a day,
in a message of its own that does not say which computer it is.

  reports.py read              { ok, send, told, sent: [{ id, made, sent, body }], waiting }
  reports.py switch on|off     off: nothing goes out, and what waits is thrown away
  reports.py told              a person has seen the sentence with the switch; before that nothing goes out. The sentence has a
                               number, SENTENCE: who agreed to an older one is asked once more, and what is new in it (SINCE_SENTENCE) waits till then
  reports.py failed            stdin { step, place, program, code, error, mode, minutes }: an installation; { ok, id, sent, body }
  reports.py go                sends what waits

STATE/muda/reports/waiting/ID.json   the bytes that will go out; in sent/ the bytes that went
STATE/muda/reports/ledger.json       { format, days: { day: tries }, seen: { fault: time }, wait: seconds, next: time,
                                       faults: { key: { version, fault, times: not told yet, told: time or 0 } } }
SYSTEM/install.json                  written by muda-install: { format, minutes, missing, mode, send }
SYSTEM/finished.json                 written by muda-finish, what came after the installation: { format, t, ok, cause, minutes, missing, restart, boot }
SYSTEM/reports/ID.json               reports of installations that failed before, on a computer without a network
"""
import contextlib
import hashlib
import json
import os
import re
import sys
import time
from pathlib import Path

import diagnostics as d
import facts

BASE = d.STATE / "reports"
WAITING, SENT, LEDGER = BASE / "waiting", BASE / "sent", BASE / "ledger.json"
SYSTEM = Path("/var/lib/muda")
TREE = d.HERE.parents[1]
INBOX = d.STATE / "inbox" / "auto"
ON_AS_IT_COMES = True
A_DAY, SAME, BYTES, KEEP = 40, 7 * 86400, 3600, 100  # why: 250 a day from one address, https://docs.ntfy.sh/publish/#limitations
FROM_INSTALLER, FAULTS_KEPT, IN_ONE = 5, 400, 40
HOUR, LONGEST = 3600, 86400
IN_THE_INBOX = 5000

KINDS = ("crash", "safe", "gpu", "module", "update", "unit", "style", "installed", "not installed", "programs", "finished", "not finished", "slow", "faults", "vitals")
VITALS_SLOTS = ("Start", "quickSettings", "notifications", "power", "altTab", "taskView", "widgets", "clipboard", "emoji", "layouts", "screenshot", "recorder", "wallpaper")
BOTTLENECKS = ("none", "cpu", "ram", "io")
FAULT_KINDS = ("shell", "crash", "safe", "gpu", "module", "update", "unit", "style", "programs", "slow", "config")
SENTENCE = 3
SINCE_SENTENCE = {"programs": 2, "finished": 2, "not finished": 2, "slow": 2, "shell": 3, "config": 3}
STYLES = ("windows", "nothing", "default", "other")
MAKERS = ("Acer", "Alienware", "Apple", "ASRock", "ASUS", "AZW", "Biostar", "Chuwi", "Clevo", "Colorful", "Dell", "Dynabook", "ECS", "EVGA", "Framework", "Fujitsu", "GEEKOM", "Gigabyte", "GMKtec", "Google", "GPD",
          "HP", "HUAWEI", "Honor", "Huanan", "Infinix", "Intel", "Lenovo", "LG", "Maibenben", "MECHREVO", "Medion", "Microsoft", "Minisforum", "MSI", "NEC", "NZXT", "Packard Bell", "Panasonic", "QEMU", "Razer", "Samsung",
          "Schenker", "Slimbook", "Sony", "Star Labs", "Supermicro", "System76", "Teclast", "Tongfang", "Toshiba", "TUXEDO", "Valve", "VMware", "Xiaomi", "XMG", "ZOTAC", "other")
SPELLED = {"asustek": "ASUS", "micro-star": "MSI", "hewlett": "HP", "innotek": "other"}
SIGNALS = ("SIGSEGV", "SIGABRT", "SIGBUS", "SIGILL", "SIGFPE", "SIGTRAP", "SIGSYS", "SIGKILL")
PROGRAMS = ("Hyprland", "shell", "quickshell", "qs", "dolphin", "python3", "muda-core", "muda-find", "muda-store", "lan-mouse")
OWN_PLUGINS = "hyprbars|dynamic-cursors|muda-explorer|minimize-request|screen-edges"
LIBRARIES = rf"(?:{OWN_PLUGINS})|lib(?:Qt6\w+|wayland-(?:client|server)|hypr\w+|aquamarine|gallium|EGL\w*|GL\w*|vulkan\w*|nvidia[\w-]*|drm\w*|gbm|input|pipewire[\w.-]*|glib-2|gobject-2|KF6\w+|caelestia\w*)"
CAUSES = {"opened empty": r"^\[panels\] [a-zA-Z]+ opened empty", "cannot read a property of undefined": r"Cannot read property .* of undefined", "cannot read a property of null": r"Cannot read property .* of null",
          "not a function": r"is not a function", "not defined": r"ReferenceError|is not defined", "cannot call a method": r"Cannot call method", "assigned undefined": r"Unable to assign \[undefined\]",
          "cannot assign": r"Unable to assign|Cannot assign", "binding loop": r"Binding loop", "not a type": r"is not a type|unavailable", "picture not readable": r"Error decoding|Unsupported image format",
          "font not loaded": r"(?i)(?:cannot|unable to) load font", "no such file": r"Cannot open|No such file|File not found", "syntax": r"SyntaxError|Expected token|Syntax error",
          "too deep": r"Maximum call stack|too much recursion", "gone while it loaded": r"destroyed during incubation|Cannot create delegate", "invalid context": r"in an invalid context",
          "shader without a texture": r"not assigned a valid texture", "shader without a property": r"does not have a matching property", "frame not imported": r"eglImageTargetTexture2D|failed to get textures",
          "built for another Qt": r"was built against Qt", "another agent runs": r"agent is already active", "connection refused": r"(?i)connection ?refused", "permission denied": r"(?i)permission denied",
          "timed out": r"timed out", "something is missing": r"\bmissing: |not found", "ended": r"ended with \d+|exited (?:with code )?\d+"}
SPEAKERS = {**{name: rf"^\[{name}\]" for name in ("profiles", "icons", "modules", "files", "apps", "pointer", "setups", "panels")}, "battery": r"^Battery limit\b", "special keys": r"^Special keys\b", "equaliser": r"^(?:E|e)qualiser\b",
            "lights": r"^lights\.json\b", "near": r"^near\b", "shortcuts": r"^Shortcuts\b", "keep awake": r"^(?:Keep awake|keep-awake\.json)", "reserve": r"^reserve\.json\b", "saver": r"^saver\.json\b", "widgets": r"^widgets\b",
            "clipboard": r"^Clipboard panel\b", "recorder": r"^Recorder panel\b", "desktop icons": r"^Desktop icons\b", "bar menu": r"^Bar menu\b", "small panel": r"^Panel \w+:"}
PANELS = ("launcher", "quickSettings", "notifications", "power", "widgets", "clipboard")
TOPICS = ("scene", "qml", *(f"caelestia.{name}" for name in ("appdb", "config", "cutils", "fontbuilder", "i18n", "internalipc", "lyrics", "multimedia.remotecache", "nexus", "notifs.data", "notifs.store", "qml.services.nmcli",
          "qml.services.vpn", "qml.services.weather", "qml.shortcuts", "requests", "scheme.colours", "scheme.opener", "services.ac.worker", "services.ap", "services.cava", "services.cava.processor", "services.hypr", "services.power",
          "services.recorder", "services.sensorslib", "services.sessionmanager", "services.tickingservice", "settings", "settings.file", "settings.schema", "state")),
          *(f"quickshell.{name}" for name in ("bare", "bluetooth", "colorquantizer", "dbus", "dbus.dbusmenu", "dbus.objectmanager", "dbus.properties", "desktopentry", "hyprland.ipc", "hyprland.ipc.events", "incubator", "io.fileview", "io.socket",
          "ipc", "ipchandler", "network", "network.device", "network.networkmanager", "qmlscanner", "service.greetd", "service.mpris.watcher", "service.notifications", "service.pam", "service.pipewire.connection", "service.pipewire.defaults",
          "service.pipewire.device", "service.pipewire.link", "service.pipewire.loop", "service.pipewire.metadata", "service.pipewire.node", "service.pipewire.peak", "service.pipewire.registry", "service.polkit", "service.polkit.listener",
          "service.powerprofiles", "service.sni.host", "service.sni.item", "service.sni.watcher", "service.upower", "wayland.buffer", "wayland.buffer.dmabuf", "wayland.buffer.shm", "wayland.screencopy.hyprland", "wayland.screencopy.wlr",
          "wm.wayland.workspace", "wm.workspace")))
REASONS = {"the desktop stopped": "the desktop stopped", "the last start did not finish": "the last start did not finish", "it ended four times in a minute": "it ended four times in a minute"}
CARD = {"timeout": r"timeout", "reset": r"reset", "hang": r"hang", "recovery": r"recovery"}
UPDATE_STEPS = ("muda", "system", "aur", "flatpak", "fit", "check", "finish")
UPDATE_ERRORS = ("polkit", "rootcopy", "refused", "contrib", "news", "muda", "interrupted", "program", "rebuild", "boot", "nopoint", "home", "layout", "conflict", "files", "space", "keys", "depends", "pacman", "other")
PROGRAM_STEPS = ("system", "programs")
PROGRAM_CAUSES = (*UPDATE_ERRORS, "locked", "unavailable")
FINISH_CAUSES = (*UPDATE_ERRORS, "drivers", "groups")
BESIDE = ("update", "finish", "nothing known")
NOT_FAULTS = ("offline", "locked", "busy", "battery", "cancelled")
STEPS = ("verify", "disks", "copy", "drivers", "account", "start", "plan", "unknown")
TOOLS = ("cryptsetup", "mkfs.btrfs", "mkfs.ext4", "mkfs.fat", "mkfs.vfat", "mkswap", "sfdisk", "partx", "mount", "umount", "btrfs", "ntfsresize", "resize2fs", "e2fsck", "ntfsfix", "wipefs", "blkdiscard", "udevadm", "lsblk", "efibootmgr",
         "unsquashfs", "arch-chroot", "chroot", "grub-install", "grub-mkconfig", "mkinitcpio", "limine", "snapper", "pacman", "useradd", "chpasswd", "systemctl", "locale-gen", "python3", "blockdev", "chwd", "other")
ERRORS = ("Refused", "KeyboardInterrupt", "OSError", "FileNotFoundError", "PermissionError", "FileExistsError", "NotADirectoryError", "IsADirectoryError", "BlockingIOError", "TimeoutError", "TimeoutExpired", "CalledProcessError", "ValueError",
          "KeyError", "IndexError", "TypeError", "AttributeError", "StopIteration", "UnicodeDecodeError", "JSONDecodeError", "MemoryError", "RuntimeError", "AssertionError", "other")
PARTS = ("Disk controller", "Network card", "Graphics card", "Sound or video card", "USB controller", "Wireless card", "programs", "graphics driver", "choices", "services", "groups")
UNITS = ("muda-icons-watch.service", "muda-net.service", "muda-lan-mouse.service", "muda-shared-input.service", "muda-finish.service", "muda-keys.service", "muda-update.service", "muda-care.service", "muda-twindesk.service", "muda-icons-watch.path", "muda-care.timer",
         "muda-net-back.timer", "muda-data.socket", "other")
MODES = ("whole", "beside", "custom")

PLACE = r"(?:[A-Za-z0-9_-]{1,40}/){0,8}[A-Za-z0-9_-]{1,60}(?:\.(?:qml|js|mjs|py|sh|lua))?:\d{1,5}"
CHIP = r"(?:pci|usb) [0-9a-f]{4}:[0-9a-f]{4}(?: [a-z0-9_-]{2,24})?"


def one_of(names):
    return lambda value: isinstance(value, str) and value in names


def form(pattern):
    return lambda value: isinstance(value, str) and re.fullmatch(pattern, value, re.A) is not None


def whole(most):
    return lambda value: type(value) is int and 0 <= value <= most


def several(check, most):
    return lambda value: isinstance(value, list) and len(value) <= most and all(check(v) for v in value)


def fields(table, needed=()):
    return lambda value: isinstance(value, dict) and set(needed) <= set(value) <= set(table) and all(table[k](v) for k, v in value.items())


NEAR = several(fields({"place": form(PLACE), "cause": one_of((*CAUSES, "other"))}, ("place", "cause")), 5)
FAULT = {
    "kind": one_of(FAULT_KINDS),
    "first": lambda value: value is True,
    "times": whole(99999),
    "style": one_of(STYLES),
    "place": form(PLACE),
    "part": one_of(tuple(SPEAKERS)),
    "topic": one_of(TOPICS),
    "panel": one_of(PANELS),
    "cause": one_of(("other", "did not come", *CAUSES, *ERRORS, *REASONS, *CARD, *PROGRAM_CAUSES, *FINISH_CAUSES)),
    "program": lambda value: one_of((*PROGRAMS, "other"))(value) or form(r"modules/[a-z0-9/_-]{1,60}\.py")(value),
    "signal": one_of(SIGNALS),
    "libraries": several(form(LIBRARIES), 4),
    "near": NEAR,
    "level": whole(3),
    "xid": whole(999),
    "module": form(r"[a-z0-9-]{2,30}"),
    "unit": one_of(UNITS),
    "step": one_of((*UPDATE_STEPS, *PROGRAM_STEPS)),
    "late": whole(60000),
    "beside": one_of(BESIDE),
}
NOT_THE_FAULT = ("first", "times", "style", "near", "late")

VITALS_ENTRY = fields({"slot": one_of(VITALS_SLOTS), "opens": whole(999999), "p95_ms": whole(60000)}, ("slot", "opens", "p95_ms"))
VITALS_BODY = fields({
    "samples": whole(999999),
    "sat_p50": whole(100),
    "sat_p95": whole(100),
    "bottleneck": one_of(BOTTLENECKS),
    "shell_mb_p50": whole(65535),
    "shell_mb_p95": whole(65535),
    "shell_cpu_p95": whole(10000),
    "hypr_mb_p50": whole(65535),
    "hypr_cpu_p95": whole(10000),
    "helpers_mb_p50": whole(65535),
    "threads_p50": whole(4096),
    "ram_p95": whole(100),
    "swap_max": whole(262144),
    "psi_cpu_max": whole(10000),
    "psi_mem_max": whole(10000),
    "psi_io_max": whole(10000),
    "ready_p50_ms": whole(600000),
    "entries": several(VITALS_ENTRY, len(VITALS_SLOTS)),
}, ("samples", "sat_p50", "sat_p95", "bottleneck", "shell_mb_p50", "shell_mb_p95"))

FIELDS = {
    **{name: FAULT[name] for name in ("times", "style", "signal", "libraries", "near", "level", "xid", "module", "unit", "late", "beside")},
    "faults": several(fields(FAULT, ("kind", "times")), IN_ONE),
    "vitals": VITALS_BODY,
    "format": lambda value: type(value) is int and value == 2,
    "number": form(r"[0-9a-f]{8}"),
    "kind": one_of(KINDS),
    "version": form(r"[0-9a-f]{10}|unknown"),
    "maker": one_of(MAKERS),
    "model": form(r"[A-Za-z0-9][A-Za-z0-9 ()/+.,_-]{1,47}"),
    "graphics": several(form(CHIP), 4),
    "wifi": several(form(CHIP), 4),
    "program": lambda value: FAULT["program"](value) or one_of(TOOLS)(value),
    "cause": one_of(("did not come", *REASONS, *CARD, *PROGRAM_CAUSES, *FINISH_CAUSES)),
    "step": one_of((*STEPS, *UPDATE_STEPS, *PROGRAM_STEPS)),
    "place": several(form(PLACE), 6),
    "code": whole(255),
    "error": one_of(ERRORS),
    "mode": one_of(MODES),
    "minutes": whole(1440),
    "missing": several(one_of(PARTS), len(PARTS)),
}
NEEDED = ("format", "number", "kind", "version")
SAME_FAULT = ("kind", "program", "signal", "libraries", "cause", "xid", "module", "unit", "step", "place", "code", "error", "style", "beside")


def fits(body):
    if not fields(FIELDS, NEEDED)(body):
        return False
    if (body["kind"] == "faults") != bool(body.get("faults")):
        return False
    if (body["kind"] == "vitals") != bool(body.get("vitals")):
        return False
    return True


def fault_of(body):
    told = {k: body[k] for k in SAME_FAULT if k in body and (k != "style" or body["kind"] == "style")}
    if body["kind"] == "style":
        told["near"] = body.get("near")
    if body["kind"] == "installed":
        told = {k: body.get(k) for k in ("kind", "maker", "model", "graphics", "wifi")}
    if body["kind"] in ("finished", "not finished"):
        told = {k: body.get(k) for k in ("kind", "cause", "maker", "model", "graphics", "wifi", "missing")}
    return hashlib.sha1(json.dumps(told, sort_keys=True).encode()).hexdigest()[:16]


def maker_and_model(told):
    makers = {name.lower(): name for name in MAKERS if name != "other"} | SPELLED

    def maker(text):
        return next((name for start, name in makers.items() if re.match(rf"{re.escape(start)}\b", text.lower())), "other")

    lenovo = told["sys_vendor"].lower() == "lenovo"
    computer = (maker(told["sys_vendor"]), [told["product_version"]] * lenovo + [told["product_name"]])
    board = (maker(told["board_vendor"]), [told["board_name"]])
    named = [(who, text) for who, names in (computer, board) for text in names if who != "other" and FIELDS["model"](text) and ordinary(text)]
    who, model = named[0] if named else (computer[0] if computer[0] != "other" else board[0], None)
    return {"maker": who, **({"model": model} if model else {})}


def ordinary(text):
    """A name of a series, not a number of this one computer"""
    if re.fullmatch(r"[A-Za-z]{3,12}\d{1,2},\d{1,2}", text):
        return not any(name.search(text) for name in d.NAMES)
    long_mix = any(len(word) >= 10 and re.search(r"\d", word) and re.search(r"[A-Za-z]", word) or re.fullmatch(r"\d{6,}", word) for word in re.split(r"[ _/()-]+", text))
    return not long_mix and not facts.NOT_FILLED_IN.search(text) and not re.search(r"(?i)filled|default|system (?:product|version)|o\.e\.m|serial|\b[sp]/?n\b|\b(?:pc|computer|laptop|notebook) of\b|not (?:applicable|specified)|^(?:none|n/a|x+|0+)$", text) and not any(name.search(text) for name in d.NAMES)


def this_computer():
    known = facts.told(facts.BY_ITSELF)
    chips = {kind: [chip for chip in dict.fromkeys(known[kind]) if FIELDS[kind]([chip])][:4] for kind in ("graphics", "wifi")}
    return {**maker_and_model(known["maker"]), **chips}


def body_of(kind, more, version=""):
    return bare_body(kind, {**this_computer(), **more}, version)


def bare_body(kind, more, version=""):
    """Without the computer: what comes every day would else be a public diary of when a rare one was on"""
    known = {"format": 2, "number": os.urandom(4).hex(), "kind": kind, "version": (version or d.VERSION).split("-")[0], **more}
    if not FIELDS["version"](known["version"]):
        known["version"] = "unknown"
    return {name: value for name, value in known.items() if name in FIELDS and FIELDS[name](value)}


def ours(where):
    """FILE:LINE of a file that this release brought, else None: a theme or a widget of the user is theirs"""
    if not FAULT["place"](where):
        return None
    file, _, line = where.rpartition(":")
    found = next((path for top in ("", "shell", "prototype/profiles", "shell/plugin/src") if (path := TREE / top / file).is_file()), None)
    return where if found and int(line) <= d.read(found).count("\n") + 1 else None


def place_in(record):
    """Where the message comes from, else the first place of ours it speaks of"""
    if record["where"]:
        return ours(record["where"])
    return next((place for found in re.findall(rf"(?<![\w/.~-]){PLACE}(?!\w)", record["what"], re.A) if (place := ours(found))), None)


def meaning(text, table):
    return next((name for name, find in table.items() if re.search(find, text)), None)


def cause_of(text):
    return meaning(text, CAUSES) or next((name for name in re.findall(r"\b[A-Z]\w+\b", text) if name in ERRORS), "other")


def near(record, records):
    found = []
    for r in records:
        if r["k"] == "qml" and abs(r["last"] - record["last"]) <= 60 and (place := ours(r["where"])):
            found.append({"place": place, "cause": meaning(r["what"], CAUSES) or "other"})
    return found[-5:]


def module_of(name):
    return name if FAULT["module"](name) and (TREE / "modules" / name).is_dir() else None


def shell_fault(record, records):
    what = record["what"]
    if re.match(r"\[profiles\] (?:switch aborted|profile .* did not map|rollback to)", what):
        return {"kind": "style", "cause": "did not come", "near": near(record, records)}
    if hook := re.match(r"\[modules\] [a-z-]+ of ([a-z0-9-]+) failed: ", what):
        return module_of(hook[1]) and {"kind": "module", "module": hook[1], "cause": cause_of(what)}
    place = place_in(record)
    if record["where"] and not place:
        return None
    empty = re.match(r"\[panels\] (\w+) opened empty", what)
    return {"kind": "shell", "place": place, "part": meaning(what, SPEAKERS), "topic": record.get("topic"), "panel": empty and empty[1], "cause": cause_of(what)}


def crash_fault(record, records):
    what, detail = record["what"], record["detail"]
    known = what in PROGRAMS or (FAULT["program"](what) and (TREE / what).is_file())
    libraries = [name for name in re.findall(r"\(([\w+.-]+?)\.so", detail) if FAULT["libraries"]([name])]
    return {"kind": "crash", "program": what if known else "other", "signal": detail.split(" ")[0], "libraries": list(dict.fromkeys(libraries))[:4], "near": near(record, records)}


def safe_fault(record, records):
    level = record["what"]
    return {"kind": "safe", "level": int(level) if level in ("1", "2", "3") else 0, "cause": record["detail"] if record["detail"] in REASONS else "other", "near": near(record, records)}


def card_fault(record, _):
    xid = re.search(r"Xid\D{0,12}(\d{1,3})\b", record["what"])
    return {"kind": "gpu", "cause": meaning(record["what"], CARD), "xid": int(xid[1]) if xid else None}


def module_fault(record, _):
    return module_of(record["what"]) and {"kind": "module", "module": record["what"], "cause": cause_of(record["detail"])}


def update_fault(record, _):
    step, cause = record["what"], record["detail"]
    if cause in NOT_FAULTS or (step == "finish" and finished_with(cause)):
        return None
    return {"kind": "update", "step": step, "cause": cause if cause in UPDATE_ERRORS else "other"}


def programs_fault(record, _):
    step, cause = record["what"], record["detail"]
    return cause != "offline" and {"kind": "programs", "step": step if step in PROGRAM_STEPS else "programs", "cause": cause if cause in PROGRAM_CAUSES else "other"}


def slow_fault(record, _):
    said = re.fullmatch(r"(\d{1,5}) ms late, beside it: ([a-z ]+)", record["detail"])
    return said and {"kind": "slow", "late": int(said[1]), "beside": said[2]}


def unit_fault(record, _):
    return {"kind": "unit", "unit": record["what"] if record["what"] in UNITS else "other"}


def config_fault(record, _):
    return (place := place_in(record)) and {"kind": "config", "place": place, "cause": cause_of(record["what"])}


TOLD = {"qml": shell_fault, "crash": crash_fault, "safe": safe_fault, "gpu": card_fault, "module": module_fault, "update": update_fault, "programs": programs_fault, "slow": slow_fault, "unit": unit_fault, "config": config_fault}


def told(record, records):
    """What may be said of a line of the book: words of FAULT and nothing else. None: it is not a fault of ours"""
    found = TOLD[record["k"]](record, records) if record["k"] in TOLD else None
    if not found:
        return None
    style = (record.get("context") or {}).get("style")
    said = {**found, "style": style and (style if style in STYLES else "other")}
    return {name: value for name, value in said.items() if FAULT[name](value) and value != []}


def key_of(fault, version):
    same = {name: value for name, value in fault.items() if name not in NOT_THE_FAULT}
    return hashlib.sha1(json.dumps([version, same], sort_keys=True).encode()).hexdigest()[:16]


def remember(records):
    """What is new in the book is counted here until a message takes it along"""
    config = d.CHOICES.read()
    if d.VERSION == "dev" or not wanted() or config.get("told") is not True or "since" not in config:
        return
    records = [r for r in records if r["k"] in TOLD and r["last"] > config["since"]]
    found = [(fault, r["version"].split("-")[0], r["n"]) for r in records if (fault := told(r, records))]
    if not found:
        return
    with d.alone(BASE):
        ledger = book()
        faults = ledger["faults"]
        for fault, version, times in found:
            key = key_of(fault, version)
            if key not in faults and len(faults) >= FAULTS_KEPT:
                continue
            kept = faults.setdefault(key, {"version": version, "fault": fault, "times": 0, "told": 0})
            kept["times"] += times
        keep_book(ledger)


def due(kept, now):
    waits_for = SINCE_SENTENCE.get(kept["fault"]["kind"], 1)
    return kept["times"] > 0 and heard(waits_for) and not 0 <= now - kept["told"] < LONGEST


def pack():
    """What is due becomes messages that wait. While one waits the rest is counted on, so that a week without a network is no heap"""
    if any(d.load(path, {}).get("kind") == "faults" for path in WAITING.glob("*.json")):
        return
    ledger, now = book(), int(time.time())
    ledger["faults"] = {key: kept for key, kept in ledger["faults"].items() if kept["version"] == d.VERSION.split("-")[0] or kept["times"] or now - kept["told"] < SAME}
    ready = sorted((kept for kept in ledger["faults"].values() if due(kept, now)), key=lambda kept: (kept["version"], kept["told"] > 0))
    bodies = []
    for kept in ready:
        again = kept["told"] > 0
        fault = {**kept["fault"], "times": min(99999, kept["times"]), **({} if again else {"first": True})}
        kept |= {"times": 0, "told": now}
        alike = (kept["version"], again)
        if bodies and bodies[-1][0] == alike and fits(longer := {**bodies[-1][1], "faults": [*bodies[-1][1]["faults"], fault]}) and len(as_bytes(longer)) <= BYTES:
            bodies[-1] = (alike, longer)
        else:
            bodies.append((alike, (bare_body if again else body_of)("faults", {"faults": [fault]}, kept["version"])))
    keep_book(ledger)
    for _, body in bodies:
        if fits(body):
            d.private_write(WAITING / f"{body['number']}.json", as_bytes(body))


def put(body, ledger):
    """The number of the report, new or of the same fault in this week"""
    if not fits(body) or len(as_bytes(body)) > BYTES:
        return ""
    fault, now = fault_of(body), time.time()
    seen = ledger["seen"].get(fault)
    if seen and 0 <= now - seen["t"] < SAME:
        return seen["id"]
    if len(list(WAITING.glob("*.json"))) >= KEEP:
        return ""
    ledger["seen"] = {k: v for k, v in ledger["seen"].items() if 0 <= now - v["t"] < SAME} | {fault: {"t": int(now), "id": body["number"]}}
    keep_book(ledger)
    d.private_write(WAITING / f"{body['number']}.json", as_bytes(body))
    return body["number"]


def as_bytes(body):
    return json.dumps(body, ensure_ascii=True, indent=1).encode()


def book():
    kept = d.load(LEDGER, {})
    seen = kept.get("seen") if isinstance(kept.get("seen"), dict) else {}
    days = kept.get("days") if isinstance(kept.get("days"), dict) else {}
    return {"format": 1, "days": days, "seen": {k: v for k, v in seen.items() if isinstance(v, dict) and isinstance(v.get("t"), int) and isinstance(v.get("id"), str)},
            "wait": kept.get("wait", 0) if isinstance(kept.get("wait"), int) else 0, "next": kept.get("next", 0) if isinstance(kept.get("next"), int) else 0, "installed": kept.get("installed") is True,
            "finished": kept.get("finished", 0) if isinstance(kept.get("finished"), int) else 0,
            "faults": {k: v for k, v in (kept.get("faults") if isinstance(kept.get("faults"), dict) else {}).items() if whole_entry(v)}}


def whole_entry(kept):
    return isinstance(kept, dict) and isinstance(kept.get("version"), str) and fields(FAULT, ("kind",))(kept.get("fault")) and all(type(kept.get(name)) is int for name in ("times", "told"))


def keep_book(ledger):
    d.private_write(LEDGER, json.dumps(ledger).encode())


def wanted():
    return d.CHOICES.read().get("send", default_choice()) is True


def heard(sentence=SENTENCE):
    """Whether the person has seen this sentence or a later one"""
    number = d.CHOICES.read().get("heard")
    return sentence <= 1 or type(number) is int and number >= sentence


def networked():
    """A way out of this computer, so that being offline is no failed try"""
    four = any(line.split()[1:2] == ["00000000"] for line in d.read("/proc/net/route").splitlines())
    return four or any(line.startswith("0" * 32 + " 00 ") and not line.endswith(" lo") for line in d.read("/proc/net/ipv6_route").splitlines())


def may_send():
    """Read anew each time: the switch can move between two reports"""
    asks_nothing = d.load(d.STATE / "internet.json", {}).get("quiet") is True
    return not asks_nothing and wanted() and d.switched_on() and d.CHOICES.read().get("told") is True and bool(d.address())


def waiting():
    found = []
    for path in WAITING.glob("*.json"):
        with contextlib.suppress(OSError):
            found.append((path.stat().st_mtime, path))
    return [path for _, path in sorted(found)]


def go(now=False):
    """Sends what waits, the oldest first. The try is counted before it is made; after one that fails it is quiet for an hour, then two ..."""
    ledger = book()
    for path in waiting():
        today = time.strftime("%Y-%m-%d")
        clock_back = ledger["next"] > time.time() + LONGEST
        if ledger["days"].get(today, 0) >= A_DAY or (time.time() < ledger["next"] and not now and not clock_back):
            return
        data = path.read_bytes()
        older = path.stat().st_mtime < d.CHOICES.read().get("since", 0)
        if older or not fits(d.load(path, {})) or len(data) > BYTES:
            path.unlink()
            continue
        if not may_send() or not networked():
            return
        if not heard(SINCE_SENTENCE.get(d.load(path, {})["kind"], 1)):
            continue
        wait = min(LONGEST, max(HOUR, ledger["wait"] * 2))
        ledger |= {"days": {today: ledger["days"].get(today, 0) + 1}, "wait": wait, "next": int(time.time()) + wait}
        keep_book(ledger)
        try:
            d.talk(d.address(), data, {"Title": f"Muda {path.stem} auto"}, patience=10)
        except OSError:
            return
        ledger |= {"wait": 0, "next": 0}
        keep_book(ledger)
        SENT.mkdir(exist_ok=True, mode=0o700)
        os.replace(path, SENT / path.name)
        for old in sorted(SENT.glob("*.json"), key=lambda p: p.stat().st_mtime)[:-KEEP]:
            old.unlink()


def without_driver():
    needed = [name for _, name in facts.without_driver(facts.pci_devices())]
    return [name for name in facts.NEEDS_DRIVER.values() if name in needed]


def from_the_installer():
    """Once: how the installation went, and those that failed before it"""
    ledger = book()
    if ledger["installed"] or d.VERSION == "dev":
        return
    ended = d.load(SYSTEM / "install.json", {})
    ledger["installed"] = True
    keep_book(ledger)
    if "minutes" in ended:
        gone = ended["missing"] if isinstance(ended.get("missing"), list) else []
        put(body_of("installed", {"minutes": ended["minutes"], "mode": ended.get("mode"), "missing": [name for name in (*gone, *without_driver()) if name in PARTS]}), ledger)
    for path in sorted((SYSTEM / "reports").glob("*.json"))[:FROM_INSTALLER]:
        body = d.load(path, {})
        if fits(body) and body["kind"] == "not installed" and body["number"] == path.stem:
            put(body, ledger)


def finished_with(cause):
    """That end of muda-finish has a report of its own, with more in it"""
    ended = d.load(SYSTEM / "finished.json", {})
    return ended.get("ok") is False and ended.get("cause") == cause


def from_the_finish():
    """How what came after the installation ended. When it asks for a start of the computer, after that: only then the driver in use is the one that stays.
    While the switch is off it is only remembered, so that it is not told when somebody switches on later"""
    ended, ledger = d.load(SYSTEM / "finished.json", {}), book()
    when = ended.get("t")
    if type(when) is not int or when == ledger["finished"] or d.VERSION == "dev":
        return
    done = ended.get("ok") is True
    if wanted() and done and ended.get("restart") is True and ended.get("boot") == d.read("/proc/sys/kernel/random/boot_id").strip():
        return
    ledger["finished"] = when
    keep_book(ledger)
    if not wanted():
        return
    gone = ended["missing"] if isinstance(ended.get("missing"), list) else []
    cause = ended.get("cause") if ended.get("cause") in FINISH_CAUSES else "other"
    put(body_of("finished" if done else "not finished", {"minutes": ended.get("minutes"), "missing": [name for name in dict.fromkeys((*gone, *without_driver())) if name in PARTS], **({} if done else {"cause": cause})}), ledger)


def empty():
    for path in WAITING.glob("*"):
        path.unlink(missing_ok=True)
    ledger = book()
    if any(kept["times"] for kept in ledger["faults"].values()):
        ledger["faults"] = {key: {**kept, "times": 0} for key, kept in ledger["faults"].items() if kept["told"]}
        keep_book(ledger)


def pack_vitals():
    if d.VERSION == "dev" or not heard(SENTENCE):
        return
    if any(d.load(path, {}).get("kind") == "vitals" for path in WAITING.glob("*.json")):
        return
    ledger, now = book(), int(time.time())
    if 0 <= now - int(ledger.get("vitals_told") or 0) < LONGEST:
        return
    pulse = d.pulse_binary()
    if pulse is None:
        return
    done = d.subprocess.run(
        [str(pulse), "vitals", str(d.STORE), str(d.STORE / "pulse-state.json"), str(d.TRAIL), "--json"],
        stdin=d.subprocess.DEVNULL, capture_output=True, text=True, timeout=5,
        env={**os.environ, "BLOOD_THREADS": "1"},
    )
    if done.returncode != 0 or not done.stdout.strip():
        return
    with contextlib.suppress(ValueError, KeyError, TypeError):
        raw = json.loads(done.stdout.splitlines()[-1])
        samples = int(raw.get("samples") or 0)
        if samples < 6:
            return
        bmap = raw.get("bottlenecks") or {}
        top_b = max(bmap, key=lambda k: bmap[k]) if bmap else "none"
        if top_b not in BOTTLENECKS:
            top_b = "none"
        entries = [
            {"slot": str(e["slot"]), "opens": min(999999, max(0, int(e["opens"]))), "p95_ms": min(60000, max(0, int(e["p95_ms"])))}
            for e in (raw.get("entries") or [])
            if isinstance(e, dict) and e.get("slot") in VITALS_SLOTS and int(e.get("opens") or 0) > 0
        ][:len(VITALS_SLOTS)]
        payload = {
            "samples": min(999999, samples),
            "sat_p50": min(100, max(0, round(float(raw["sat"]["p50"])))),
            "sat_p95": min(100, max(0, round(float(raw["sat"]["p95"])))),
            "bottleneck": top_b,
            "shell_mb_p50": min(65535, max(0, round(float(raw["shell_mb"]["p50"])))),
            "shell_mb_p95": min(65535, max(0, round(float(raw["shell_mb"]["p95"])))),
            "shell_cpu_p95": min(10000, max(0, round(float(raw["shell_cpu"]["p95"]) * 10))),
            "hypr_mb_p50": min(65535, max(0, round(float(raw["hypr_mb"]["p50"])))),
            "hypr_cpu_p95": min(10000, max(0, round(float(raw["hypr_cpu"]["p95"]) * 10))),
            "helpers_mb_p50": min(65535, max(0, round(float(raw["helpers_mb"]["p50"])))),
            "threads_p50": min(4096, max(0, round(float(raw["threads"]["p50"])))),
            "ram_p95": min(100, max(0, round(float(raw["ram_pct"]["p95"])))),
            "swap_max": min(262144, max(0, int(raw.get("swap_max_mb") or 0))),
            "psi_cpu_max": min(10000, max(0, round(float(raw.get("psi_cpu_max") or 0) * 10))),
            "psi_mem_max": min(10000, max(0, round(float(raw.get("psi_mem_max") or 0) * 10))),
            "psi_io_max": min(10000, max(0, round(float(raw.get("psi_io_max") or 0) * 10))),
            "ready_p50_ms": min(600000, max(0, round(float(raw["ready_s"]["p50"]) * 1000))),
            "entries": entries,
        }
        body = bare_body("vitals", {"vitals": payload})
        if fits(body) and len(as_bytes(body)) <= BYTES:
            ledger["vitals_told"] = now
            keep_book(ledger)
            d.private_write(WAITING / f"{body['number']}.json", as_bytes(body))


def sample():
    with d.alone(BASE):
        if not wanted():
            from_the_finish()
            return empty()
        if d.CHOICES.read().get("told") is True:
            if "since" not in d.CHOICES.read():
                choose(since=int(time.time()))
            from_the_installer()
            if heard(SINCE_SENTENCE["finished"]):
                from_the_finish()
            pack()
            pack_vitals()
            go()
    return None


def take_in(ident, text, when):
    """A report out of the box, which anybody can write into: whole and of our form, or not at all"""
    path = INBOX / f"{ident}.json"
    if path.exists() or len(text.encode()) > BYTES:
        return
    body = json.loads(text)
    if fits(body) and body["number"] == ident:
        d.private_write(path, as_bytes(body))
        os.utime(path, (when, when))
    for old in sorted(INBOX.glob("*.json"), key=lambda p: p.stat().st_mtime)[:-IN_THE_INBOX]:
        old.unlink()


def told_faults(body):
    """[(key, what, times, first)] of one report. One of before 0.0.4 is one fault, told by each computer once a week"""
    if body["kind"] == "vitals":
        return []
    if body["kind"] == "faults":
        return [(key_of(fault, ""), fault, fault["times"], "first" in fault) for fault in body["faults"]]
    return [(fault_of(body), body, body.get("times", 1), True)]


def grouped():
    """The same fault of all computers. A computer says `first` once in each version, so the most of one version is the least number of computers"""
    groups = {}
    for path in INBOX.glob("*.json"):
        body = d.load(path, {})
        if not fits(body):
            continue
        when = path.stat().st_mtime
        for key, what, times, first in told_faults(body):
            group = groups.setdefault(key, {"times": 0, "since": when, "last": 0, "versions": {}, "models": set(), "what": what, "body": body})
            told_first, latest = group["versions"].get(body["version"], (0, 0))
            group["versions"][body["version"]] = (told_first + first, max(latest, when))
            group["times"] += times
            if "maker" in body:
                group["models"].add(f"{body['maker']} {body.get('model', '')}".strip())
            group["since"] = min(group["since"], when)
            if when >= group["last"]:
                group |= {"last": when, "what": what, "body": body}
    for group in groups.values():
        group["computers"] = max(1, len(group["models"]), *(count for count, _ in group["versions"].values()))
    return sorted(groups.values(), key=lambda g: (-g["computers"], -g["times"], -g["last"]))


def in_words(body):
    said = [f"{name} {value}" for name in ("program", "module", "unit", "part", "topic", "panel", "signal", "step", "error", "cause", "code", "xid", "minutes", "late", "beside") if (value := body.get(name)) is not None]
    said += [f"{name} {value if isinstance(value, str) else ', '.join(value)}" for name in ("libraries", "missing", "place") if (value := body.get(name))]
    return "  ".join([body["kind"], *said])


INSTALLATIONS = ("installed", "not installed", "finished", "not finished")


def as_lines(group):
    clock = lambda t: time.strftime("%Y-%m-%d %H:%M", time.localtime(t))
    versions = [name for name, _ in sorted(group["versions"].items(), key=lambda v: -v[1][1])]
    many = "computer " if group["computers"] == 1 else "computers"
    lines = [f"{group['computers']:>5} {many} {group['times']:>6} x  {in_words(group['what'])}",
             f"{'':10}first {clock(group['since'])}, last {clock(group['last'])}, in {', '.join(versions[:8])}; {', '.join(sorted(group['models'])[:6]) or 'computer not told'}"]
    lines += [f"{'':10}near: {n['place']} {n['cause']}" for n in group["what"].get("near", [])]
    if group["body"]["kind"] in INSTALLATIONS:
        lines.append(f"{'':10}{', '.join([*group['body'].get('graphics', []), *group['body'].get('wifi', [])])}")
    return lines


def vitals_text():
    packets = [body["vitals"] for path in INBOX.glob("*.json") if fits(body := d.load(path, {})) and body["kind"] == "vitals"]
    if not packets:
        return ""
    mid = lambda vals: sorted(vals)[len(vals) // 2] if vals else 0
    sh50 = mid([p["shell_mb_p50"] for p in packets])
    sh95 = max(p["shell_mb_p95"] for p in packets)
    hy50 = mid([p["hypr_mb_p50"] for p in packets])
    sat95 = max(p["sat_p95"] for p in packets)
    thr50 = mid([p.get("threads_p50", 0) for p in packets])
    hlp50 = mid([p.get("helpers_mb_p50", 0) for p in packets])
    bcounts = {}
    slots = {}
    for p in packets:
        b = p.get("bottleneck", "none")
        if b != "none":
            bcounts[b] = bcounts.get(b, 0) + 1
        for e in p.get("entries", []):
            prev_o, prev_ms = slots.get(e["slot"], (0, 0))
            slots[e["slot"]] = (prev_o + e["opens"], max(prev_ms, e["p95_ms"]))
    btext = ", ".join(f"{k}:{v}" for k, v in sorted(bcounts.items(), key=lambda x: -x[1])) or "none"
    lines = [
        f"Vitals & usage, {len(packets)} daily summaries",
        f"    saturation p95={sat95}/100 (bottlenecks: {btext})  |  shell p50={sh50} MB p95={sh95} MB  |  Hyprland p50={hy50} MB  |  helpers p50={hlp50} MB  |  threads p50={thr50}",
    ]
    if slots:
        top = sorted(slots.items(), key=lambda x: -x[1][0])[:8]
        lines.append("    entries: " + ", ".join(f"{name} {opens}x ({ms} ms)" for name, (opens, ms) in top))
    return "\n".join(lines)


def grouped_text():
    """What most computers have stands first. The times are those of the arrival"""
    groups = grouped()
    faults = [g for g in groups if g["body"]["kind"] not in INSTALLATIONS]
    ways = sorted((g for g in groups if g["body"]["kind"] in INSTALLATIONS), key=lambda g: -g["last"])
    parts = [(f"Faults, {len(faults)}, what most computers have first", faults[:100]), ("Installations, the newest first", ways[:30])]
    blocks = ["\n".join([title, *(line for g in found for line in as_lines(g))]) for title, found in parts if found]
    if vt := vitals_text():
        blocks.append(vt)
    return "\n\n".join(blocks) or "No report came by itself"


def answer():
    config = d.CHOICES.read()
    sent = [{"id": p.stem, "sent": int(p.stat().st_mtime), "body": d.read(p, BYTES)} for p in SENT.glob("*.json")]
    return {"send": wanted(), "told": config.get("told") is True and (heard() or not wanted()), "sent": sorted(sent, key=lambda r: -r["sent"]), "waiting": len(waiting())}


def default_choice():
    """What was chosen in the installer, else as it comes"""
    return d.load(SYSTEM / "install.json", {}).get("send", ON_AS_IT_COMES) is True


def choose(**what):
    config = d.CHOICES.read()
    d.CHOICES.write({"format": 1, "send": default_choice(), **config, **what})


def failed(asked):
    more = {k: asked.get(k) for k in ("step", "place", "program", "code", "error", "mode", "minutes")}
    body = body_of("not installed", {**more, "place": [p for p in more["place"] or [] if ours(p)]})
    ledger = book()
    ident = put(body, ledger)
    if ident:
        go(now=True)
    sent = SENT / f"{ident}.json"
    path = sent if sent.exists() else WAITING / f"{ident}.json"
    return {"id": ident, "sent": sent.exists(), "body": d.read(path, BYTES)}


def set_choice(**what):
    """What broke before this moment is never told"""
    agreed = wanted() and d.CHOICES.read().get("told") is True
    choose(told=True, heard=SENTENCE, **what, **({} if agreed else {"since": int(time.time())}))
    with d.alone(BASE):
        if not wanted():
            empty()
    return answer()


def fail():
    asked = json.load(sys.stdin)
    with d.alone(BASE):
        return failed(asked) if may_send() else {"id": "", "sent": False, "body": ""}


def send_now():
    with d.alone(BASE):
        go(now=True)
    return answer()


ACTIONS = {
    ("read",): answer,
    ("switch", "on"): lambda: set_choice(send=True),
    ("switch", "off"): lambda: set_choice(send=False),
    ("told",): set_choice,
    ("failed",): fail,
    ("go",): send_now,
}


def main(args):
    action = ACTIONS.get(tuple(args))
    if not action:
        print(__doc__, file=sys.stderr)
        return 2
    print(json.dumps({"ok": True, **action()}))
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except (OSError, ValueError) as problem:
        print(json.dumps({"ok": False, "error": getattr(problem, "strerror", None) or "It did not work"}))
        sys.exit(1)
