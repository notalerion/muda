# SPDX-License-Identifier: GPL-3.0-or-later
"""Programs that something needs, named in a list of kind muda-programs: are they there, and the engine of the Store installs them."""

import json
import os
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, os.environ.get("MUDA_MODULES_ROOT") or str(Path(__file__).resolve().parents[3] / "modules"))
import hooks  # noqa: E402

ENDED = {"done", "failed", "cancelled"}


def run(*command, seconds):
    return subprocess.run(command, capture_output=True, text=True, errors="replace", timeout=seconds,
                          stdin=subprocess.DEVNULL, env={**os.environ, "LC_ALL": "C.UTF-8"})


def look(programs):
    names = [p["id"] for p in json.loads(Path(programs).read_text())["programs"]]
    if run("pacman", "-Q", "--", *names, seconds=20).returncode == 0:
        return {"ok": True, "ready": True, "download": 0}
    sizes = run("pacman", "-Sp", "--needed", "--print-format", "%s", "--", *names, seconds=30)
    known = sizes.returncode == 0
    return {"ok": True, "ready": False, "download": sum(int(s) for s in sizes.stdout.split() if s.isdigit()) if known else 0}


def updates_wait():
    waiting = run("pacman", "-Qu", seconds=20).stdout.splitlines()
    return any(line and "[ignored]" not in line for line in waiting)


def install(engine, programs):
    if updates_wait():
        raise OSError("Update first: the lists of the system are too old.")
    with subprocess.Popen([engine, "serve"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True) as store:
        return talk(store, programs)


def talk(store, programs):
    jobs = {}

    def take(said):
        if said.get("event") == "job":
            jobs[said["job"]["job"]] = said["job"]

    def ask(number, what, **more):
        print(json.dumps({"id": number, "do": what, **more}), file=store.stdin, flush=True)
        for line in store.stdout:
            said = json.loads(line)
            take(said)
            if said.get("id") == number:
                if not said["ok"]:
                    raise OSError(said["text"])
                return said
        raise OSError("The store has stopped.")

    entries = ask(1, "import", path=str(programs))["entries"]
    if any(e["state"] == "missing" for e in entries):
        raise OSError("This program is no longer offered.")
    wanted = ask(2, "installList", refs=[e["ref"] for e in entries])["jobs"]
    while not all(jobs.get(n, {}).get("state") in ENDED for n in wanted):
        line = store.stdout.readline()
        if not line:
            raise OSError("The store has stopped.")
        take(json.loads(line))
        now = next((jobs[n] for n in wanted if jobs.get(n, {}).get("state") == "working"), None)
        if now:
            hooks.say({"phase": now["phase"], "progress": now["progress"]})
    bad = next((jobs[n] for n in wanted if jobs[n]["state"] != "done"), None)
    return {"ok": not bad, "error": bad["text"] if bad else ""}
