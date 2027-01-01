#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""A stand-in for `muda-store serve`: made-up answers from sample.jsonl, for drawing the window. It changes nothing.

Installing plays through every phase. `org.signal.Signal` fails, `com.spotify.Client` asks for "Update first".
"""

import itertools
import json
import sys
import threading
import time
from pathlib import Path

LINES = [json.loads(x) for x in (Path(__file__).parent / "sample.jsonl").read_text().splitlines()]
CARDS = {x["answer"]["key"]: x["answer"] for x in LINES if x["when"]["do"] == "app"}
CARD = ("key", "name", "summary", "icon", "state", "source", "verified", "kind")
JOBS, STOP, TURN, OUT, COUNT = {}, set(), threading.Lock(), threading.Lock(), itertools.count(1)


def say(line):
    with OUT:
        print(json.dumps(line, ensure_ascii=False), flush=True)


def no(error, text):
    return {"ok": False, "error": error, "text": text}


def play(j):
    def tell(**more):
        j.update(more)
        say({"event": "job", "job": j})
    tell()
    with TURN:
        phases = ["remove"] if j["verb"] == "remove" else ["password", "download", "install", "finish"]
        for phase in phases:
            for n in range(1 if phase == "password" else 16):
                if j["job"] in STOP:
                    return tell(state="cancelled", phase="", cancel=False)
                tell(state="working", phase=phase, progress=n / 16 if phase in ("download", "install") else -1, done=n * 5_000_000 if phase == "download" else 0,
                     total=80_000_000 if phase == "download" else 0, cancel=phase == "download")
                time.sleep(0.2)
            if j["key"] == "org.signal.Signal" and phase == "download":
                return tell(state="failed", phase="", cancel=False, error="download", text="The download failed.", detail="error: failed retrieving file 'signal.pkg.tar.zst'")
        for c in CARDS.values():
            if c["key"] == j["key"] or j["verb"] == "updateAll" and c["state"] == "update":
                c["state"] = "none" if j["verb"] == "remove" else "installed"
        tell(state="done", phase="", progress=1, cancel=False)
        say({"event": "changed", "what": "library"})


def job(verb, key=""):
    if any(j["key"] == key and j["state"] in ("waiting", "working") for j in JOBS.values()):
        return no("busy", "This is already being done.")
    c, n = CARDS.get(key, {"name": "", "icon": ""}), next(COUNT)
    JOBS[n] = {"job": n, "key": key, "name": c["name"], "icon": c["icon"], "verb": verb, "state": "waiting", "phase": "", "progress": -1, "done": 0, "total": 0,
               "cancel": True, "error": "", "text": "", "detail": "", "at": int(time.time())}
    threading.Thread(target=play, args=(JOBS[n],), daemon=True).start()
    return {"job": n}


def fresh(value):
    """Cards inside an answer, as they are after what was installed"""
    if isinstance(value, list):
        return [fresh(v) for v in value]
    if isinstance(value, dict):
        value = {k: fresh(v) for k, v in value.items()}
        if value.get("key") in CARDS and "state" in value:
            value["state"] = CARDS[value["key"]]["state"]
    return value


def answer(r):
    do = r.get("do")
    if do in ("search", "searchAur"):
        text = str(r.get("text", ""))
        found = [{k: c[k] for k in CARD} for c in CARDS.values() if text.lower() in f"{c['name']} {c['summary']}".lower() and (do == "search" or c["source"] == "aur")]
        return {"text": text, "total": len(found), "apps": found}
    if do == "install" and r.get("key") == "com.spotify.Client":
        return no("stale", "Update first: the lists of the system are too old.")
    if do in ("install", "remove", "update", "updateAll"):
        return job(do, r.get("key", ""))
    if do == "installList":
        return {"jobs": [job("install", k)["job"] for k in list(CARDS)[: len(r.get("refs", []))] if CARDS[k]["state"] == "none"], "left": []}
    if do == "cancel":
        STOP.add(r.get("job"))
        return {}
    if do == "jobs":
        return {"jobs": list(JOBS.values())}
    if do == "clear":
        for n in [n for n, j in JOBS.items() if j["state"] in ("done", "failed", "cancelled")]:
            del JOBS[n]
        return {}
    if do == "look":
        return {}
    if do == "cards":
        keys = r.get("keys", [])
        return {"apps": [{k: CARDS[key][k] for k in CARD} for key in keys if key in CARDS], "gone": [key for key in keys if key not in CARDS]}
    if do == "picture":
        return no("offline", "There is no connection.")
    hits = [x for x in LINES if all(r.get(k) == v for k, v in x["when"].items())]
    if not hits:
        return no("gone", "This program is no longer offered.") if do == "app" else no("request", "The store asked for something it does not know.")
    said = fresh(max(hits, key=lambda x: len(x["when"]))["answer"])
    if do == "library":
        have = {a["key"] for a in said["apps"]}
        said["apps"] = [a for a in said["apps"] if a["state"] != "none"] + \
            [{**{k: c[k] for k in CARD}, "version": "4.3.0", "newVersion": "", "size": c["size"], "at": int(time.time()), "open": True, "keep": False}
             for c in CARDS.values() if c["state"] != "none" and c["key"] not in have]
        said["updates"] = sum(a["state"] == "update" for a in said["apps"])
    return said


for line in sys.stdin:
    try:
        asked = json.loads(line)
    except ValueError:
        continue
    say({"id": asked.get("id"), "ok": True, **answer(asked)})
