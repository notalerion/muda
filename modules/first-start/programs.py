#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""The programs of the first start. One JSON object per line.

  programs.py list             the groups of programs.json with what is installed; what the package
                               lists of this system do not know is left out
  programs.py install NAME...  installs them, with the whole system brought up to date first:
                               a partial upgrade breaks Arch. pkexec asks for the password
"""
import json
import pathlib
import shutil
import subprocess
import sys

TABLE = pathlib.Path(__file__).resolve().parent / "programs.json"


def ask(*argv):
    return subprocess.run(argv, capture_output=True, text=True, env={"LC_ALL": "C", "LANGUAGE": "", "PATH": "/usr/bin"}).stdout


def say(**what):
    print(json.dumps(what), flush=True)


def table():
    groups = json.loads(TABLE.read_text())["groups"]
    here = set(ask("pacman", "-Qq").split())
    known = set(ask("pacman", "-Slq").split())
    for group in groups:
        group["programs"] = [dict(p, installed=p["package"] in here) for p in group["programs"]
                             # A fresh image has no lists yet: the install fetches them
                             if not known or p["package"] in here or p["package"] in known]
    return [g for g in groups if g["programs"]]


def main(args):
    if not shutil.which("pacman"):
        return say(ok=False, error="This system does not use pacman")
    if args[:1] == ["list"]:
        return say(ok=True, groups=table())
    if args[:1] == ["install"] and args[1:]:
        if not shutil.which("pkexec"):
            return say(ok=False, error="pkexec is not installed")
        ours = {p["package"] for g in table() for p in g["programs"]}
        wanted = [p for p in args[1:] if p in ours]
        if len(wanted) != len(args) - 1:
            return say(ok=False, error="Not in the list")
        script = (
            'export LC_ALL=C LANGUAGE=; '
            '/usr/bin/pacman -Syu --noconfirm --noprogressbar || exit $?; '
            'have=(); gone=(); '
            'for p in "$@"; do '
            '  if /usr/bin/pacman -Si -- "$p" >/dev/null 2>&1 || /usr/bin/pacman -Qi -- "$p" >/dev/null 2>&1; then have+=("$p"); else gone+=("$p"); fi; '
            'done; '
            '((${#have[@]} == 0)) || /usr/bin/pacman -S --needed --noconfirm --noprogressbar -- "${have[@]}" || exit $?; '
            'if ((${#gone[@]})); then echo "Unavailable packages skipped: ${gone[*]}"; fi'
        )
        run = subprocess.Popen(["pkexec", "/usr/bin/bash", "-c", script, "muda-programs", *wanted],
                               stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        last = ""
        for line in run.stdout:
            if line.strip():
                last = line.strip()[:300]
                say(line=last)
        code = run.wait()
        if code in (126, 127):
            return say(ok=False, error="Nothing was installed: the password was not given")
        return say(ok=code == 0, error="" if code == 0 else last)
    sys.exit(__doc__)


main(sys.argv[1:])
