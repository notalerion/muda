#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Programs with a window whose files were replaced since they started (service updates.stillOld). One line of JSON.

  oldprograms.py look            { ok, programs: [{ pid, windows }] }, a window as openagain.py tells it
  oldprograms.py close PID       closes its windows as the cross does and waits until it has ended:
                                 { ok, gone, windows }: how many are still open

New: looked at needrestart (https://github.com/liske/needrestart), which reads /proc as root and names services, not windows
"""
import os
import pathlib
import re
import select
import sys

sys.dont_write_bytecode = True
import openagain  # noqa: E402
from programdata import answer, flatpak_of, press_cross  # noqa: E402

GONE = " (deleted)"
OF_PACKAGES = ("/usr/", "/opt/")
INTERPRETER = re.compile(r"(python|perl|ruby|node|electron|java|gjs|bash|sh)[\d.]*")
CLOSES_AT_ONCE = 10
ASKS_FIRST = 110


def started(pid):
    ticks = int(pathlib.Path(f"/proc/{pid}/stat").read_text(errors="replace").rpartition(")")[2].split()[19])
    boot = int(re.search(r"^btime (\d+)", pathlib.Path("/proc/stat").read_text(), re.M)[1])
    return boot + ticks / os.sysconf("SC_CLK_TCK")


def script_of(pid):
    words = [os.fsdecode(w) for w in openagain.proc(pid, "cmdline").split(b"\0")[1:]]
    return next((w for w in words if w.startswith(OF_PACKAGES) and os.path.isfile(w)), "")


def is_old(pid):
    if files := flatpak_of(pid, "app-path"):
        app = pathlib.Path(files).parent
        active = app.parent / "active"
        return active.exists() and active.resolve() != app.resolve()
    exe = openagain.proc(pid, "exe")
    if not exe.startswith(OF_PACKAGES):
        return False
    if exe.endswith(GONE):
        return True
    script = script_of(pid) if INTERPRETER.fullmatch(os.path.basename(exe)) else ""
    return script != "" and os.stat(script).st_ctime > started(pid)


def was_replaced(pid):
    try:
        return is_old(pid)
    except (OSError, ValueError):
        return False


def look():
    programs = {}
    for window in openagain.look():
        programs.setdefault(window["group"], []).append(window)
    return {"ok": True, "programs": [{"pid": pid, "windows": windows} for pid, windows in programs.items() if pid > 0 and was_replaced(pid)]}


def windows_of(pid):
    return [w["address"] for w in openagain.ask("clients") if w.get("pid") == pid]


def close(pid):
    ended_before = {"ok": True, "gone": True, "windows": 0}
    try:
        program = os.pidfd_open(pid)
    except ProcessLookupError:
        return ended_before
    number_is_of_another = not was_replaced(pid)
    if number_is_of_another:
        return ended_before
    press_cross(windows_of(pid))
    end = select.poll()
    end.register(program, select.POLLIN)
    gone = bool(end.poll(CLOSES_AT_ONCE * 1000)) or bool(windows_of(pid)) and bool(end.poll(ASKS_FIRST * 1000))
    return {"ok": True, "gone": gone, "windows": 0 if gone else len(windows_of(pid))}


def main(*args):
    match args:
        case ["look"]:
            return look()
        case ["close", pid] if pid.isdecimal() and int(pid) > 0:
            return close(int(pid))
    sys.exit(__doc__)


if __name__ == "__main__":
    answer(main)
