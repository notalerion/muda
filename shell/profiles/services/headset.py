#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# New: looked at autoswitch-bluetooth-profile.lua and state-profile.lua of WirePlumber 0.5.21, which do the changing,
# and at set_profile() and codec_switched() of PipeWire, https://gitlab.freedesktop.org/pipewire/pipewire/-/blob/1.6.12/spa/plugins/bluez5/bluez5-device.c
"""Which way a Bluetooth headset runs: good sound without its microphone, or its microphone and the sound of a telephone;
and in which codec the good sound goes to it.

  headset.py look [HEADSETS [PLAYERS]]  what is there; a kept choice is brought about, but not on the cards with these numbers (1,2)
  headset.py choose CARD CHOICE     auto|sound|calls, kept for this headset
  headset.py codec CARD CODEC       auto|ldac|sbc..., kept for these headphones; one that brings no sound is taken back
  headset.py other                  the microphone of the computer for every program that uses the one of a headset

JSON: { ok, headsets, players, failed, microphone }, microphone is the name of the one of the computer, "" without one.
headsets: [{ card, index, name, nodes, choice, now, used, settled }], only those that know both ways; now is sound, calls or "",
settled says that its choice was brought about since it connected.
players: [{ card, index, nodes, codec, codecs, choice, settled }], everything that plays over Bluetooth; codec is the one in use, "" in a call.
failed: null, or { wanted, now }: the codec that brought no sound and the one that is heard instead.
During a call a codec is only kept; it comes with the good sound. ~/.local/state/muda/headphone-codecs.json: { card: codec }.
WirePlumber changes by itself while its setting AUTOMATIC is on, for all headsets alike. It is off, and never saved so,
only while the headset in use has a choice of its own: ~/.local/state/muda/headsets.json.
"""

import contextlib
import json
import os
import re
import select
import signal
import subprocess
import sys
import time

import sound

KEPT = sound.hooks.Kept(sound.KEPT.path.with_name("headsets.json"))
AUTOMATIC = "bluetooth.autoswitch-to-headset-profile"
CHOICES = ("auto", "sound", "calls")
CODECS = sound.hooks.Kept(sound.KEPT.path.with_name("headphone-codecs.json"))
# build_profile() of bluez5-device.c names the codec of the first one only in its description, in the language of the user
WRITTEN = {"aptX HD": "aptx_hd", "SBC-XQ": "sbc_xq", "aptX": "aptx", "LDAC": "ldac", "Opus": "opus_g", "AAC": "aac", "LC3": "lc3", "SBC": "sbc"}
SLOWEST = 6
BACK = 2


def way(name, profile):
    if name.startswith("headset-head-unit") or name == "bap-duplex":
        return "calls"
    return "sound" if profile["sinks"] > 0 and name != "pro-audio" else ""


def codec_of(name, profile):
    said = re.fullmatch(r"(?:a2dp|bap)-sink(?:-(.+))?", name)
    if not said:
        return ""
    return said[1] or next((codec for text, codec in WRITTEN.items() if text in profile["description"]), "")


def best(card, wanted, codec=""):
    """The profile with this codec, without one or where it is not offered the first of PipeWire"""
    able = [(codec != "" and codec_of(name, p) == codec, p["priority"], name) for name, p in card["profiles"].items()
            if p["available"] and way(name, p) == wanted]
    return max(able)[2] if able else ""


def codecs(card):
    """Those both sides can, the first of PipeWire first"""
    able = sorted(((p["priority"], codec_of(name, p)) for name, p in card["profiles"].items() if p["available"]), reverse=True)
    return [codec for _, codec in able if codec and not codec.endswith("_duplex")]


def now(card):
    return way(card["active_profile"], card["profiles"].get(card["active_profile"], {"sinks": 0}))


def of_card(card, what):
    return [d for d in sound.listed(what) if d["properties"].get("device.id") == card["properties"].get("object.id")]


def listeners(card):
    names, carried = [s["name"] for s in of_card(card, "sources")], sound.carried("in")
    return [s for s in sound.programs("source-output") if carried.get(s["source"]) in names and s["properties"].get("stream.monitor") != "true"]


def players():
    return [c for c in sound.listed("cards") if c["properties"].get("device.api") == "bluez5" and best(c, "sound")]


def cards():
    return [c for c in players() if best(c, "calls")]


def playing(card):
    """The codec that is heard, "" while there is no output or a call"""
    return next((d["properties"].get("api.bluez5.codec", "") for d in of_card(card, "sinks")), "") if now(card) == "sound" else ""


def microphone():
    able = [(int(s["properties"].get("priority.session", 0)), s["name"]) for s in sound.devices("in")
            if s["properties"].get("device.api") == "alsa"]
    return max(able)[1] if able else ""


def headsets(kept, settled):
    return [{"card": c["name"], "index": c["index"], "name": sound.card_name(c), "choice": kept.get(c["name"], "auto"), "now": now(c),
             "nodes": [d["name"] for what in ("sinks", "sources") for d in of_card(c, what)], "used": bool(listeners(c)), "settled": c["index"] in settled} for c in cards()]


def in_use(found):
    default = json.loads(sound.run("pactl", "-f", "json", "info"))["default_sink_name"]
    return next((c for c in found if default in [d["name"] for d in of_card(c, "sinks")]), found[0] if found else None)


def set_automatic(fixed):
    said = re.match(r"Value: (true|false)(?: \(Saved: (true|false)\))?", sound.run("wpctl", "settings", AUTOMATIC))
    if not said:
        return
    wanted = "false" if fixed else said[2] or "true"
    # The same value a second time takes its hooks away: evaluateAutoswitch(),
    # https://gitlab.freedesktop.org/pipewire/wireplumber/-/blob/0.5.21/src/scripts/device/autoswitch-bluetooth-profile.lua
    if said[1] != wanted:
        sound.run("wpctl", "settings", AUTOMATIC, wanted)


def turn(card, wanted):
    if now(card) != wanted:
        sound.run("pactl", "set-card-profile", card["name"], best(card, wanted, CODECS.read().get(card["name"], "")))


def find(name):
    return next((c for c in players() if c["name"] == name), None)


def heard(name):
    sound.ask_all_at_once()
    card = find(name)
    return playing(card) if card else ""


def until(there, limit):
    """Asks again each time the sound system says something new"""
    end = time.monotonic() + limit
    with subprocess.Popen(["pactl", "subscribe"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, env=sound.ENV) as told:
        try:
            while not there():
                if not select.select([told.stdout], [], [], max(0, end - time.monotonic()))[0] or not os.read(told.stdout.fileno(), 65536):
                    return there()
            return True
        finally:
            told.kill()


def arrives(name, wanted=""):
    """This codec is heard, without one any is"""
    def there():
        codec = heard(name)
        return codec != "" and wanted in ("", codec)

    return until(there, SLOWEST)


def streams_of(name):
    card = find(name)
    outputs = [d["index"] for d in of_card(card, "sinks")] if card else []
    return {s["index"] for s in sound.listed("sink-inputs") if s["sink"] in outputs}


@contextlib.contextmanager
def others_silent(name):
    """While the output of the headphones is away their programs play on another one: nobody in the room hears that"""
    playing_here = streams_of(name)
    own = [d["name"] for d in of_card(find(name), "sinks")]
    loud = [d["name"] for d in sound.devices("out") if d["name"] not in own and not d["mute"]] if playing_here else []

    def are_back():
        sound.ask_all_at_once()
        return playing_here & {s["index"] for s in sound.listed("sink-inputs")} <= streams_of(name)

    try:
        for output in loud:
            sound.run("pactl", "set-sink-mute", output, "1")
        yield
        if loud and heard(name) != "":
            until(are_back, BACK)
    finally:
        for output in loud:
            with contextlib.suppress(OSError):
                sound.run("pactl", "set-sink-mute", output, "0")


def tied(card):
    """Programs that the user sent to these headphones: a new codec makes a new output, they would go elsewhere"""
    names, carried, targets = [d["name"] for d in of_card(card, "sinks")], sound.carried("out"), sound.metadata()
    numbers = [s["properties"].get("object.id", "") for s in sound.programs("sink-input") if carried.get(s["sink"]) in names]
    return [n for n in numbers if (targets.get((n, "target.object")) or targets.get((n, "target.node")) or "-1") != "-1"]


def tie(name, numbers):
    card = find(name)
    output = next((d["name"] for d in of_card(card, "sinks")), "") if card else ""
    for number in numbers if output else []:
        try:
            sound.move(number, output)
        except OSError:
            continue


def bring(card, wish):
    """Plays in the wished codec. None, or what failed; then the way before is back, or the one that all headphones know"""
    name, before = card["name"], playing(card)
    profile = best(card, "sound", wish)
    wanted = codec_of(profile, card["profiles"][profile])
    if before == wanted:
        return None
    programs = tied(card)

    def wear(codec):
        sound.run("pactl", "set-card-profile", name, best(card, "sound", codec))
        return arrives(name, codec)

    with others_silent(name):
        came = wear(wanted)
        if not came and heard(name) == "":
            for codec in dict.fromkeys(c for c in (before, "sbc") if c and c != wanted):
                # set_profile() of bluez5-device.c takes a way without sound for SBC and does nothing when that is asked for, but not after "off"
                sound.run("pactl", "set-card-profile", name, "off")
                if wear(codec):
                    break
        tie(name, programs)
    return None if came else {"wanted": wanted, "now": heard(name)}


def in_call(card):
    return now(card) != "sound" or bool(listeners(card))


def keep_codec(name, codec):
    kept = {each: kind for each, kind in CODECS.read().items() if each != name} | ({name: codec} if codec else {})
    CODECS.write(kept)


def bring_kept(done):
    """The numbers of the cards that have their codec, and what failed"""
    settled, failed = [i for i in done if i], None
    for card in players():
        wish = CODECS.read().get(card["name"])
        if wish is None or str(card["index"]) in settled or in_call(card):
            continue
        if not playing(card):
            arrives(card["name"])
            card = find(card["name"])
            if card is None or in_call(card):
                continue
        problem = bring(card, wish)
        if problem or wish == "auto":
            keep_codec(card["name"], "")
        failed = problem or failed
        settled.append(str(card["index"]))
    return settled, failed


def settle(kept, done):
    found = cards()
    used = in_use(found)
    fixed = used is not None and used["name"] in kept
    set_automatic(fixed)
    chosen = [c for c in found if c["name"] in kept] if fixed else []
    for card in chosen:
        if str(card["index"]) not in done:
            turn(card, kept[card["name"]])
    return [c["index"] for c in chosen]


def played(kept, settled):
    return [{"card": c["name"], "index": c["index"], "nodes": [d["name"] for d in of_card(c, "sinks")], "codec": playing(c), "codecs": codecs(c),
             "choice": kept.get(c["name"], "auto"), "settled": str(c["index"]) in settled} for c in players()]


def answer(settled=(), brought=(), failed=None):
    sound.ask_all_at_once()
    return {"ok": True, "headsets": headsets(KEPT.read(), settled), "players": played(CODECS.read(), brought), "failed": failed, "microphone": microphone()}


def look(done="", brought=""):
    sound.ask_all_at_once()
    settled = settle(KEPT.read(), done.split(","))
    return answer(settled, *bring_kept(brought.split(",")))


def codec(name, wish):
    sound.ask_all_at_once()
    card = find(name)
    if not card or wish != "auto" and wish not in codecs(card):
        raise OSError("This device is not there any more")
    if in_call(card):
        keep_codec(name, wish)
        return answer()
    failed = bring(card, wish)
    if not failed:
        keep_codec(name, "" if wish == "auto" else wish)
    return answer((), [str(card["index"])], failed)


def choose(name, choice):
    sound.ask_all_at_once()
    card = next((c for c in cards() if c["name"] == name), None)
    if not card or choice not in CHOICES:
        raise OSError("This device is not there any more")
    kept = {each: kind for each, kind in KEPT.read().items() if each != name} | ({} if choice == "auto" else {name: choice})
    KEPT.write(kept)
    settled = settle(kept, [str(c["index"]) for c in cards()])
    if choice != "auto":
        turn(card, choice)
    elif not listeners(card):
        turn(card, "sound")
    return answer(settled)


def other():
    sound.ask_all_at_once()
    wanted = microphone()
    if not wanted:
        raise OSError("This computer has no microphone of its own")
    sound.run("pactl", "set-default-source", wanted)
    for card in cards():
        for stream in listeners(card):
            sound.follow(stream["properties"]["object.id"])
    return answer()


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    sound.hooks.serve({"look": look, "choose": choose, "codec": codec, "other": other})
