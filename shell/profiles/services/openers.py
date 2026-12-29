#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Programs that are new since the last look and can open a type that already had one.

  openers.py    { ok, new: [{ id, name }] }. The first time it only writes down what there is.

Same file in shell/profiles/services and prototype/profiles/services.
"""

import configparser
import json
import os
import pathlib

HOME = pathlib.Path.home()
FILE = pathlib.Path(os.environ.get("XDG_STATE_HOME") or HOME / ".local" / "state") / "muda" / "openers.json"


def programs():
    dirs = [os.environ.get("XDG_DATA_HOME") or str(HOME / ".local" / "share"), *(os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":")]
    out = {}
    for folder in dirs:
        for file in pathlib.Path(folder, "applications").glob("**/*.desktop"):
            read = configparser.RawConfigParser(strict=False, interpolation=None)
            read.optionxform = str
            try:
                read.read_string(file.read_text(errors="replace"))
                entry = read["Desktop Entry"]
            except (OSError, KeyError, configparser.Error):
                continue
            shown = entry.get("NoDisplay", "false") != "true" and entry.get("Hidden", "false") != "true"
            types = [t for t in entry.get("MimeType", "").split(";") if t]
            out.setdefault(str(file.relative_to(pathlib.Path(folder, "applications"))).replace("/", "-"), (entry.get("Name", file.stem), types if shown else []))
    return out


now = programs()
try:
    known = json.loads(FILE.read_text())
    known = set(known) if isinstance(known, list) else None
except (OSError, ValueError):
    known = None
new = []
if known is not None:
    before = {t for i, (_, types) in now.items() if i in known for t in types}
    new = [{"id": i, "name": name} for i, (name, types) in now.items() if i not in known and before.intersection(types)]
ids = sorted(now)
if known is None or set(ids) - known:
    FILE.parent.mkdir(parents=True, exist_ok=True)
    fresh = FILE.with_name(FILE.name + ".new")
    # Programs that went away stay known: an update takes them away for a moment
    fresh.write_text(json.dumps(sorted(set(ids) | (known or set()))))
    fresh.replace(FILE)
print(json.dumps({"ok": True, "new": new}))
