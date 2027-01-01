#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# New: looked at Skanpage and simple-scan (they scan), and modules/store (it installs); this only joins them
"""Pages from a scanner. The programs for it are named in scanner-programs.json.

  scanner.py look              { ok, ready, download }: whether all is installed, else the bytes to load, 0: not known
  scanner.py install ENGINE    lines { phase, progress }, then { ok, error }; ENGINE is build/plugins/muda-store
  scanner.py find              { ok, found: [{ device, name }] }
"""

from pathlib import Path

import store_list

LIST = Path(__file__).resolve().with_name("scanner-programs.json")
CAMERAS_AND_TRIALS = ("v4l:", "gphoto2:", "test:")


def find():
    said = store_list.run("scanimage", "-f", "%d\t%v %m%n", seconds=60)
    rows = [line.split("\t", 1) for line in said.stdout.splitlines() if "\t" in line]
    found = [{"device": d, "name": n.strip()} for d, n in rows if not d.startswith(CAMERAS_AND_TRIALS)]
    return {"ok": True, "found": each_once(found)}


def each_once(found):
    through_airscan = any(f["device"].startswith("airscan:") for f in found)
    return [f for f in found if not (through_airscan and f["device"].startswith("escl:"))]


DO = {"look": lambda: store_list.look(LIST), "install": lambda engine: store_list.install(engine, LIST), "find": find}

if __name__ == "__main__":
    store_list.hooks.serve(DO)
