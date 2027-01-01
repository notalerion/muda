#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# New: looked at Flatseal (a program of its own, every right by its name) and at KDE's page for Flatpak permissions
"""What a program from Flathub may reach, and the same with less or more: files and the network, for this user.

  rights.py look ENTRY                   { ok, flatpak, files: [{ place, kind, name, write, on, added }], network, hasNetwork, devices, sound, free, changed }
  rights.py files ENTRY on|off PLACE     a place of `look`
  rights.py add ENTRY FOLDER
  rights.py network ENTRY on|off
  rights.py back ENTRY                   only what was changed here, and is still as we set it

ENTRY is an id of the menu. `free`: it can start programs outside of its box, so no border holds.
Flatpak says what counts, all overrides in it (`flatpak info --show-permissions`). Written is only overrides/ID of the user,
line by line; flatpak-rights.json has what stood there before: { ID: { files: { PLACE: [before, ours] }, network: [before, ours] } }.
`error`: unsure, gone, reserved, hidden, home, letters, or what the system said.
https://docs.flatpak.org/en/latest/sandbox-permissions.html
"""

import os
import re
import subprocess
import sys
from pathlib import Path

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[3]
sys.path[:0] = [os.environ.get("MUDA_MODULES_ROOT") or str(ROOT / "modules"), str(ROOT / "themes")]
import hooks  # noqa: E402
import ini  # noqa: E402
from flatpak import items, place, rights_in  # noqa: E402
from programdata import HOME, No, answer, flatpak_program, menu  # noqa: E402

STATE = hooks.state_dir()
NOTE = STATE / "flatpak-rights.json"
ALL = ("host", "home", "/", "~")
KINDS = {"xdg-documents": "documents", "xdg-download": "downloads", "xdg-pictures": "pictures", "xdg-music": "music", "xdg-videos": "videos", "xdg-desktop": "desktop",
         "/media": "drives", "/run/media": "drives", "/mnt": "drives"}
NO_FILES_OF_A_PERSON = re.compile(r"(xdg-run|host-(os|etc|root|reset)|host:reset|/run|/var|/sys|/dev)(/|$)|/tmp$")
SETTINGS = re.compile(r"(xdg-(config|data|cache)|~/\.(config|local|cache|themes|icons|fonts))(/|$)")
# https://github.com/flatpak/flatpak/blob/1.18.6/common/flatpak-exports.c (dont_export_in)
RESERVED = {"app", "bin", "boot", "dev", "etc", "lib", "lib32", "lib64", "proc", "root", "sbin", "sys", "usr", "var"}
STARTS_OTHERS = re.compile(r"\*|org\.\*|org\.freedesktop\.(\*|Flatpak(\..*)?|systemd1(\..*)?)")
WITH_A_MEANING = re.compile(r"[:;\\\x00-\x1f\x7f\udc80-\udcff]")


def app_of(entry):
    entries = menu()
    if entry not in entries:
        raise No("unsure")
    app = entries[entry]["flatpak"]
    return app and flatpak_program(app)["id"]


def asked(app, what):
    done = subprocess.run(["flatpak", "info", what, app], capture_output=True, text=True, errors="surrogateescape", timeout=20)
    if done.returncode:
        raise OSError(done.stderr.strip() or "missing")
    return ini.read(done.stdout)


def granted(said):
    return {place(i): i for i in items(said.get("Context", {}).get("filesystems")) if not i.startswith("!")}


def listed(said, key):
    return set(items(said.get("Context", {}).get(key)))


def is_free(said):
    """Who reaches one of these on the bus has others started outside of the box"""
    return "session-bus" in listed(said, "sockets") or any(how in ("talk", "own") and STARTS_OTHERS.fullmatch(name) for name, how in said.get("Session Bus Policy", {}).items())


def override(app):
    base = Path(os.environ.get("FLATPAK_USER_DIR") or hooks.xdg("DATA") / "flatpak")
    return (base / "overrides" / app).resolve()


def kind_of(where):
    if where in ALL:
        return "all"
    return KINDS.get(where) or next((k for p, k in KINDS.items() if p.startswith("/") and where.startswith(p + "/") and where.count("/") <= p.count("/") + 1), "folder")


def is_shown(item):
    where = place(item)
    if where.startswith("/run/media"):
        return True
    return not NO_FILES_OF_A_PERSON.match(where) and not (SETTINGS.match(where) and item.endswith(":ro"))


def files(came, counts, theirs):
    """One line for each kind of place, for the folders one each"""
    wanted = {p: i for p, i in {**{place(i): i.removeprefix("!") for i in theirs}, **came, **counts}.items() if is_shown(i)}
    lines = {}
    for where, item in sorted(wanted.items()):
        kind = kind_of(where)
        line = lines.setdefault(where if kind == "folder" else kind, {"place": where, "kind": kind, "name": where.replace(f"{HOME}/", "~/", 1), "write": False, "on": False, "added": True, "items": {}})
        line["items"][where] = item
        line["on"] |= where in counts
        line["added"] &= where not in came
        line["write"] |= not item.endswith(":ro")
    return sorted(lines.values(), key=lambda f: (f["kind"] == "folder", f["kind"] != "all", f["name"]))


def state(app):
    came, now = asked(app, "--show-metadata"), asked(app, "--show-permissions")
    return came, now, files(granted(came), granted(now), rights_in(hooks.read(override(app))))


def noted():
    note = hooks.read_json(NOTE) if NOTE.exists() else {}
    return note if isinstance(note, dict) else {}


def standing(text):
    """What the file of the user says about each place, and about the network"""
    shared = items(ini.read(text).get("Context", {}).get("shared"))
    return {place(i): i for i in rights_in(text)}, next((i for i in reversed(shared) if i in ("network", "!network")), None)


def still_ours(app):
    mine = noted().get(app, {})
    places, network = standing(hooks.read(override(app)))
    kept = {"files": {p: pair for p, pair in mine.get("files", {}).items() if places.get(p) == pair[1]}}
    return {**kept, "network": mine["network"]} if mine.get("network") and mine["network"][1] == network else kept


def look(entry):
    app = app_of(entry)
    if not app:
        return {"ok": True, "flatpak": False}
    came, now, lines = state(app)
    mine = still_ours(app)
    return {"ok": True, "flatpak": True, "files": [{k: v for k, v in f.items() if k != "items"} for f in lines], "network": "network" in listed(now, "shared"),
            "hasNetwork": "network" in listed(came, "shared"), "devices": "all" in listed(now, "devices"), "sound": "pulseaudio" in listed(now, "sockets"),
            "free": is_free(now), "changed": bool(mine["files"] or mine.get("network"))}


def write(app, places=None, network=False):
    """places: { PLACE: item or None }, None: our user says nothing about it. network: an item, None, or False: as it is"""
    path = override(app)
    text = hooks.read(path)
    there = rights_in(text)
    changes = {}
    if places:
        left = [places.get(place(i), i) for i in there]
        new = [i for p, i in places.items() if p not in {place(t) for t in there}]
        changes["Context", "filesystems"] = "".join(f"{i};" for i in [*left, *new] if i) or None
    if network is not False:
        rest = [i for i in items(ini.read(text).get("Context", {}).get("shared")) if i not in ("network", "!network")]
        changes["Context", "shared"] = "".join(f"{i};" for i in [*rest, network] if i) or None
    fresh = ini.patched(text, changes)
    if fresh.strip():
        hooks.write(path, fresh)
    elif path.exists():
        path.unlink()


def change(app, places=None, network=False):
    """The note is there before the file, so that a cut in between loses nothing of what the user had"""
    note, mine = noted(), still_ours(app)
    before, had = standing(hooks.read(override(app)))
    places = places or {}
    for where, item in places.items():
        first = mine["files"].pop(where, [before.get(where)])[0]
        if item != first:
            mine["files"][where] = [first, item]
    if network is not False:
        first = mine.pop("network", [had])[0]
        if network != first:
            mine["network"] = [first, network]
    kept = {k: v for k, v in note.items() if k != app} | ({app: mine} if mine["files"] or mine.get("network") else {})
    if kept or NOTE.exists():
        hooks.write_json(NOTE, kept)
    write(app, places, network)


def wished(first, grants, want, explicit):
    """The user's own line where that is enough, else one of ours"""
    if first is not None:
        return first if first.startswith("!") != want else explicit
    return None if grants == want else explicit


def set_files(app, word, where):
    came, _, lines = state(app)
    line = next((f for f in lines if f["place"] == where), None)
    if line is None:
        raise No("gone")
    on, mine, granted_first = word == "on", still_ours(app)["files"], granted(came)
    before, _ = standing(hooks.read(override(app)))
    change(app, {p: wished(mine.get(p, [before.get(p)])[0], p in granted_first, on, item if on else f"!{p}") for p, item in line["items"].items()})
    if on and not any(f["on"] for f in state(app)[2] if f["place"] == where):
        change(app, line["items"])


def set_network(app, word):
    on, first = word == "on", still_ours(app).get("network", [standing(hooks.read(override(app)))[1]])[0]
    came, _, _ = state(app)
    change(app, network=wished(first, "network" in listed(came, "shared"), on, "network" if on else "!network"))
    if on and "network" not in listed(asked(app, "--show-permissions"), "shared"):
        change(app, network="network")


def add(app, folder):
    real = Path(os.path.realpath(folder))
    if not real.is_dir():
        raise No("gone")
    if real == HOME.resolve() or real in HOME.resolve().parents:
        raise No("home")
    if real.parts[1] in RESERVED or real == Path("/tmp") or real.parts[1] == "run" and real.parts[:3] != ("/", "run", "media"):
        raise No("reserved")
    if real.is_relative_to(HOME.resolve()) and real.relative_to(HOME.resolve()).parts[0].startswith("."):
        raise No("hidden")
    if WITH_A_MEANING.search(str(real)) or str(real) != str(real).strip():
        raise No("letters")
    change(app, {str(real): str(real)})


def back(app):
    mine = still_ours(app)
    change(app, {p: pair[0] for p, pair in mine["files"].items()}, mine["network"][0] if mine.get("network") else False)


CHANGING = {"files": set_files, "network": set_network, "add": add, "back": back}


def main(verb, entry, *args):
    if verb != "look":
        app = app_of(entry)
        if not app:
            raise No("unsure")
        with hooks.locked(STATE / "flatpak-rights.lock"):
            CHANGING[verb](app, *args)
    return look(entry)


if __name__ == "__main__":
    answer(main)
