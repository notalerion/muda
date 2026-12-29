#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Care of the computer: the way in for `muda care`, the clock and the module's switch.

  muda care status                       what is planned and when it last ran
  muda care repair AREA                  sound network bluetooth printer screen updates slow: looks, repairs what is safe
  muda care clean [preview]              cleans by the rules of Settings, or shows what would go
  muda care backup [now|stop|list|test]
  muda care versions PATH                opens "Previous versions" of a file or folder in Settings

care.py due: the timer, once an hour. care.py apply | undo: the switch of the module.
"""

import json
import os
import subprocess
import sys
import time

import backup
import clean
import common


def due():
    for part in (backup, clean):
        try:
            part.due()
        except (common.Problem, OSError, ValueError, subprocess.SubprocessError) as error:
            print(f"{part.__name__}: {error}", file=sys.stderr)


def show(path):
    path = os.path.abspath(os.path.expanduser(path))
    common.write(common.RUNTIME / "wanted.json", {"path": path, "time": time.time()})
    subprocess.run(["hyprctl", "eval", 'hl.dispatch(hl.dsp.event("muda-shell>>settings>>versions"))'], capture_output=True, check=False)


def when(moment):
    return time.strftime("%Y-%m-%d %H:%M", time.localtime(moment)) if moment else "never"


def status():
    plan, last, rules = common.wishes()["backup"], common.read(backup.LAST, {}), common.wishes()["clean"]
    print(f"backup    {'every ' + plan['every'] if plan['on'] and plan['target'] else 'off'}, last {when(last.get('time'))}{', problem: ' + last['error'] if last.get('error') else ''}")
    print(f"read back {when(common.read(backup.TEST, {}).get('time'))}")
    print(f"cleaning  {rules['every'] if rules['on'] else 'off'}, last {when(common.read(common.STATE / 'clean.json', {}).get('time'))}")


def repair(area):
    program = [sys.executable, "-B", str(common.HERE / "repair.py")]
    look = subprocess.run([*program, "look", area], capture_output=True, text=True).stdout.splitlines()
    steps = [json.loads(line) for line in look]
    wrong = [s["fix"] for s in steps if s.get("state") == "bad" and s.get("fix")]
    for s in steps:
        if "state" in s:
            print(f"{s['state']:5} {s['id']} {s['detail']}")
    if wrong:
        subprocess.run([*program, "fix", area, *wrong], check=False)


def main(verb="status", *args):
    if verb == "versions":
        show(*args)
    elif verb == "due":
        due()
    elif verb in ("apply", "undo"):
        common.clock(off=verb == "undo")
    elif verb == "clean":
        print(json.dumps(clean.preview() if args[:1] == ("preview",) else clean.run()))
    elif verb == "backup":
        print(json.dumps(backup.COMMANDS[{"now": "run"}.get((args or ("now",))[0], (args or ("now",))[0])]()))
    elif verb == "repair":
        repair(*args)
    elif verb == "status":
        status()
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    os.umask(0o077)
    try:
        main(*sys.argv[1:])
    except (common.Problem, OSError, ValueError, KeyError, TypeError) as problem:
        sys.exit(f"care: {problem}")
