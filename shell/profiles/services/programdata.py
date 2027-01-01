#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# New: looked at `flatpak uninstall --delete-data` (deletes, only on uninstalling) and at storage.py
"""The settings and data of one program: how large, put aside, brought back. Nothing is deleted here, only renamed or put into the bin.

  programdata.py look ENTRY          { ok, why, shared, size, folders, aside: [{ key, at, goes, size }] }; ENTRY is an id of the menu
  programdata.py begin ENTRY NAME    closes the program, then puts its folders aside: { ok, error }
  programdata.py back ENTRY KEY      closes it, puts what is there now aside and brings KEY back: { ok, error }
  programdata.py left KIND KEY       after uninstalling, KIND flatpak or system, KEY of the store: { ok, size, mark }, 0 when there is nothing to say
  programdata.py bin KIND KEY MARK   into the bin what `left` told of: { ok, error }, "changed" when it is not the same any more
  programdata.py tidy                what lay aside for 30 days goes into the bin: { ok, kept }

Sure is only ~/.var/app/ID of a Flatpak (https://docs.flatpak.org/en/latest/sandbox-permissions.html) and what programdata.json
lists with its source. `why` and `error`: unsure, shared, link, elsewhere, none, open, held, installed, gone, or what the system said.
Aside is DATA/muda/put-aside/KEY: record.json is written before the first folder moves, so a cut in between loses nothing.
"""

import contextlib
import errno
import fcntl
import fnmatch
import hashlib
import json
import math
import os
import re
import select
import signal
import stat
import subprocess
import sys
import time
from pathlib import Path

sys.dont_write_bytecode = True
import storage  # noqa: E402

HOME = Path.home()
DATA = Path(os.environ.get("XDG_DATA_HOME") or HOME / ".local/share")
CONFIG = Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config")
ASIDE = DATA / "muda/put-aside"
FLATPAKS = (DATA / "flatpak", Path("/var/lib/flatpak"))
SHARED_DATA = [Path(p) for p in (os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":") if p]
PLACES = [p / "applications" for p in dict.fromkeys([DATA, *(f / "exports/share" for f in FLATPAKS), *SHARED_DATA])]
LISTED = json.loads(Path(__file__).with_name("programdata.json").read_text())["programs"]
FLATPAK_ID = re.compile(r"[A-Za-z_][\w-]*(\.[A-Za-z_][\w-]*){2,}", re.A)
KEY = re.compile(r"[A-Za-z_][\w.-]*\.\d{8}-\d{6}", re.A)
NETWORK = {"nfs", "nfs4", "cifs", "smb3", "9p", "ceph", "afs", "fuse.sshfs", "fuse.rclone", "fuse.gvfsd-fuse", "fuse.kio-fuse"}
KEPT_DAYS = 30
TO_CLOSE = 10
TO_END = 5
WITHOUT_WINDOW = 3


class No(Exception):
    """Nothing was changed; the word says why."""


def menu():
    """{ id: { flatpak, name, shown } }, the first place wins, as in the menu"""
    found = {}
    for place in PLACES:
        for file in sorted(place.glob("*.desktop")):
            if file.stem in found:
                continue
            try:
                text = file.read_text(errors="replace").split("\n[Desktop Action", 1)[0]
            except OSError:
                continue
            value = {k: v.strip() for k, v in re.findall(r"^(X-Flatpak|Name|NoDisplay|Hidden)\s*=(.*)$", text, re.M)}
            found[file.stem] = {"flatpak": value.get("X-Flatpak", ""), "name": value.get("Name", file.stem),
                                "shown": "true" not in (value.get("NoDisplay"), value.get("Hidden"))}
    return found


def flatpak_program(app):
    if not FLATPAK_ID.fullmatch(app):
        raise No("unsure")
    return {"id": app, "flatpak": True, "folders": [HOME / ".var/app" / app], "names": [app], "runs": "", "sharedWith": []}


def listed_program(name, among="names"):
    for one in LISTED:
        if name in one[among]:
            return {**one, "flatpak": False, "folders": [Path(f.replace("~", str(HOME), 1).replace("$CONFIG", str(CONFIG), 1)) for f in one["folders"]]}
    raise No("unsure")


def program_of(entry, entries):
    if entry not in entries:
        raise No("unsure")
    app = entries[entry]["flatpak"]
    return flatpak_program(app) if app else listed_program(entry)


def others(program, entry, entries):
    """Names of other programs of the menu that keep theirs in the same folder"""
    def same(stem, one):
        if program["flatpak"]:
            return one["flatpak"] == program["id"]
        return not one["flatpak"] and stem not in program["names"] and any(fnmatch.fnmatchcase(stem, p) for p in program["sharedWith"])

    return sorted({one["name"] for stem, one in entries.items() if stem != entry and one["shown"] and same(stem, one)})


def home_kinds():
    """The file systems mounted where the home folder lies, one over the other: autofs below nfs4"""
    return storage.hooks.asked(["findmnt", "-n", "-o", "FSTYPE", "-T", os.path.realpath(HOME)])[1].split()


def check(folder):
    """A real folder of this user, on the disk of the home folder, reached without a link"""
    if HOME not in folder.parents or ".." in folder.parts:
        raise No("elsewhere")
    step = HOME
    for part in folder.relative_to(HOME).parts:
        step /= part
        info = os.lstat(step)
        if stat.S_ISLNK(info.st_mode):
            raise No("link")
        if not stat.S_ISDIR(info.st_mode) or info.st_uid != os.getuid() or info.st_dev != os.stat(HOME).st_dev:
            raise No("elsewhere")
    real = os.path.realpath(folder)
    if any(m == real or m.startswith(real + "/") for m in storage.mounts()) or not (kinds := home_kinds()) or NETWORK.intersection(kinds):
        raise No("elsewhere")


def present(program):
    """Its folders that are there, each one checked"""
    there = [f for f in program["folders"] if os.path.lexists(f)]
    for folder in there:
        check(folder)
    return there


def size_of(folders):
    return sum(storage.sizes(*folders).values())


def no_if_blind(error):
    """Not that a process is gone, but that nothing more can be opened: then nobody can say what runs"""
    if error.errno in (errno.EMFILE, errno.ENFILE, errno.ENOMEM):
        raise No("open") from None


def flatpak_of(pid, key="name"):
    """What the box of a process says of itself, "" for one without a box"""
    try:
        with open(f"/proc/{pid}/root/.flatpak-info", encoding="utf-8", errors="replace") as file:
            found = re.search(rf"^{key}=(.+)$", file.read(), re.M)
            return found[1].strip() if found else ""
    except OSError as error:
        no_if_blind(error)
        return ""


def belongs(pid, program):
    if program["flatpak"]:
        return flatpak_of(pid) == program["id"]
    try:
        runs = os.readlink(f"/proc/{pid}/exe").removesuffix(" (deleted)")
    except OSError:
        return False
    exact = re.fullmatch(re.escape(program["runs"]) + r"(-[\d.]+)?", runs)
    return bool(exact or program["runs"].endswith("/") and runs.startswith(program["runs"])) and not flatpak_of(pid)


def mine():
    for name in os.listdir("/proc"):
        try:
            if name.isdigit() and int(name) != os.getpid() and os.stat(f"/proc/{name}").st_uid == os.getuid():
                yield int(name)
        except OSError:
            continue


def numbers(program):
    return {pid for pid in mine() if belongs(pid, program)}


@contextlib.contextmanager
def running(program):
    """{ pid: pidfd }: a number that is used again is never meant. Who cannot be held may still run, so that is No"""
    found = {}
    try:
        for pid in numbers(program):
            try:
                found[pid] = os.pidfd_open(pid)
            except ProcessLookupError:
                continue
            except OSError:
                raise No("open") from None
        yield {pid: held for pid, held in found.items() if belongs(pid, program)}
    finally:
        for held in found.values():
            os.close(held)


def flatpak_says_running(program):
    if not program["flatpak"]:
        return False
    done = subprocess.run(["flatpak", "ps", "--columns=application"], capture_output=True, text=True, timeout=10)
    return done.returncode != 0 or program["id"] in done.stdout.split()


def is_held(folders):
    inside = tuple(f"{os.path.realpath(f)}/" for f in folders)
    for pid in mine():
        try:
            if any(os.readlink(f"/proc/{pid}/fd/{fd}").startswith(inside) for fd in os.listdir(f"/proc/{pid}/fd")):
                return True
        except OSError as error:
            no_if_blind(error)
    return False


def windows():
    try:
        return json.loads(subprocess.run(["hyprctl", "-j", "clients"], capture_output=True, text=True, timeout=5).stdout)
    except (OSError, ValueError, subprocess.TimeoutExpired):
        raise No("open") from None


def windows_of(pids):
    """An X11 program inside a container gives a number of its own: then nobody knows whose window it is, and nothing is ended"""
    users = set(mine())
    shown = windows()
    if any(w.get("xwayland") and w.get("pid") not in users for w in shown):
        raise No("open")
    return [w["address"] for w in shown if w.get("pid") in pids and re.fullmatch(r"0x[0-9a-f]+", str(w.get("address")))]


def wait_for_end(held, seconds):
    poll = select.poll()
    for one in held.values():
        poll.register(one, select.POLLIN)
    poll.poll(seconds * 1000)


def ended(program, seconds, enough=lambda: False):
    until = time.monotonic() + seconds
    while True:
        with running(program) as held:
            if not held:
                return True
            if time.monotonic() > until or enough():
                return False
            wait_for_end(held, 0.5)


def end(program):
    with running(program) as held:
        if windows_of(held):
            raise No("open")
        for one in held.values():
            try:
                signal.pidfd_send_signal(one, signal.SIGTERM)
            except ProcessLookupError:
                continue


def press_cross(addresses):
    for address in addresses:
        subprocess.run(["hyprctl", "dispatch", f'hl.dsp.window.close({{ window = "address:{address}" }})'], capture_output=True, timeout=5)


def close(program):
    """As the cross of each window does. What asks "Save?" keeps its window, and then nothing happens"""
    there = numbers(program)
    if there:
        press_cross(windows_of(there))
        asked = last_window = time.monotonic()

        def answered():
            nonlocal last_window
            now = time.monotonic()
            if windows_of(numbers(program)):
                last_window = now
                return now - asked > TO_CLOSE
            return now - last_window >= WITHOUT_WINDOW

        if not ended(program, math.inf, answered):
            end(program)
            if not ended(program, TO_END):
                raise No("open")
    until = time.monotonic() + TO_END
    while flatpak_says_running(program):
        if time.monotonic() > until:
            raise No("open")
        time.sleep(0.2)


def write_record(folder, record):
    with open(folder / "record.json", "x", encoding="utf-8") as file:
        json.dump(record, file)
        file.flush()
        os.fsync(file.fileno())


def put_aside(program, folders, name):
    """All of them or none"""
    now = time.time()
    place = ASIDE / f"{program['id']}.{time.strftime('%Y%m%d-%H%M%S', time.localtime(now))}"
    place.mkdir(mode=0o700)
    moved = []
    try:
        write_record(place, {"format": 1, "program": program["id"], "flatpak": program["flatpak"], "name": name, "at": now, "folders": [str(f) for f in folders]})
        for at, folder in enumerate(folders):
            os.rename(folder, place / str(at))
            moved.append((place / str(at), folder))
    except OSError:
        for there, folder in reversed(moved):
            os.rename(there, folder)
        drop_empty(place)
        raise
    return place


def drop_empty(place):
    """Only when no folder of a program is left in it"""
    if [e.name for e in os.scandir(place)] in ([], ["record.json"]):
        (place / "record.json").unlink(missing_ok=True)
        place.rmdir()


def record_of(place):
    try:
        record = json.loads((place / "record.json").read_text())
        lies = [(place / str(at), Path(folder)) for at, folder in enumerate(record["folders"]) if (place / str(at)).is_dir() and not (place / str(at)).is_symlink()]
        return {**record, "place": place, "lies": lies, "since": max(float(record["at"]), place.stat().st_ctime)} if record["format"] == 1 and lies else None
    except (OSError, ValueError, KeyError, TypeError):
        return None


def never_moved(record):
    """Named, but not lying there: a cut came before its turn, or it is back already"""
    return {Path(f) for f in record["folders"]} - {folder for _, folder in record["lies"]}


def records():
    if not ASIDE.is_dir():
        return []
    found = [record_of(Path(e.path)) for e in os.scandir(ASIDE) if e.is_dir(follow_symlinks=False) and KEY.fullmatch(e.name)]
    return sorted((r for r in found if r), key=lambda r: -r["at"])


def records_of(program):
    return [r for r in records() if r["program"] == program["id"] and r["flatpak"] == program["flatpak"]]


def ready(entry):
    """The program and its folders, or No"""
    entries = menu()
    program = program_of(entry, entries)
    if others(program, entry, entries):
        raise No("shared")
    return program, present(program)


def look(entry):
    entries = menu()
    said = {"ok": True, "why": "", "shared": [], "size": 0, "folders": [], "aside": []}
    try:
        program = program_of(entry, entries)
        said["shared"] = others(program, entry, entries)
        if said["shared"]:
            raise No("shared")
        said["aside"] = [{"key": r["place"].name, "at": r["at"], "goes": r["since"] + KEPT_DAYS * 86400, "size": size_of([r["place"]])} for r in records_of(program)]
        folders = present(program)
        if not folders:
            raise No("none")
        said["folders"] = [f"~/{f.relative_to(HOME)}" for f in folders]
        said["size"] = size_of(folders)
    except No as word:
        said["why"] = str(word)
    return said


def closed(entry, also=()):
    program, folders = ready(entry)
    close(program)
    if is_held([*folders, *also]):
        raise No("held")
    return program, present(program)


def begin(entry, name):
    program, folders = closed(entry)
    if not folders:
        raise No("none")
    put_aside(program, folders, name)
    return {"ok": True}


def back(entry, key):
    program, _ = ready(entry)
    record = next((r for r in records_of(program) if r["place"].name == key), None)
    if not record or any(folder not in program["folders"] for _, folder in record["lies"]):
        raise No("gone")
    program, folders = closed(entry, [record["place"]])
    in_the_way = [f for f in folders if f not in never_moved(record)]
    now = put_aside(program, in_the_way, record["name"]) if in_the_way else None
    done = []
    try:
        for there, folder in record["lies"]:
            folder.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
            if folder.parent != HOME:
                check(folder.parent)
            if os.path.lexists(folder):
                raise No("held")
            os.rename(there, folder)
            done.append((there, folder))
    except (OSError, No):
        for there, folder in reversed(done):
            os.rename(folder, there)
        if now:
            for there, folder in record_of(now)["lies"]:
                if not os.path.lexists(folder):
                    os.rename(there, folder)
            drop_empty(now)
        raise
    drop_empty(record["place"])
    return {"ok": True}


def ids_shortened_to(key):
    return key, f"{key}.desktop"


def left_by(kind, key):
    """The program of an uninstalled key of the store with its folders, or No"""
    entries = menu()
    if kind == "flatpak":
        ids = [i for i in ids_shortened_to(key) if FLATPAK_ID.fullmatch(i) and os.path.lexists(HOME / ".var/app" / i)]
        if len(ids) != 1:
            raise No("none")
        program = flatpak_program(ids[0])
        installed = any(os.path.lexists(f / "app" / ids[0] / "current") for f in FLATPAKS) or any(e["flatpak"] == ids[0] for e in entries.values())
    else:
        program = listed_program(re.sub(r"^(package|aur):", "", key), "packages")
        installed = any(name in entries and not entries[name]["flatpak"] for name in program["names"])
    if installed:
        raise No("installed")
    if others(program, "", entries):
        raise No("shared")
    folders = present(program)
    if not folders:
        raise No("none")
    return program, folders


def mark_of(folders):
    """Another one as soon as anything in them was written, added or taken away"""
    seen = hashlib.sha256()
    for folder in folders:
        for place, inside, files in os.walk(folder):
            inside.sort()
            for path in (place, *(os.path.join(place, name) for name in sorted(files))):
                with contextlib.suppress(OSError):
                    now = os.lstat(path)
                    seen.update(os.fsencode(path) + b"\0%d %d\n" % (now.st_size, now.st_mtime_ns))
    return seen.hexdigest()


def left(kind, key):
    try:
        folders = left_by(kind, key)[1]
        return {"ok": True, "size": size_of(folders), "mark": mark_of(folders)}
    except No:
        return {"ok": True, "size": 0, "mark": ""}


def bin_left(kind, key, mark):
    program, folders = left_by(kind, key)
    if numbers(program) or flatpak_says_running(program):
        raise No("open")
    if is_held(folders):
        raise No("held")
    if mark_of(folders) != mark:
        raise No("changed")
    for folder in folders:
        storage.hooks.to_bin(folder)
    return {"ok": True}


def tidy():
    kept = records()
    old = [r for r in kept if time.time() - r["since"] > KEPT_DAYS * 86400]
    for record in old:
        storage.hooks.to_bin(record["place"])
    return {"ok": True, "kept": len(kept) - len(old)}


READING = {"look": look, "left": left}
CHANGING = {"begin": begin, "back": back, "bin": bin_left, "tidy": tidy}


def main(verb, *args):
    if verb in READING:
        return READING[verb](*args)
    if verb == "tidy" and not ASIDE.is_dir():
        return {"ok": True, "kept": 0}
    ASIDE.mkdir(mode=0o700, parents=True, exist_ok=True)
    check(ASIDE)
    with open(ASIDE / ".lock", "w", encoding="ascii") as mark:
        fcntl.flock(mark, fcntl.LOCK_EX)
        return CHANGING[verb](*args)


def answer(main):
    try:
        said = main(*sys.argv[1:])
    except No as word:
        said = {"ok": False, "error": str(word)}
    except OSError as error:
        said = {"ok": False, "error": error.strerror or str(error)}
    except (ValueError, KeyError, TypeError, subprocess.SubprocessError) as error:
        said = {"ok": False, "error": str(error)}
    print(json.dumps(said))


if __name__ == "__main__":
    answer(main)
