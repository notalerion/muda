# SPDX-License-Identifier: GPL-3.0-or-later
"""A program with fixed words, never through a shell.

  { "command": ["asusctl", "leds", "set", "{level_name}"] }
  "find": for reading, the part in round brackets of this pattern is the value
"""

import os
import re
import shutil
import subprocess

from . import Failed


def program(way):
    name = way["command"][0]
    # A path could lead anywhere, also into the folder of a device that somebody sent
    return shutil.which(name) if re.fullmatch(r"[A-Za-z0-9._+-]+", name) else None


def find(way):
    return [way["command"][0]] if program(way) else []


def there(way):
    return program(way) is not None


def refused(way):
    return "" if there(way) else f"The program {way['command'][0]} is not installed"


def run(way):
    if not there(way):
        raise Failed(refused(way))
    try:
        done = subprocess.run([program(way), *map(str, way["command"][1:])], capture_output=True, text=True, timeout=8,
                              stdin=subprocess.DEVNULL, env={**os.environ, "LC_ALL": "C", "NO_COLOR": "1"})
    except (OSError, subprocess.TimeoutExpired) as problem:
        raise Failed(f"{way['command'][0]}: {problem}") from None
    if done.returncode:
        raise Failed(" ".join((done.stdout + done.stderr).split())[-200:] or f"{way['command'][0]} failed")
    return done.stdout


def read(way):
    said = run(way)
    if "find" in way:
        hit = re.search(way["find"], said, re.M)
        return hit[1].strip() if hit else ""
    return said.strip()


def write(way):
    run(way)
