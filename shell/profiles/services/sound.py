#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""What the sound pages need beyond volume: which program plays where, balance, devices that are switched off.

  sound.py state                    JSON: { ok, devices, off, streams, events }
  sound.py sockets                  JSON: { ok, sockets }, what is known of each output and input to name it
  sound.py move STREAM DEVICE       DEVICE "" follows the default device
  sound.py balance DEVICE VALUE     -1 left, 0 middle, 1 right
  sound.py late OUTPUT MS           players hold the picture back by so much: the sound comes that late, 0 to 500
  sound.py allow CARD KIND yes|no   switches the outputs ("out") or inputs ("in") of a sound card on or off
  sound.py test DEVICE              left, then right
  sound.py events VOLUME MUTED      system sounds: 0 to 1, yes|no
  sound.py reset                    every program back to 100 % on the default device

devices: [{ id, kind, rate, channels, bits, balance, balances, card, cardName, late, keepsLate }], id is the name of the PipeWire node.
keepsLate: WirePlumber keeps `late` with the socket of the card; without one (profile "pro-audio") the caller has to.
off:     [{ card, name, kind }], streams: [{ id, kind, device, pinned }], id is the number of the PipeWire node.
sockets: [{ id, kind, port, word, type, now, plugged, map, screen, product, chip }], one for each socket of a device; word and type are
what PipeWire calls it, "" where it has none; now: the one in use; plugged: false when the socket itself says that nothing is in it, null without one; map: its channels; screen: the name of the screen behind it;
product: the name on a USB device; chip: the sound card, "" for Bluetooth and outputs made by programs, which have their own names.
events:  { volume, muted }, or null when WirePlumber does not keep it.
An error is a sentence, or the word not-running for a sound service that does not answer.
All of it goes through pactl and pw-metadata; WirePlumber remembers it. Only the profile a card had before
it was switched off is ours: ~/.local/state/muda/sound.json.
"""

import json
import os
import pathlib
import re
import shutil
import subprocess
import sys

sys.path.insert(0, os.environ.get("MUDA_MODULES_ROOT") or str(pathlib.Path(__file__).resolve().parents[3] / "modules"))
import hooks  # noqa: E402

ENV = {**os.environ, "LC_ALL": "C"}
KEPT = hooks.Kept(pathlib.Path(os.environ.get("XDG_STATE_HOME") or pathlib.Path.home() / ".local/state") / "muda/sound.json")
EVENTS = "restore.stream.Output/Audio.media.role:Notification"
SOUNDS = pathlib.Path("/usr/share/sounds/freedesktop/stereo")
OURS = ("muda-eq", "muda-clean", "muda-both")
LATEST = 500
KINDS = {"out": ("sink", "sinks", "sink-input"), "in": ("source", "sources", "source-output")}


def run(*args, limit=10):
    if not shutil.which(args[0]):
        raise OSError(f"{args[0]} is not installed")
    done = subprocess.run(args, capture_output=True, text=True, errors="replace", env=ENV, timeout=limit)
    if done.returncode:
        if "Connection failure" in done.stderr:
            print(done.stderr.strip(), file=sys.stderr)
            raise OSError("not-running")
        raise OSError(done.stderr.strip() or f"{args[0]} failed")
    return done.stdout


KNOWN = {}  # What `state` has asked for in one go


def listed(what):
    return KNOWN[what] if what in KNOWN else json.loads(run("pactl", "-f", "json", "list", what) or "[]")


def ask_all_at_once():
    KNOWN.update({what.replace("_", "-"): found for what, found in json.loads(run("pactl", "-f", "json", "list") or "{}").items()})


def metadata(*args):
    """{ (subject, key): value }"""
    found = re.findall(r"id:(\d+) key:'([^']*)' value:'(.*)' type:", run("pw-metadata", *args))
    return {(subject, key): value for subject, key, value in found}


def sides(channel_map):
    names = [c.strip() for c in channel_map.split(",")]
    return names, any("left" in n for n in names) and any("right" in n for n in names)


def programs(what):
    return [s for s in listed(what + "s") if not s["properties"].get("node.name", "").startswith(OURS)]


def devices(kind):
    found = [d for d in listed(KINDS[kind][1]) if not d["name"].startswith(OURS) and not (kind == "in" and d.get("monitor_source"))]
    return [d for d in found if d["properties"].get("device.class") != "monitor"]


def carried(kind):
    """{ index: name of the device }, for a filter the device it stands before"""
    return {d["index"]: re.sub(r"^muda-(eq|clean|both)\.", "", d["name"]) for d in listed(KINDS[kind][1])}


def has(profile, kind):
    return profile[KINDS[kind][1]] > 0


def wake(card, kind, memory):
    """The profile that brings the outputs or inputs of a card back, None when there is nothing to bring."""
    profiles, now = card["profiles"], card["profiles"].get(card["active_profile"], {"sinks": 0, "sources": 0})
    if has(now, kind):
        return None
    other = "in" if kind == "out" else "out"
    before = memory.get(card["name"])
    # The other direction stays as it is; then the profile from before, then the one the card prefers
    able = [(has(p, other) == has(now, other), name == before, p["priority"], name) for name, p in profiles.items()
            if has(p, kind) and (name == before or p["available"] and name != "pro-audio")]
    return max(able)[3] if able else None


def rests(card, kind):
    """The microphone of a Bluetooth headset that plays: it comes and goes by itself, nobody switched it off"""
    return kind == "in" and card["properties"].get("device.api") == "bluez5" and has(card["profiles"][card["active_profile"]], "out")


def socket(device, card):
    return card.get("ports", {}).get(device.get("active_port"))


def card_name(card):
    return card["properties"].get("device.description") or card["name"]


WORDS_OF_ANY_USB_CHIP = {"usb", "audio", "sound", "device", "pnp", "codec", "class", "generic", "card", "adapter", "controller", "chip", "c", "type", "advanced"}


def product(card):
    name = card_name(card)
    words = re.findall(r"[^\W\d_]+", name.lower())
    return name if card["properties"].get("device.bus") == "usb" and set(words) - WORDS_OF_ANY_USB_CHIP else ""


def type_without_socket(said):
    return "HDMI" if re.search(r"hdmi|displayport", said, re.I) else "SPDIF" if re.search(r"digital|iec958|spdif", said, re.I) else "Analog"


def type_of(name, port):
    if "headset" in name.lower():
        return "Headset"
    return "InternalMic" if "internal-mic" in name else port.get("type", "")


def sockets():
    ask_all_at_once()
    by_number = {c["properties"].get("object.id"): c for c in listed("cards")}
    found = []
    for kind in KINDS:
        for d in devices(kind):
            card = by_number.get(d["properties"].get("device.id"))
            if not card or d["properties"].get("device.api") != "alsa":
                card = {}
            same = {"id": d["name"], "kind": kind, "map": d["channel_map"], "product": product(card) if card else "", "chip": card_name(card) if card else ""}
            nick = d["properties"].get("node.nick", "")
            ports = {p["name"]: {**p, **card.get("ports", {}).get(p["name"], {})} for p in d.get("ports", [])}
            if not ports:
                kinds = " ".join([d["name"], d["properties"].get("alsa.id", ""), nick])
                ports = {"": {"type": type_without_socket(kinds)}}
            in_use = d.get("active_port") or next(iter(ports))
            for name, port in ports.items():
                type_ = type_of(name, port)
                screen = (port.get("properties") or {}).get("device.product.name") or nick if type_ == "HDMI" else ""
                found.append({**same, "port": name, "word": port.get("description", ""), "type": type_, "now": name == in_use,
                              "plugged": port["availability"] != "not available" if "availability" in port else None,
                              "screen": "" if re.fullmatch(r"(HDMI|DisplayPort|DP)[\s/\d]*|HDA .*", screen) else screen})
    return {"ok": True, "sockets": found}


def state():
    ask_all_at_once()
    cards, memory = listed("cards"), KEPT.read()
    by_number = {c["properties"].get("object.id"): c for c in cards}
    out, names = [], {}
    for kind in KINDS:
        names[kind] = carried(kind)
        for d in devices(kind):
            bits, channels, rate = re.fullmatch(r"\D*(\d+)?\S* (\d+)ch (\d+)Hz", d["sample_specification"]).groups()
            card = by_number.get(d["properties"].get("device.id"), {})
            port = socket(d, card)
            out.append({"id": d["name"], "kind": kind, "rate": int(rate), "channels": int(channels), "bits": int(bits or 0),
                        "balance": d.get("balance", 0), "balances": sides(d["channel_map"])[1],
                        "card": card.get("name", ""), "cardName": card_name(card) if card else "",
                        "late": round(int(re.match(r"-?\d+", str(port["latency_offset"]))[0]) / 1000) if port else 0, "keepsLate": bool(port)})
    try:
        targets = metadata()
    except OSError:
        targets = {}
    streams = []
    for kind, (one, _, what) in KINDS.items():
        for s in programs(what):
            number = s["properties"].get("object.id", "")
            wanted = targets.get((number, "target.object")) or targets.get((number, "target.node")) or "-1"
            streams.append({"id": number, "kind": kind, "device": names[kind].get(s[one], ""), "pinned": wanted != "-1"})
    off = [{"card": c["name"], "name": card_name(c), "kind": kind} for c in cards for kind in KINDS if wake(c, kind, memory) and not rests(c, kind)]
    return {"ok": True, "devices": out, "off": off, "streams": streams, "events": events_now()}


def stream(number):
    for kind, (_, _, what) in KINDS.items():
        for s in listed(what + "s"):
            if s["properties"].get("object.id") == number:
                return kind, str(s["index"]), what
    raise OSError("This program has stopped")


def follow(number):
    # What pipewire-pulse itself writes for "the default device"
    for key in ("target.node", "target.object"):
        run("pw-metadata", "--", number, key, "-1", "Spa:Id")


def move(number, device):
    kind, index, what = stream(number)
    if device == "":
        follow(number)
    elif device in [d["name"] for d in devices(kind)]:
        run("pactl", f"move-{what}", index, device)
    else:
        raise OSError("This device is not there any more")
    return {"ok": True}


def balance(device, value):
    value = max(-1.0, min(1.0, float(value)))
    for kind, (one, _, _) in KINDS.items():
        for d in devices(kind):
            names, able = sides(d["channel_map"])
            if d["name"] != device or not able:
                continue
            loud = max(v["value"] for v in d["volume"].values())
            part = [min(1, 1 - value) if "left" in n else min(1, 1 + value) if "right" in n else 1 for n in names]
            run("pactl", f"set-{one}-volume", device, *[str(round(loud * p)) for p in part])
            return {"ok": True}
    raise OSError("This device has no left and right")


# From: https://gitlab.freedesktop.org/pipewire/pipewire/-/blob/1.6.12/src/modules/module-protocol-pulse/pulse-server.c, do_set_port_latency_offset
def late(output, ms):
    device = next((d for d in devices("out") if d["name"] == output), None)
    if not device:
        raise OSError("This device is not there any more")
    ms = max(0, min(LATEST, int(ms)))
    card = next((c for c in listed("cards") if c["properties"].get("object.id") == device["properties"].get("device.id")), {})
    if socket(device, card):
        run("pactl", "set-port-latency-offset", card["name"], device["active_port"], str(ms * 1000))
    else:
        run("pw-cli", "set-param", device["properties"]["object.id"], "Props", json.dumps({"latencyOffsetNsec": ms * 1000000}))
    return {"ok": True}


def allow(name, kind, yes):
    card = next((c for c in listed("cards") if c["name"] == name), None)
    if not card or kind not in KINDS:
        raise OSError("This device is not there any more")
    memory, profiles, now = KEPT.read(), card["profiles"], card["active_profile"]
    if yes == "yes":
        wanted = wake(card, kind, memory)
        if wanted == memory.get(name):
            memory.pop(name)
    else:
        other = "in" if kind == "out" else "out"
        # The other direction of the card stays, when the card can do that
        able = [(p["priority"], n) for n, p in profiles.items() if p["available"] and not has(p, kind) and has(p, other)]
        wanted = max(able)[1] if able and has(profiles[now], other) else "off"
        memory.setdefault(name, now)
    if wanted and wanted != now:
        run("pactl", "set-card-profile", name, wanted)
        KEPT.write(memory)
    return {"ok": True}


def test(device):
    sink = next((d for d in devices("out") if d["name"] == device), None)
    if not sink:
        raise OSError("This device is not there any more")
    names, able = sides(sink["channel_map"])
    both = able and {"front-left", "front-right"} <= set(names)
    steps = [("audio-channel-front-left.oga", "FL"), ("audio-channel-front-right.oga", "FR")] if both else [("audio-test-signal.oga", "")]
    for file, place in steps:
        if not (SOUNDS / file).exists():
            raise OSError("The test sound is missing: package sound-theme-freedesktop")
        run("pw-play", "--target", device, *(["--channel-map", place] if place else []), str(SOUNDS / file), limit=20)
    return {"ok": True}


def events_now():
    try:
        found = metadata("-n", "route-settings").get(("0", EVENTS))
        got = json.loads(found) if found else {}
        # Kept as linear factors; the sliders show the cube root, as every mixer does
        return {"volume": round(max(got.get("volumes") or [1]) ** (1 / 3), 3), "muted": bool(got.get("mute"))}
    except (OSError, ValueError, TypeError):
        return None


def events(volume, muted):
    level = max(0.0, min(1.0, float(volume))) ** 3
    value = {"mute": muted == "yes", "volumes": [level, level], "channels": ["FL", "FR"]}
    run("pw-metadata", "-n", "route-settings", "0", EVENTS, json.dumps(value), "Spa:String:JSON")
    return {"ok": True}


def reset():
    for _, _, what in KINDS.values():
        for s in programs(what):
            run("pactl", f"set-{what}-volume", str(s["index"]), "100%")
            run("pactl", f"set-{what}-mute", str(s["index"]), "0")
            follow(s["properties"]["object.id"])
    if events_now():
        events("1", "no")
    return {"ok": True}


if __name__ == "__main__":
    hooks.serve({"state": state, "sockets": sockets, "move": move, "balance": balance, "late": late, "allow": allow, "test": test, "events": events,
                 "reset": reset})
