#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""The Run box (Super+R): opens what the user typed, as the user.

  run.py history        JSON: { ok, history: [...], browse: true when a file chooser is there }
  run.py open TEXT      an address, a file or folder, or a command: { ok, command: [...] } for the shell to
                        start; ok false when there is no such thing
  run.py remember TEXT  put it on top of the history
  run.py browse         let the user choose a file: { ok, path }

Same file in shell/profiles/services and prototype/profiles/services.
"""

import json
import os
import pathlib
import re
import shlex
import shutil
import subprocess
import sys

FILE = pathlib.Path(os.environ.get("XDG_STATE_HOME") or pathlib.Path.home() / ".local" / "state") / "muda" / "run-history.json"
KEEP = 26 # as many as Windows


def history():
    try:
        return [str(line) for line in json.loads(FILE.read_text())][:KEEP]
    except (OSError, ValueError, TypeError):
        return []


def remember(text):
    FILE.parent.mkdir(parents=True, exist_ok=True)
    new = FILE.with_name(FILE.name + ".new")
    new.touch(mode=0o600)
    new.write_text(json.dumps([text] + [line for line in history() if line != text][:KEEP - 1]))
    new.replace(FILE)


def opener():
    """Folders open in one way everywhere: modules/files/open. It hands files to their program."""
    modules = os.environ.get("MUDA_MODULES_ROOT") or pathlib.Path(__file__).resolve().parents[3] / "modules"
    path = pathlib.Path(modules) / "files" / "open"
    return str(path) if os.access(path, os.X_OK) else "xdg-open"


def command(text):
    """What to start for it, or None."""
    if re.match(r"[a-z][a-z0-9+.-]*://|mailto:", text, re.I):
        return ["xdg-open", text]
    if re.match(r"www\.\S+$", text, re.I):
        return ["xdg-open", "https://" + text]
    path = pathlib.Path(os.path.expandvars(os.path.expanduser(text.strip("\"'"))))
    if path.is_absolute() and path.exists():
        return [str(path)] if path.is_file() and os.access(path, os.X_OK) else [opener(), str(path)]
    try:
        first = next((w for w in shlex.split(text) if not re.match(r"\w+=", w)), "")
    except ValueError:
        return None
    if not first or not shutil.which(os.path.expanduser(first)):
        return None
    return ["sh", "-c", text]


def chooser():
    if shutil.which("kdialog"):
        return ["kdialog", "--getopenfilename", str(pathlib.Path.home())]
    return ["zenity", "--file-selection"] if shutil.which("zenity") else None


def main(action, text=""):
    text = text.strip()
    if action == "open":
        found = command(text) if text else None
        if found:
            remember(text)
        return {"ok": bool(found), "command": found}
    if action == "remember" and text:
        remember(text)
    if action == "browse":
        done = subprocess.run(chooser(), capture_output=True, text=True)
        return {"ok": done.returncode == 0, "path": done.stdout.rstrip("\n")}
    return {"ok": True, "history": history(), "browse": chooser() is not None}


if __name__ == "__main__":
    print(json.dumps(main(*sys.argv[1:3])))
