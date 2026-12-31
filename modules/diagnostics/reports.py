#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# New: looked at KDE's KUserFeedback, Ubuntu's apport and hw-probe: all send free text or an id of the computer. Sending, the
# box and the switch are diagnostics.py; here is only what may go out by itself.
"""Reports that go by themselves. FIELDS is all that can be in one: what does not fit is not sent and not taken in.

  reports.py read              { ok, send, told, sent: [{ id, made, sent, body }], waiting }
  reports.py switch on|off     off: nothing goes out, and what waits is thrown away
  reports.py told              a person has seen the sentence with the switch; before that nothing goes out
  reports.py failed            stdin { step, place, program, code, error, mode, minutes }: an installation; { ok, id, sent, body }
  reports.py go                sends what waits

STATE/muda/reports/waiting/ID.json   the bytes that will go out; in sent/ the bytes that went
STATE/muda/reports/ledger.json       { format, days: { day: tries }, seen: { fault: time }, wait: seconds, next: time }
SYSTEM/install.json                  written by muda-install: { format, minutes, missing, mode, send }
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

BASE = d.STATE / "reports"
WAITING, SENT, LEDGER = BASE / "waiting", BASE / "sent", BASE / "ledger.json"
SYSTEM = Path("/var/lib/muda")
TREE = d.HERE.parents[1]
INBOX = d.STATE / "inbox" / "auto"
ON_AS_IT_COMES = True
A_DAY, SAME, BYTES, KEEP = 5, 7 * 86400, 3600, 100
HOUR, LONGEST = 3600, 86400
IN_THE_INBOX = 5000

KINDS = ("crash", "safe", "gpu", "module", "update", "unit", "style", "installed", "not installed")
STYLES = ("windows", "nothing", "default", "other")
MAKERS = ("Acer", "Alienware", "Apple", "ASRock", "ASUS", "AZW", "Biostar", "Chuwi", "Clevo", "Colorful", "Dell", "Dynabook", "ECS", "EVGA", "Framework", "Fujitsu", "GEEKOM", "Gigabyte", "GMKtec", "Google", "GPD",
          "HP", "HUAWEI", "Honor", "Huanan", "Infinix", "Intel", "Lenovo", "LG", "Maibenben", "MECHREVO", "Medion", "Microsoft", "Minisforum", "MSI", "NEC", "NZXT", "Packard Bell", "Panasonic", "QEMU", "Razer", "Samsung",
          "Schenker", "Slimbook", "Sony", "Star Labs", "Supermicro", "System76", "Teclast", "Tongfang", "Toshiba", "TUXEDO", "Valve", "VMware", "Xiaomi", "XMG", "ZOTAC", "other")
SPELLED = {"asustek": "ASUS", "micro-star": "MSI", "hewlett": "HP", "innotek": "other"}
SIGNALS = ("SIGSEGV", "SIGABRT", "SIGBUS", "SIGILL", "SIGFPE", "SIGTRAP", "SIGSYS", "SIGKILL")
PROGRAMS = ("Hyprland", "shell", "quickshell", "qs", "dolphin", "python3")
LIBRARIES = r"lib(?:Qt6\w+|wayland-(?:client|server)|hypr\w+|aquamarine|gallium|EGL\w*|GL\w*|vulkan\w*|nvidia[\w-]*|drm\w*|gbm|input|pipewire[\w.-]*|glib-2|gobject-2|KF6\w+|caelestia\w*)"
CAUSES = {"cannot read a property of undefined": r"Cannot read property .* of undefined", "cannot read a property of null": r"Cannot read property .* of null", "not a function": r"is not a function",
          "not defined": r"ReferenceError|is not defined", "cannot call a method": r"Cannot call method", "cannot assign": r"Unable to assign|Cannot assign", "binding loop": r"Binding loop", "not a type": r"is not a type|unavailable",
          "no such file": r"Cannot open|No such file", "syntax": r"SyntaxError|Expected token|Syntax error", "too deep": r"Maximum call stack|too much recursion"}
REASONS = {"the desktop stopped": "the desktop stopped", "the last start did not finish": "the last start did not finish", "it ended four times in a minute": "it ended four times in a minute"}
CARD = {"timeout": r"timeout", "reset": r"reset", "hang": r"hang", "recovery": r"recovery"}
UPDATE_STEPS = ("muda", "system", "aur", "flatpak", "fit", "check", "finish")
UPDATE_ERRORS = ("polkit", "refused", "contrib", "news", "muda", "interrupted", "program", "rebuild", "boot", "nopoint", "home", "layout", "conflict", "files", "space", "keys", "depends", "pacman", "other")
NOT_FAULTS = ("offline", "locked", "busy", "battery", "cancelled")
STEPS = ("verify", "disks", "copy", "drivers", "account", "start", "plan", "unknown")
TOOLS = ("cryptsetup", "mkfs.btrfs", "mkfs.ext4", "mkfs.fat", "mkfs.vfat", "mkswap", "sfdisk", "partx", "mount", "umount", "btrfs", "ntfsresize", "resize2fs", "e2fsck", "ntfsfix", "wipefs", "blkdiscard", "udevadm", "lsblk", "efibootmgr",
         "unsquashfs", "arch-chroot", "chroot", "grub-install", "grub-mkconfig", "mkinitcpio", "limine", "snapper", "pacman", "useradd", "chpasswd", "systemctl", "locale-gen", "python3", "blockdev", "chwd", "other")
ERRORS = ("Refused", "KeyboardInterrupt", "OSError", "FileNotFoundError", "PermissionError", "FileExistsError", "NotADirectoryError", "IsADirectoryError", "BlockingIOError", "TimeoutError", "TimeoutExpired", "CalledProcessError", "ValueError",
          "KeyError", "IndexError", "TypeError", "AttributeError", "StopIteration", "UnicodeDecodeError", "JSONDecodeError", "MemoryError", "RuntimeError", "AssertionError", "other")
PARTS = ("Disk controller", "Network card", "Graphics card", "Sound or video card", "USB controller", "Wireless card", "programs", "graphics driver", "choices")
UNITS = ("muda-icons-watch.service", "muda-net.service", "muda-lan-mouse.service", "muda-shared-input.service", "muda-finish.service", "muda-keys.service", "muda-update.service")
MODES = ("whole", "beside", "custom")

PLACE = r"(?:[A-Za-z0-9_-]{1,40}/){0,8}[A-Za-z0-9_-]{1,60}(?:\.(?:qml|js|mjs|py|sh))?:\d{1,5}"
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


FIELDS = {
    "format": lambda value: type(value) is int and value == 2,
    "number": form(r"[0-9a-f]{8}"),
    "kind": one_of(KINDS),
    "version": form(r"[0-9a-f]{10}|unknown"),
    "maker": one_of(MAKERS),
    "model": form(r"[A-Za-z0-9][A-Za-z0-9 ()/+.,_-]{1,47}"),
    "graphics": several(form(CHIP), 4),
    "wifi": several(form(CHIP), 4),
    "style": one_of(STYLES),
    "times": whole(99999),
    "program": lambda value: one_of(PROGRAMS)(value) or one_of(TOOLS)(value) or form(r"modules/[a-z0-9/_-]{1,60}\.py")(value),
    "signal": one_of(SIGNALS),
    "libraries": several(form(LIBRARIES), 4),
    "level": whole(3),
    "cause": lambda value: one_of(REASONS)(value) or one_of(CARD)(value) or one_of(UPDATE_ERRORS)(value) or value == "did not come",
    "xid": whole(999),
    "module": form(r"[a-z0-9-]{2,30}"),
    "unit": one_of(UNITS),
    "near": several(fields({"place": form(PLACE), "cause": one_of((*CAUSES, "other"))}, ("place", "cause")), 5),
    "step": lambda value: one_of(STEPS)(value) or one_of(UPDATE_STEPS)(value),
    "place": several(form(PLACE), 6),
    "code": whole(255),
    "error": one_of(ERRORS),
    "mode": one_of(MODES),
    "minutes": whole(1440),
    "missing": several(one_of(PARTS), len(PARTS)),
}
NEEDED = ("format", "number", "kind", "version")
SAME_FAULT = ("kind", "program", "signal", "libraries", "cause", "xid", "module", "unit", "step", "place", "code", "error", "style")


def fits(body):
    return fields(FIELDS, NEEDED)(body)


def fault_of(body):
    told = {k: body[k] for k in SAME_FAULT if k in body and (k != "style" or body["kind"] == "style")}
    if body["kind"] == "style":
        told["near"] = body.get("near")
    if body["kind"] == "installed":
        told = {k: body.get(k) for k in ("kind", "maker", "model", "graphics", "wifi")}
    return hashlib.sha1(json.dumps(told, sort_keys=True).encode()).hexdigest()[:16]


def maker_and_model():
    dmi = Path("/sys/class/dmi/id")
    told = {name: d.read(dmi / name).strip() for name in ("sys_vendor", "product_name", "product_version", "board_vendor", "board_name")}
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
    return not long_mix and not re.search(r"(?i)filled|default|system (?:product|version)|o\.e\.m|serial|\b[sp]/?n\b|\b(?:pc|computer|laptop|notebook) of\b|not (?:applicable|specified)|^(?:none|n/a|x+|0+)$", text) and not any(name.search(text) for name in d.NAMES)


def chips():
    cards = {"graphics": [], "wifi": []}

    def driver(path):
        name = (path / "driver").resolve().name if (path / "driver").exists() else ""
        return f" {name}" if name and (Path("/sys/module") / name.replace("-", "_")).exists() else ""

    for path in sorted(Path("/sys/bus/pci/devices").glob("*")):
        kind = d.read(path / "class").strip()[2:]
        if kind.startswith(("03", "0280")):
            cards["graphics" if kind.startswith("03") else "wifi"].append(f"pci {d.read(path / 'vendor').strip()[2:]}:{d.read(path / 'device').strip()[2:]}{driver(path)}")
    for path in Path("/sys/class/net").glob("*/phy80211"):
        device = (path.parent / "device").resolve()
        if (usb := device.parent) and (usb / "idVendor").exists():
            cards["wifi"].append(f"usb {d.read(usb / 'idVendor').strip()}:{d.read(usb / 'idProduct').strip()}{driver(device)}")
    return {kind: [chip for chip in dict.fromkeys(found) if FIELDS[kind]([chip])][:4] for kind, found in cards.items()}


def body_of(kind, more, version=""):
    known = {"format": 2, "number": os.urandom(4).hex(), "kind": kind, "version": (version or d.VERSION).split("-")[0], **maker_and_model(), **chips(), **more}
    if not FIELDS["version"](known["version"]):
        known["version"] = "unknown"
    return {name: value for name, value in known.items() if name in FIELDS and FIELDS[name](value)}


def ours(where):
    """FILE:LINE of a file that this release brought, else None: a theme or a widget of the user is theirs"""
    if not FIELDS["place"]([where]):
        return None
    file = where.rpartition(":")[0]
    return where if any((TREE / top / file).is_file() for top in ("", "shell", "prototype/profiles")) else None


def meaning(text, table):
    return next((name for name, find in table.items() if re.search(find, text)), None)


def near(record, records):
    found = []
    for r in records:
        if r["k"] == "qml" and abs(r["last"] - record["last"]) <= 60 and (place := ours(r["where"])):
            found.append({"place": place, "cause": meaning(r["what"], CAUSES) or "other"})
    return found[-5:]


def told(record, records):
    """(kind, fields) of what counts as a fault to report, else None"""
    kind, what, detail = record["k"], record["what"], record["detail"]
    if kind == "crash":
        program = what if what in PROGRAMS or (FIELDS["program"](what) and (TREE / what).is_file()) else None
        libraries = [name for name in re.findall(r"\((lib[\w+.-]+?)\.so", detail) if FIELDS["libraries"]([name])]
        return program and (kind, {"program": program, "signal": detail.split(" ")[0], "libraries": list(dict.fromkeys(libraries))[:4], "near": near(record, records)})
    if kind == "safe":
        return detail in REASONS and (kind, {"level": int(what) if what in ("1", "2", "3") else 0, "cause": detail, "near": near(record, records)})
    if kind == "gpu":
        xid = re.search(r"Xid\D{0,12}(\d{1,3})\b", what)
        return kind, {"cause": meaning(what, CARD), "xid": int(xid[1]) if xid else None}
    if kind == "module":
        return re.fullmatch(r"[a-z0-9-]+", what) and (TREE / "modules" / what).is_dir() and (kind, {"module": what})
    if kind == "update":
        return detail not in NOT_FAULTS and (kind, {"step": what, "cause": detail if detail in UPDATE_ERRORS else "other"})
    if kind == "unit":
        return FIELDS["unit"](what) and (kind, {"unit": what})
    if kind == "qml" and re.match(r"\[profiles\] (?:switch aborted|profile .* did not map|rollback to)", what):
        return "style", {"cause": "did not come", "near": near(record, records)}
    return None


def take(records):
    """New faults become reports that wait. The place in the week is written down first"""
    if not wanted() or d.VERSION == "dev":
        return
    ledger, since = book(), d.load(d.CONFIG, {}).get("since", 0)
    records = [r for r in records if r["k"] not in ("sample", "start") and r["last"] > since]
    for record in records:
        found = told(record, records)
        if not found:
            continue
        style = (record.get("context") or {}).get("style")
        more = {"times": record["n"], **({"style": style if style in STYLES else "other"} if style else {}), **found[1]}
        body = body_of(found[0], more, record["version"])
        put(body, ledger)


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
    write(WAITING / f"{body['number']}.json", as_bytes(body))
    return body["number"]


def as_bytes(body):
    return json.dumps(body, ensure_ascii=True, indent=1).encode()


def book():
    kept = d.load(LEDGER, {})
    seen = kept.get("seen") if isinstance(kept.get("seen"), dict) else {}
    days = kept.get("days") if isinstance(kept.get("days"), dict) else {}
    return {"format": 1, "days": days, "seen": {k: v for k, v in seen.items() if isinstance(v, dict) and isinstance(v.get("t"), int) and isinstance(v.get("id"), str)},
            "wait": kept.get("wait", 0) if isinstance(kept.get("wait"), int) else 0, "next": kept.get("next", 0) if isinstance(kept.get("next"), int) else 0, "installed": kept.get("installed") is True}


def keep_book(ledger):
    write(LEDGER, json.dumps(ledger).encode())


def write(path, data):
    path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    new = path.with_name(f".{path.name}.new")
    with open(os.open(new, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "wb") as file:
        file.write(data)
        file.flush()
        os.fsync(file.fileno())
    os.replace(new, path)


def wanted():
    return d.load(d.CONFIG, {}).get("send", default_choice()) is True


def may_send():
    """Read anew each time: the switch can move between two reports"""
    return wanted() and d.switched_on() and d.load(d.CONFIG, {}).get("told") is True and bool(d.address())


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
        older = path.stat().st_mtime < d.load(d.CONFIG, {}).get("since", 0)
        if older or not fits(d.load(path, {})) or len(data) > BYTES:
            path.unlink()
            continue
        if not may_send():
            return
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
    import computer
    kinds = [device["class"] for device in computer.pci_devices() if not device["driver"] and not device["class"].startswith(computer.RUNS_WITHOUT)]
    return [name for code, name in computer.NEEDS_DRIVER.items() if any(kind.startswith(code) for kind in kinds)]


def from_the_installer():
    """Once: how the installation went, and those that failed before it"""
    ledger = book()
    if ledger["installed"] or d.VERSION == "dev":
        return
    facts = d.load(SYSTEM / "install.json", {})
    ledger["installed"] = True
    keep_book(ledger)
    if "minutes" in facts:
        gone = facts["missing"] if isinstance(facts.get("missing"), list) else []
        put(body_of("installed", {"minutes": facts["minutes"], "mode": facts.get("mode"), "missing": [name for name in (*gone, *without_driver()) if name in PARTS]}), ledger)
    for path in sorted((SYSTEM / "reports").glob("*.json"))[:A_DAY]:
        body = d.load(path, {})
        if fits(body) and body["kind"] == "not installed" and body["number"] == path.stem:
            put(body, ledger)


def empty():
    for path in WAITING.glob("*"):
        path.unlink(missing_ok=True)


def sample(records):
    with alone():
        if not wanted():
            return empty()
        if d.load(d.CONFIG, {}).get("told") is True:
            if "since" not in d.load(d.CONFIG, {}):
                choose(since=int(time.time()))
            take(records)
            from_the_installer()
            go()
    return None


def take_in(ident, text, when):
    """A report out of the box, which anybody can write into: whole and of our form, or not at all"""
    path = INBOX / f"{ident}.json"
    if path.exists() or len(text.encode()) > BYTES:
        return
    body = json.loads(text)
    if fits(body) and body["number"] == ident:
        write(path, as_bytes(body))
        os.utime(path, (when, when))
    for old in sorted(INBOX.glob("*.json"), key=lambda p: p.stat().st_mtime)[:-IN_THE_INBOX]:
        old.unlink()


def grouped():
    """[{ kind, times, last, versions, computers, body }]: the same fault of several computers, the newest first"""
    groups = {}
    for path in INBOX.glob("*.json"):
        body = d.load(path, {})
        if not fits(body):
            continue
        group = groups.setdefault(fault_of(body), {"reports": 0, "last": 0, "versions": set(), "computers": set(), "body": body})
        when = path.stat().st_mtime
        group["reports"] += 1
        group["versions"].add(body["version"])
        group["computers"].add(f"{body.get('maker', 'other')} {body.get('model', '')}".strip())
        if when >= group["last"]:
            group |= {"last": when, "body": body}
    return sorted(groups.values(), key=lambda g: -g["last"])


def in_words(body):
    said = [f"{name} {value}" for name in ("program", "module", "unit", "signal", "step", "error", "cause", "code", "xid", "minutes") if (value := body.get(name)) is not None]
    said += [f"{name} {', '.join(body[name])}" for name in ("libraries", "missing", "place") if body.get(name)]
    return "  ".join([body["kind"], *said])


def grouped_text():
    """Each computer tells a fault once a week, so the number of reports of a week is about that of the computers"""
    lines = []
    for g in grouped()[:60]:
        body = g["body"]
        lines += [f"{g['reports']:>5} x  {time.strftime('%Y-%m-%d %H:%M', time.localtime(g['last']))}  {in_words(body)}",
                  f"{'':10}in {', '.join(sorted(g['versions'])[:8])}; {len(g['computers'])} kinds of computer: {', '.join(sorted(g['computers'])[:6])}"]
        lines += [f"{'':10}near: {n['place']} {n['cause']}" for n in body.get("near", [])]
        if body["kind"] in ("installed", "not installed"):
            lines.append(f"{'':10}{', '.join([*body.get('graphics', []), *body.get('wifi', [])])}")
    return "\n".join(lines) or "No report came by itself"


@contextlib.contextmanager
def alone():
    import fcntl
    BASE.mkdir(parents=True, exist_ok=True, mode=0o700)
    with open(BASE / ".lock", "w", encoding="ascii") as file:
        fcntl.flock(file, fcntl.LOCK_EX)
        yield


def answer():
    config = d.load(d.CONFIG, {})
    sent = [{"id": p.stem, "sent": int(p.stat().st_mtime), "body": d.read(p, BYTES)} for p in SENT.glob("*.json")]
    return {"send": wanted(), "told": config.get("told") is True, "sent": sorted(sent, key=lambda r: -r["sent"]), "waiting": len(waiting())}


def default_choice():
    """What was chosen in the installer, else as it comes"""
    return d.load(SYSTEM / "install.json", {}).get("send", ON_AS_IT_COMES) is True


def choose(**what):
    config = d.load(d.CONFIG, {})
    d.write(d.CONFIG, {"format": 1, "send": default_choice(), **config, **what})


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
    agreed = wanted() and d.load(d.CONFIG, {}).get("told") is True
    choose(told=True, **what, **({} if agreed else {"since": int(time.time())}))
    with alone():
        if not wanted():
            empty()
    return answer()


def fail():
    asked = json.load(sys.stdin)
    with alone():
        return failed(asked) if may_send() else {"id": "", "sent": False, "body": ""}


def send_now():
    with alone():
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
