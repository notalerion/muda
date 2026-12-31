#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""The programs of the first start. One JSON object per line.

  programs.py list             the groups of programs.json with what is installed or still coming; what the package
                               lists of this system do not know is left out
  programs.py install NAME...  installs them, with the whole system brought up to date first:
                               a partial upgrade breaks Arch. pkexec asks for the password
"""
import importlib.machinery
import importlib.util
import json
import os
import pathlib
import shutil
import subprocess
import sys
import time

HERE = pathlib.Path(__file__).resolve().parent
TABLE = HERE / "programs.json"
FAILED = pathlib.Path(os.environ.get("XDG_STATE_HOME") or pathlib.Path.home() / ".local/state") / "muda/first-start-failed.json"
ENDS = {41: "system", 42: "programs"}


def ask(*argv):
    return subprocess.run(argv, capture_output=True, text=True, env={"LC_ALL": "C", "LANGUAGE": "", "PATH": "/usr/bin"}).stdout


def say(**what):
    print(json.dumps(what), flush=True)


def cause_of(text):
    """pacman's last words as one of the words of muda-update"""
    try:
        sys.dont_write_bytecode = True
        loader = importlib.machinery.SourceFileLoader("muda_update", str(HERE.parent / "updates/system/muda-update"))
        update = importlib.util.module_from_spec(importlib.util.spec_from_loader("muda_update", loader))
        loader.exec_module(update)
        return update.trouble(text).word
    except (OSError, AttributeError, SyntaxError):
        return "other"


def keep_failure(step, cause):
    """For modules/diagnostics: two words of fixed lists, never which program"""
    try:
        FAILED.parent.mkdir(parents=True, exist_ok=True)
        new = FAILED.with_name(f".{FAILED.name}.new")
        new.write_text(json.dumps({"t": int(time.time()), "step": step, "cause": cause}))
        new.replace(FAILED)
    except OSError as problem:
        print(f"not written down: {problem.strerror}", file=sys.stderr)


def coming():
    """What was marked in the installer and waits for the internet (modules/updates/system/muda-finish)"""
    try:
        job = json.loads(pathlib.Path("/var/lib/muda/finish.json").read_text())
        found = set(job.get("packages") or [])
        for choice in job.get("choices") or []:
            found |= {x.strip() for x in (HERE.parents[1] / f"os/packages/choice-{choice}.txt").read_text().splitlines() if not x.startswith("#")}
        return found
    except (OSError, ValueError, AttributeError, TypeError):
        return set()


def table():
    groups = json.loads(TABLE.read_text())["groups"]
    here = set(ask("pacman", "-Qq").split())
    known = set(ask("pacman", "-Slq").split())
    comes = coming()
    for group in groups:
        group["programs"] = [dict(p, installed=p["package"] in here, coming=p["package"] in comes) for p in group["programs"]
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
            'turn() { local n=0; while [[ -e /var/lib/pacman/db.lck ]]; do '
            '  if /usr/bin/pgrep -x pacman >/dev/null; then n=0; else ((++n < 30)) || return 0; fi; '
            '  [[ $said ]] || echo "Waiting: Muda is still installing its own parts"; said=1; /usr/bin/sleep 2; done; }; '
            'pac() { local code; while turn; do code=0; /usr/bin/pacman "$@" || code=$?; '
            '  ((code)) && [[ -e /var/lib/pacman/db.lck ]] && /usr/bin/pgrep -x pacman >/dev/null || return $code; done; }; '
            'pac -Syu --noconfirm --noprogressbar || exit 41; '
            'have=(); gone=(); '
            'for p in "$@"; do '
            '  if /usr/bin/pacman -Si -- "$p" >/dev/null 2>&1 || /usr/bin/pacman -Qi -- "$p" >/dev/null 2>&1; then have+=("$p"); else gone+=("$p"); fi; '
            'done; '
            '((${#have[@]} == 0)) || pac -S --needed --noconfirm --noprogressbar -- "${have[@]}" || exit 42; '
            'if ((${#gone[@]})); then echo "Unavailable packages skipped: ${gone[*]}"; fi'
        )
        run = subprocess.Popen(["pkexec", "/usr/bin/bash", "-c", script, "muda-programs", *wanted],
                               stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        last, lines, skipped = "", [], False
        for line in run.stdout:
            if line.strip():
                last = line.strip()[:300]
                lines = [*lines[-59:], last]
                skipped = skipped or last.startswith("Unavailable packages skipped:")
                say(line=last)
        code = run.wait()
        if code in (126, 127):
            return say(ok=False, error="Nothing was installed: the password was not given")
        if code:
            keep_failure(ENDS.get(code, "programs"), cause_of("\n".join(lines)) if code in ENDS else "other")
        elif skipped:
            keep_failure("programs", "unavailable")
        return say(ok=code == 0, error="" if code == 0 else last)
    sys.exit(__doc__)


main(sys.argv[1:])
