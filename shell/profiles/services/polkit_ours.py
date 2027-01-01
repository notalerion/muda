#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""What one of Muda's own programs wants the administrator's password for: polkit_ours.py MESSAGE [NUMBER]

Prints {"ask": NUMBER, "command": the whole command, "ours": {"name", "what", "names", "more", "parts"}}; a key that is not certain is left out.

pkexec shows 38 and 37 letters of a command and leaves out what is between, so its message alone proves nothing: a command
of a stranger can look like ours. The whole one stands in /proc, where the process that asks cannot change it: it runs as
root already. Every process that may be the one that asks is looked at. If they do not all say the same, or one is not
clear, nothing is said and the window shows the message as it came.
"""

import importlib.machinery
import importlib.util
import json
import os
import re
import shlex
import stat
import subprocess
import sys
from pathlib import Path

RELEASES = Path("/usr/lib/muda/releases")
TREE = Path(__file__).resolve().parents[3]
PACKAGE = r"[a-z0-9@_+][a-z0-9@._+-]{0,127}"
COMMIT = r"[0-9a-f]{40}"
SHOWN, WIDE, LONGEST = 5, 40, 4000


def of_root(path):
    """The file itself and every folder above it belong to root and nobody else can write there."""
    for part in (path, *path.parents):
        info = part.lstat()
        if info.st_uid != 0 or (not stat.S_ISLNK(info.st_mode) and info.st_mode & 0o022):
            return False
    return True


def short(command):
    """As pkexec does it"""
    return command if len(command) <= 80 else command[:38] + b" ... " + command[-37:]


def asking(proc):
    """The arguments of every program that has root's rights but was started by somebody else, as pkexec is while it asks"""
    for folder in proc.glob("[0-9]*"):
        try:
            uids = re.search(r"^Uid:\s+(\d+)\s+(\d+)", (folder / "status").read_text(errors="replace"), re.M)
            if uids and uids[1] != "0" and uids[2] == "0":
                yield (folder / "cmdline").read_bytes().split(b"\0")[1:-1]
        except (FileNotFoundError, ProcessLookupError):
            continue


def without_options(args):
    """What pkexec will start, and as whom"""
    user, args = b"root", list(args)
    while args:
        if args[0] in (b"--user", b"-u") and len(args) > 1:
            user = args[1]
            del args[:2]
        elif args[0] in (b"--disable-internal-agent", b"--keep-cwd"):
            del args[0]
        else:
            break
    return user, args


def whole(message, proc):
    """User and arguments of the command the message is about; None when that is not certain"""
    said, found = message.encode(), set()
    for given in asking(proc):
        user, args = without_options(given)
        if not args:
            continue
        line = b" ".join(args)
        # What the message makes of such letters is not known
        if re.search(rb"[^ -~]", line):
            return None
        # pkexec writes the path before a bare name, and that path is not in /proc: only the end can be compared
        if not args[0].startswith(b"/"):
            if (b"/" + line)[-37:] in said:
                return None
        elif short(line) in said:
            found.add((user, tuple(args)))
    if len(found) != 1:
        return None
    user, args = found.pop()
    return user.decode(), [a.decode() for a in args]


def packages(names):
    return bool(names) and all(re.fullmatch(PACKAGE, n) for n in names)


def parts(names):
    """How many more packages come along, from the lists of the system; None when they do not say"""
    try:
        done = subprocess.run(["/usr/bin/pacman", "-Sp", "--needed", "--print-format", "%n", "--", *names], stdin=subprocess.DEVNULL,
                              capture_output=True, text=True, timeout=3, env={"PATH": "/usr/bin", "LC_ALL": "C.UTF-8"}, check=False)
    except (OSError, subprocess.SubprocessError):
        return None
    return len(set(done.stdout.split()) - set(names)) if done.returncode == 0 else None


def store(args):
    match args:
        case ["install", *names] if packages(names):
            return {"what": "install", "names": names, "parts": parts(names)}
        case ["needed", *names] if packages(names):
            return {"what": "needed", "names": names}
        case ["remove", *names] if packages(names):
            return {"what": "remove", "names": names}
        case ["files", *given] if given and all("=" in g for g in given):
            names = [g.split("=")[0].removeprefix("+") for g in given]
            return {"what": "strangers", "names": names} if packages(names) else None
    return None


def update(args):
    match args:
        case ["start", "install", ident, *rest] if ident.isdigit() and [a for a in rest if not re.fullmatch(COMMIT, a)] in ([], ["no-point"]) and len(rest) < 3:
            return {"what": "updateNoPoint" if "no-point" in rest else "update"}
        case ["start", "renew", ident, commit] if ident.isdigit() and re.fullmatch(COMMIT, commit):
            return {"what": "renew"}
        case ["start", "point", ident] if ident.isdigit():
            return {"what": "point"}
        case ["start", "back", ident, point] if ident.isdigit() and re.fullmatch(r"[\w.:-]+", point, re.A):
            return {"what": "back", "names": [point]}
        case ["start", "undo", ident] if ident.isdigit():
            return {"what": "undo"}
        case ["pacnew", ("show" | "keep" | "take") as verb, name] if re.fullmatch(r"/etc/[\w./@+-]+", name, re.A) and ".." not in name:
            return {"what": f"pacnew-{verb}", "names": [name]}
        case ["bootmenu"] | ["prepare"]:
            return {"what": args[0]}
    return None


def accounts(args):
    match args:
        case ["guest", ("on" | "off") as way]:
            return {"what": f"guest-{way}"}
        case ["add"]:
            return {"what": "account-add"}
        case ["add", "admin"]:
            return {"what": "admin-add"}
        case ["login", "on", session] if re.fullmatch(r"[A-Za-z0-9_.-]+", session):
            return {"what": "sign-in-on"}
        case ["login", "off"]:
            return {"what": "sign-in-off"}
    return None


def locked_disks():
    """Model of each disk with a locked part that is open, as modules/accounts/system/disk-password looks for them"""
    try:
        done = subprocess.run(["/usr/bin/lsblk", "-J", "-o", "NAME,FSTYPE,TYPE,MODEL"], stdin=subprocess.DEVNULL, capture_output=True,
                              text=True, timeout=3, env={"PATH": "/usr/bin", "LC_ALL": "C.UTF-8"}, check=True)
        disks = json.loads(done.stdout)["blockdevices"]
    except (OSError, ValueError, KeyError, subprocess.SubprocessError):
        return []

    def opened(part):
        inside = part.get("children", [])
        return part["fstype"] == "crypto_LUKS" and any(c["type"] == "crypt" for c in inside) or any(map(opened, inside))

    names = [" ".join((disk["model"] or disk["name"]).split()) for disk in disks if opened(disk)]
    return ["".join(c for c in name if c.isprintable()) for name in names]


def disk_password(args):
    return {"what": "disk-password", "names": locked_disks()} if not args else None


def first_programs():
    """What the first start hands to bash (modules/first-start/programs.py), only when nobody but root can change it there"""
    asked = TREE / "modules/first-start/programs.py"
    real = Path(os.path.realpath(asked))
    for part in (asked, real, real.parent.parent / "hooks.py"):
        if not of_root(part):
            return None
    sys.dont_write_bytecode = True
    loader = importlib.machinery.SourceFileLoader("first_programs", str(real))
    programs = importlib.util.module_from_spec(importlib.util.spec_from_loader("first_programs", loader))
    loader.exec_module(programs)
    return programs.ONE_LINE_SCRIPT


def bash(args):
    match args:
        case ["-c", script, "muda-programs", *names] if packages(names) and script == first_programs():
            return {"what": "programs", "names": names}
    return None


def security(args):
    return {"what": f"security-{args[0]}"} if args in (["install"], ["remove"]) else None


OURS = {
    "modules/store/system/muda-store-root": ("Muda Store", store),
    "modules/updates/system/muda-update": ("Muda Update", update),
    "modules/accounts/system/accounts-root": ("Muda", accounts),
    "modules/accounts/system/disk-password": ("Muda", disk_password),
    "modules/security/system/setup": ("Muda", security),
}


def ours(program, args, releases=RELEASES):
    """Only a file of a release of Muda, or of the tree this file is in, and only when nobody but root can change it"""
    asked = Path(program)
    if ".." in asked.parts:
        return None
    real = Path(os.path.realpath(asked))
    if real.is_relative_to(releases) and len(real.relative_to(releases).parts) > 1:
        root = releases / real.relative_to(releases).parts[0]
    else:
        root = TREE
    # The path as asked too: a link in the folder of a user could lead elsewhere once the password is typed
    if not real.is_relative_to(root) or not real.is_file() or not of_root(real) or not of_root(asked):
        return None
    name, words = OURS.get(str(real.relative_to(root)), ("", None))
    return told(name, words(args) if words else None)


def told(name, said):
    if not said:
        return None
    names = said.get("names", [])
    cut = [n if len(n) <= WIDE else n[:WIDE - 1] + "…" for n in names[:SHOWN]]
    return {"name": name, **said, "names": cut, "more": len(names) - len(cut)}


def main(message, proc=Path("/proc")):
    found = whole(message, proc)
    if not found:
        return {}
    user, args = found
    line = shlex.join(args)
    if len(line) > LONGEST:
        line = line[:LONGEST] + " …"
    said = None
    if user == "root":
        said = told("Muda", bash(args[1:])) if args[0] == "/usr/bin/bash" else ours(args[0], args[1:])
    return {"command": line, **({"ours": said} if said else {})}


if __name__ == "__main__":
    said = {}
    try:
        said = main(sys.argv[1])
    except (OSError, ValueError, IndexError):
        pass
    print(json.dumps({"ask": sys.argv[2] if len(sys.argv) > 2 else "", **said}))
