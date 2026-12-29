#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Printers, through the programs of CUPS.

  printers.py list             { ok, state, printers: [{ name, title, where, status, reason, default, jobs: [{ id, user, size, when }] }] }
                               state: "missing" (no CUPS), "off" (it does not run) or "on"
  printers.py find             { ok, found: [{ name, uri }] }, printers around that need no driver of their own
  printers.py add NAME URI     sets it up without a driver (IPP Everywhere)
  printers.py remove NAME
  printers.py default NAME     for this user
  printers.py cancel ID        a job such as Office-12
  printers.py test NAME        prints the test page of CUPS

Nothing goes through a shell. CUPS says who may change printers; when it refuses, polkit asks.
Same file in shell/profiles/services and prototype/profiles/services.
"""

import json
import os
import re
import shutil
import subprocess
import sys
import urllib.parse

NAME = re.compile(r"[A-Za-z0-9_][A-Za-z0-9_.-]{0,126}")
URI = re.compile(r"(?:ipps?|dnssd|usb|socket|lpd|https?)://[^\s\x00-\x1f\"'<>\\]{1,500}")
JOB = re.compile(r"[A-Za-z0-9_][A-Za-z0-9_.-]*-\d+")
PAGES = ["/usr/share/cups/data/default-testpage.pdf", "/usr/share/cups/data/testprint"]


def run(*argv, seconds=20):
    try:
        return subprocess.run(argv, capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=seconds,
                              env={**os.environ, "LC_ALL": "C"})
    except subprocess.TimeoutExpired:
        raise OSError("The printer service does not answer")


def must(*argv, seconds=60):
    done = run(*argv, seconds=seconds)
    if done.returncode and re.search(r"forbidden|not authorized|unauthorized|password", done.stderr, re.I) and os.path.exists("/usr/bin/pkexec"):
        # Never a program of the user as root
        done = run("/usr/bin/pkexec", f"/usr/bin/{argv[0]}", *argv[1:], seconds=180)
    if done.returncode:
        raise OSError(done.stderr.strip().split(": ", 1)[-1] or "That did not work")
    return {"ok": True}


def valid(pattern, text):
    if not pattern.fullmatch(text):
        raise OSError("This name or address cannot be used")
    return text


def listing():
    if not shutil.which("lpstat") or not shutil.which("lpadmin"):
        return {"ok": True, "state": "missing", "printers": []}
    if "is running" not in run("lpstat", "-r").stdout:
        return {"ok": True, "state": "off", "printers": []}
    first = re.search(r": (\S+)$", run("lpstat", "-d").stdout.strip())
    printers, last = {}, None
    for line in run("lpstat", "-l", "-p").stdout.splitlines():
        new = re.match(r"printer (\S+) (.*?)(?:\.  |  |$)", line)
        if new:
            state = "stopped" if "disabled" in new[2] else "printing" if "now printing" in new[2] else "ready"
            last = printers[new[1]] = {"name": new[1], "title": new[1].replace("_", " "), "where": "", "status": state, "reason": "",
                                       "default": bool(first) and first[1] == new[1], "jobs": []}
        elif last and line.startswith("\t"):
            key, _, value = line.strip().partition(": ")
            if key == "Description" and value:
                last["title"] = value
            elif key == "Location":
                last["where"] = value
            elif key == "Alerts" and value != "none":
                last["reason"] = value
    for line in run("lpstat", "-o").stdout.splitlines():
        job = re.match(r"(\S+)-(\d+)\s+(\S+)\s+(\d+)\s+(.*)$", line)
        if job and job[1] in printers:
            printers[job[1]]["jobs"].append({"id": f"{job[1]}-{job[2]}", "user": job[3], "size": int(job[4]), "when": job[5]})
    return {"ok": True, "state": "on", "printers": list(printers.values())}


def find():
    uris = [line.split(" ", 1)[1] for line in run("lpinfo", "--timeout", "8", "-v", seconds=30).stdout.splitlines()
            if re.match(r"(network|direct) \w+://", line)]
    if shutil.which("driverless"):
        uris += run("driverless", seconds=30).stdout.split()
    found = {}
    for uri in uris:
        if not URI.fullmatch(uri):
            continue
        parts = urllib.parse.urlsplit(uri)
        name = urllib.parse.unquote(parts.netloc).split("._")[0] or parts.netloc
        if parts.scheme == "usb":
            name = urllib.parse.unquote(parts.netloc + " " + parts.path.strip("/"))
        # The same printer often answers in several ways: the first is the best one
        found.setdefault(name, uri)
    return {"ok": True, "found": [{"name": n, "uri": u} for n, u in found.items()]}


def add(name, uri):
    name = re.sub(r"[^A-Za-z0-9_.-]+", "_", name).strip("_.-")[:100]
    # lpadmin would turn a printer of that name into this one
    taken = {line.split()[2].rstrip(":") for line in run("lpstat", "-v").stdout.splitlines() if line.startswith("device for ")}
    if name in taken:
        name = next(f"{name}_{n}" for n in range(2, 1000) if f"{name}_{n}" not in taken)
    if re.fullmatch(r"[A-Za-z0-9.:\[\]-]+", uri): # only an address
        uri = f"ipp://{uri}/ipp/print"
    return must("lpadmin", "-p", valid(NAME, name), "-E", "-v", valid(URI, uri), "-m", "everywhere")


def test(name):
    page = next((p for p in PAGES if os.path.exists(p)), None)
    if not page:
        raise OSError("CUPS has no test page here")
    return must("lp", "-d", valid(NAME, name), page)


DO = {
    "list": listing, "find": find, "add": add, "test": test,
    "remove": lambda name: must("lpadmin", "-x", valid(NAME, name)),
    "default": lambda name: must("lpoptions", "-d", valid(NAME, name)),
    "cancel": lambda job: must("cancel", valid(JOB, job)),
}

if __name__ == "__main__":
    try:
        said = DO[sys.argv[1]](*sys.argv[2:])
    except (OSError, ValueError, KeyError, TypeError, IndexError) as error:
        said = {"ok": False, "error": str(error)}
    print(json.dumps(said))
