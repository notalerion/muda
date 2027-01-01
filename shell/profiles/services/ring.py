#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Rings so that it is heard: at a level of its own, muted output or not. Everything is as before afterwards.

  ring.py alarm    rings where one listens and, with headphones in use, on the loudspeakers too, until SIGTERM or the last round
  ring.py timer    rings where one listens
  ring.py can      JSON: { ok, heard, aloud }: there is an output at all, there is one that is not on somebody's head
  ring.py back     JSON: { ok, owed }: gives back what a ring that was cut off left; owed: a device it belongs to is away

New: looked at pw-play (a stream on a muted output is silent, --target changes no other stream) and the roles of WirePlumber,
which only turn others down. What is changed stands in ~/.local/state/muda/ringing.json before it is changed.
Other programs are hushed with softMute, which WirePlumber does not remember and which ends with their stream:
https://gitlab.freedesktop.org/pipewire/pipewire/-/blob/1.6.12/spa/plugins/audioconvert/audioconvert.c, apply_props
"""

import fcntl
import json
import os
import pathlib
import re
import signal
import subprocess
import sys
import time

import sound

KEPT = sound.hooks.Kept(sound.KEPT.path.with_name("ringing.json"))
FILE = sound.SOUNDS / "alarm-clock-elapsed.oga"
OWN_LEVEL = json.dumps({"state.restore-props": False, "state.restore-target": False})
ROUNDS, PAUSE = 30, 0.7
PORT_SETTLES = 0.3
FULL = 65536
ALOUD, ON_HEAD = round(0.7 * FULL), round(0.45 * FULL)
SAME = FULL // 100
WORN_PORTS = ("Headphones", "Headset", "Earpiece", "Handset")
WORN_FORMS = ("headphone", "headset", "hands-free", "handset")
SCREEN_PORTS = ("HDMI", "TV", "SPDIF", "Video")
FAULTS = (OSError, ValueError, KeyError, subprocess.SubprocessError)


def complain(error):
    print(f"ring: {error}", file=sys.stderr)


def attempt(done, *args):
    try:
        return done(*args)
    except FAULTS as error:
        complain(error)
        return False


def port_of(sink, name):
    return next((p for p in sink.get("ports") or [] if p["name"] == name), {})


def is_there(sink, name):
    return port_of(sink, name).get("availability") != "not available"


def is_worn(sink, name):
    kind = port_of(sink, name).get("type", "")
    return kind in WORN_PORTS or kind != "Speaker" and sink["properties"].get("device.form_factor") in WORN_FORMS


def rank(sink, name):
    kind = port_of(sink, name).get("type", "")
    if kind == "Speaker":
        return 0
    return 2 if kind in SCREEN_PORTS or "hdmi" in sink["name"].lower() else 1


def loudspeaker(sinks):
    able = [(rank(s, p), i, s, p) for i, s in enumerate(sinks) for p in [q["name"] for q in s.get("ports") or []] or [None]
            if is_there(s, p) and not is_worn(s, p)]
    return min(able, key=lambda a: a[:2])[2:] if able else None


def places(kind, sinks, default, ports):
    """[(sink, port)], the one where one listens first; ports: what this ring has switched"""
    first = None
    sink = next((s for s in sinks if s["name"] == default), None)
    if sink:
        port, switched = sink.get("active_port"), ports.get(default)
        if switched and port == switched["during"] and is_there(sink, switched["before"]):
            port = switched["before"]
        first = (sink, port) if is_there(sink, port) else None
    aloud = loudspeaker(sinks)
    if not first:
        return [aloud] if aloud else []
    return [first, aloud] if kind == "alarm" and is_worn(*first) and aloud else [first]


def outputs():
    return [s for s in sound.devices("out") if s["name"] != "auto_null"]


def default_output():
    return re.sub(r"^muda-(eq|clean|both)\.", "", sound.run("pactl", "get-default-sink").strip())


def output(name):
    return next((s for s in outputs() if s["name"] == name), None)


def levels(sink):
    return [v["value"] for v in sink["volume"].values()]


def programs_on(name):
    names = sound.carried("out")
    return [s for s in sound.programs("sink-input") if names.get(s["sink"]) == name]


def tell(program, props):
    sound.run("pw-cli", "set-param", program["properties"]["object.id"], "Props", json.dumps(props))


def switch(name, port):
    sound.run("pactl", "set-sink-port", name, port)
    time.sleep(PORT_SETTLES)


def hush(name, note):
    fresh = [p for p in programs_on(name) if p["properties"]["object.id"] not in note["hushed"]]
    if fresh:
        note["hushed"] += [p["properties"]["object.id"] for p in fresh]
        KEPT.write(note)
    for program in fresh:
        tell(program, {"softMute": True})


def make_heard(sink, port, note):
    name = sink["name"]
    if port != sink.get("active_port"):
        before = note["ports"].get(name, {}).get("before", sink["active_port"])
        note["ports"][name] = {"before": before, "during": port}
        KEPT.write(note)
        hush(name, note)
        switch(name, port)
        sink = output(name)
        if not sink:
            return
    during = max(ON_HEAD if is_worn(sink, port) else ALOUD, *levels(sink))
    raised = any(e["sink"] == name and e["port"] == port for e in note["levels"])
    is_loud = not sink["mute"] and during == max(levels(sink))
    if raised or not is_loud or name in note["ports"]:
        hush(name, note)
    if raised or is_loud:
        return
    note["levels"].append({"sink": name, "port": port, "before": levels(sink), "muted": sink["mute"], "during": during})
    KEPT.write(note)
    sound.run("pactl", "set-sink-volume", name, str(during))
    sound.run("pactl", "set-sink-mute", name, "0")


def play(target):
    sound.run("pw-play", "-P", OWN_LEVEL, *(["--target", target] if target else []), str(FILE), limit=20)


def one_round(kind, note):
    try:
        found = places(kind, outputs(), default_output(), note["ports"])
    except FAULTS as error:
        complain(error)
        attempt(play, None)
        return
    for sink, port in found:
        attempt(make_heard, output(sink["name"]) or sink, port, note)
        attempt(play, sink["name"])


def level_back(entry):
    """True when nothing is owed any more. What the person changed while it rang stays, so a level is raised once only"""
    sink = output(entry["sink"])
    if not sink or sink.get("active_port") != entry["port"]:
        return False
    if all(abs(v - entry["during"]) <= SAME for v in levels(sink)):
        if entry["muted"]:
            sound.run("pactl", "set-sink-mute", entry["sink"], "1")
        sound.run("pactl", "set-sink-volume", entry["sink"], *map(str, entry["before"]))
    return True


def port_back(name, way):
    sink = output(name)
    if not sink:
        return False
    if way["before"] != way["during"] == sink.get("active_port") and is_there(sink, way["before"]):
        switch(name, way["before"])
    return True


def sound_back(hushed):
    for program in sound.programs("sink-input"):
        if program["properties"].get("object.id") in hushed:
            tell(program, {"softMute": False})
            tell(program, {"mute": program["mute"]})
    return True


def give_back(note):
    if not any(note.values()):
        return False
    note["levels"] = [e for e in note["levels"] if not attempt(level_back, e)]
    note["ports"] = {name: way for name, way in note["ports"].items() if not attempt(port_back, name, way)}
    note["levels"] = [e for e in note["levels"] if not attempt(level_back, e)]
    note["hushed"] = [] if attempt(sound_back, note["hushed"]) else note["hushed"]
    KEPT.write(note)
    return any(note.values())


def noted():
    return {"levels": [], "ports": {}, "hushed": [], **KEPT.read()}


def lock():
    return open(pathlib.Path(os.environ["XDG_RUNTIME_DIR"]) / "muda-ringing", "a")


def stop(*_):
    raise SystemExit(0)


def ring(kind):
    signal.signal(signal.SIGTERM, stop)
    with lock() as held:
        fcntl.flock(held, fcntl.LOCK_EX)
        note = noted()
        give_back(note)
        try:
            for _ in range(ROUNDS):
                one_round(kind, note)
                time.sleep(PAUSE)
        finally:
            signal.signal(signal.SIGTERM, signal.SIG_IGN)
            give_back(note)


def can():
    sinks = outputs()
    aloud = loudspeaker(sinks) is not None
    return {"ok": True, "heard": aloud or bool(places("timer", sinks, default_output(), {})), "aloud": aloud}


def back():
    with lock() as held:
        try:
            fcntl.flock(held, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return {"ok": True, "owed": False}
        return {"ok": True, "owed": give_back(noted())}


if __name__ == "__main__":
    if sys.argv[1] in ("alarm", "timer"):
        ring(sys.argv[1])
    else:
        sound.hooks.serve({"can": can, "back": back})
