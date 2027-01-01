#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# New: looked at switcheroo-control (a service of root on every computer, no way to keep a program off the strong card), prime-run and
# gpudetection.cpp of KIO; the names of the variables are theirs
"""Which graphics card a program uses, on a computer with a small and a strong one.

  graphics.py cards               { ok, saving, strong }: each { slot, name, asleep }, null without such a pair
  graphics.py choose ID WISH      WISH: saving, strong or program; the entries of the style follow
  graphics.py entries             { ok, run, ids }: the installed programs that have to be started by `run`
  graphics.py on PID...           { ok, on }: "strong", "saving" or "", with all that these processes started
  graphics.py words ID HOW CMD... what `run` gives to env(1)

Nothing here wakes a card that sleeps, but one: an AMD card is asked once in its life whether it is part of the processor.
"""
import array
import fcntl
import glob
import os
import re
import shlex
import struct
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import hooks  # noqa: E402

HERE = Path(__file__).resolve().parent
CHOICES = hooks.xdg("STATE") / "muda" / "graphics.json"
KINDS = hooks.xdg("STATE") / "muda" / "graphics-in-processor.json"
WISHES = ("saving", "strong")
STARTERS_OF_GAMES = {"steam", "lutris", "heroic", "com.valvesoftware.Steam", "net.lutris.Lutris", "com.heroicgameslauncher.hgl"}
OWNED = ("DRI_PRIME", "__NV_PRIME_RENDER_OFFLOAD", "__GLX_VENDOR_LIBRARY_NAME", "__VK_LAYER_NV_optimus")
WITHOUT_NVIDIA = {"VK_LOADER_DRIVERS_DISABLE": "*nvidia*"}
DEV_INFO, IDS_FLAGS_AT, FUSION = 0x16, 136, 1
AMD, INTEL, NVIDIA = "0x1002", "0x8086", "0x10de"
INTEL_BUILT_IN = "0000:00:02.0"


@dataclass(frozen=True)
class Card:
    slot: str
    vendor: str
    device: str
    driver: str
    render: str
    first: bool
    outside: bool
    asleep: bool


def text(path):
    try:
        return Path(path).read_text(errors="replace").strip()
    except OSError:
        return ""


def cards():
    found = []
    for node in sorted(glob.glob("/sys/class/drm/card[0-9]*/device/drm/renderD*")):
        device = Path(node).parents[1].resolve()
        if not text(device / "class").startswith("0x03"):
            continue
        found.append(Card(
            slot=device.name, vendor=text(device / "vendor"), device=text(device / "device"),
            driver=(device / "driver").resolve().name, render=f"/dev/dri/{Path(node).name}", first=text(device / "boot_vga") == "1",
            outside=any(text(up / "removable") == "removable" for up in (device, *device.parents)),
            asleep=text(device / "power/runtime_status") == "suspended"))
    return list({c.slot: c for c in found}.values())


def in_processor(card):
    """https://gitlab.freedesktop.org/mesa/libdrm/-/blob/main/include/drm/amdgpu_drm.h, AMDGPU_IDS_FLAGS_FUSION"""
    kinds = hooks.read_json(KINDS) or {}
    key = f"{card.vendor}:{card.device}"
    if key not in kinds:
        answer = array.array("B", bytes(IDS_FLAGS_AT + 8))
        question = struct.pack("=QII16x", answer.buffer_info()[0], len(answer), DEV_INFO)
        try:
            with open(card.render, "rb+", buffering=0) as node:
                fcntl.ioctl(node, 0x40206445, question)
        except OSError:
            return card.first
        kinds[key] = bool(struct.unpack_from("=Q", answer, IDS_FLAGS_AT)[0] & FUSION)
        hooks.write_json(KINDS, kinds)
    return kinds[key]


def is_strong(card):
    if card.vendor == AMD:
        return not in_processor(card)
    return card.vendor == NVIDIA or card.vendor == INTEL and card.slot != INTEL_BUILT_IN


def pair():
    """{ saving, strong }, or None: with one card, or two of a kind, there is nothing to choose"""
    there = cards()
    if len(there) < 2:
        return None
    strong = sorted(filter(is_strong, there), key=lambda c: not c.outside)
    saving = sorted((c for c in there if c not in strong), key=lambda c: not c.first)
    return {"saving": saving[0], "strong": strong[0]} if strong and saving else None


def variables(wish, two):
    card = two[wish]
    if card.driver == "nvidia":
        return {"__NV_PRIME_RENDER_OFFLOAD": "1", "__GLX_VENDOR_LIBRARY_NAME": "nvidia", "__VK_LAYER_NV_optimus": "NVIDIA_only"}
    chosen = {"DRI_PRIME": "pci-" + re.sub(r"[:.]", "_", card.slot)}
    if wish == "saving" and two["strong"].driver == "nvidia":
        chosen |= WITHOUT_NVIDIA
    return chosen


def folders():
    return [Path(root, "applications") for root in (hooks.xdg("DATA"), *(os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":")) if root]


def entry_of(app):
    for folder in folders():
        for path in (folder / f"{app}.desktop", folder / f"{app.replace('-', '/', 1)}.desktop"):
            if path.is_file():
                return text(path)
    return ""


def main_part(entry):
    lines = entry.partition("[Desktop Entry]")[2].partition("\n[")[0].splitlines()
    return dict(reversed([(k.strip(), v.strip()) for k, _, v in (line.partition("=") for line in lines)]))


def starts_games(command):
    return any(word in STARTERS_OF_GAMES or os.path.basename(word) in STARTERS_OF_GAMES for word in command[:12])


def asks(entry):
    says = main_part(entry)
    if "true" in (says.get("PrefersNonDefaultGPU", "").lower(), says.get("X-KDE-RunOnDiscreteGpu", "").lower()):
        return True
    try:
        return starts_games(shlex.split(says.get("Exec", "")))
    except ValueError:
        return False


def choices():
    kept = (hooks.read_json(CHOICES) or {}).get("programs")
    return {k: v for k, v in kept.items() if v in WISHES} if isinstance(kept, dict) else {}


def chosen(app):
    """A game of Lutris is started by `lutris`, its entry is net.lutris.Lutris"""
    short = app.lower().rpartition(".")[2]
    kept = choices()
    return kept.get(app) or next((v for k, v in kept.items() if short and k.lower().rpartition(".")[2] == short), "")


def words(app, how="", *command):
    two = pair()
    wish = "strong" if how == "--strong" else chosen(app)
    if not wish and (how == "--game" or starts_games(command) or asks(entry_of(app))):
        wish = "strong"
    if two and wish:
        ours = [name for name, value in WITHOUT_NVIDIA.items() if os.environ.get(name) == value]
        print(*(f"-u {name}" for name in (*OWNED, *ours)), *(f"{k}={v}" for k, v in variables(wish, two).items()))


def model(card):
    maker, name, inside = "", "", False
    for line in text("/usr/share/hwdata/pci.ids").splitlines():
        if not inside:
            inside = line.startswith(card.vendor[2:] + "  ")
            maker = line[6:] if inside else ""
        elif not line.startswith(("\t", "#")):
            break
        elif line.startswith(f"\t{card.device[2:]}  "):
            name = line[7:]
            break
    maker = {AMD: "AMD", INTEL: "Intel", NVIDIA: "NVIDIA"}.get(card.vendor, maker)
    marketed = re.search(r"\[([^\]]+)\]\s*$", name)
    return f"{maker} {marketed[1] if marketed else name}".strip()


def show_cards():
    two = pair() or {}
    return {"ok": True, **{wish: {"slot": two[wish].slot, "name": model(two[wish]), "asleep": two[wish].asleep} if two else None for wish in WISHES}}


def entries():
    kept = choices()
    if not pair():
        return {"ok": True, "run": str(HERE / "run"), "ids": []}
    asking = {p.stem for folder in folders()[1:] for p in folder.glob("*.desktop") if asks(text(p))}
    return {"ok": True, "run": str(HERE / "run"), "ids": sorted(asking | set(kept))}


def choose(app, wish):
    if not app or "/" in app or wish not in (*WISHES, "program"):
        raise ValueError("not a program or not a card")
    with hooks.locked(CHOICES.with_suffix(".lock")):
        kept = hooks.read_json(CHOICES) or {}
        programs = {k: v for k, v in choices().items() if k != app} | ({app: wish} if wish in WISHES else {})
        hooks.write_json(CHOICES, {**kept, "programs": programs})
    names = HERE.parent / "apps" / "apply.py"
    if names.is_file():
        subprocess.run([sys.executable, "-I", str(names), "refresh"], check=False, stdout=subprocess.DEVNULL, timeout=30)
    return {"ok": True}


def with_children(pids):
    below = {}
    for stat in glob.glob("/proc/[0-9]*/stat"):
        pid, _, rest = text(stat).partition(" ")
        if rest:
            below.setdefault(rest.rpartition(")")[2].split()[1], []).append(pid)
    found, open_ones = set(), list(pids)
    while open_ones:
        pid = open_ones.pop()
        if pid not in found:
            found.add(pid)
            open_ones += below.get(pid, [])
    return found


def used_by(pid):
    """Slots of the cards that work for it. The driver of NVIDIA has no such list: there an open card counts"""
    slots = set()
    for link in glob.glob(f"/proc/{pid}/fd/*"):
        try:
            target = os.readlink(link)
        except OSError:
            continue
        if re.fullmatch(r"/dev/nvidia\d+", target):
            for known in glob.glob("/proc/driver/nvidia/gpus/*/information"):
                if re.search(rf"^Device Minor:\s*{target[11:]}$", text(known), re.M):
                    slots.add(known.split("/")[-2])
        elif target.startswith("/dev/dri/"):
            told = text(link.replace("/fd/", "/fdinfo/"))
            slot = re.search(r"^drm-pdev:\s*(\S+)", told, re.M)
            if slot and re.search(r"^drm-engine-(?!capacity)[^:]+:\s*[1-9]", told, re.M):
                slots.add(slot[1])
    return slots


def runs_on(*pids):
    two = pair()
    slots = set().union(*(used_by(p) for p in with_children(pids))) if two else set()
    return {"ok": True, "on": next((wish for wish in ("strong", "saving") if two and two[wish].slot in slots), "")}


def main(args):
    if args[:1] == ["words"]:
        words(*args[1:])
    else:
        hooks.serve({"cards": show_cards, "choose": choose, "entries": entries, "on": runs_on})


if __name__ == "__main__":
    main(sys.argv[1:])
