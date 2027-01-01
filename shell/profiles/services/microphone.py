#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# New: looked at sound.py (it plays files) and record.py (it writes one); this keeps the voice in memory only
"""What one says into a microphone, played back once.

  microphone.py SOURCE [clean]     SOURCE is the name of the PipeWire node; clean: the same words as they come, then as cleaner.qml makes them

It answers in lines of JSON: { ok, stage } when it plays, stage is "play", or "plain" and then "clean"; at last { ok, heard }, heard
false when it was silent.
"""

import array
import json
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

SECONDS = 4
SILENT = 100
SOUND = ("--raw", "--format=s16le", "--rate=48000", "--channels=1", "--client-name=muda-settings", "--latency-msec=60")


def say(**words):
    print(json.dumps(words), flush=True)


def started(program, *args, **pipes):
    return subprocess.Popen(["setpriv", "--pdeathsig", "TERM", program, *args, *SOUND], stderr=subprocess.PIPE, **pipes)


def listen(source, *how):
    recorder = started("parec", f"--device={source}", *how, stdout=subprocess.PIPE)
    try:
        voice, complaint = recorder.communicate(timeout=SECONDS)
    except subprocess.TimeoutExpired:
        recorder.kill()
        return recorder.communicate()[0]
    raise OSError(complaint.decode(errors="replace").strip() or "The microphone stopped")


def loudest(voice):
    return max(map(abs, array.array("h", voice[:len(voice) // 2 * 2])), default=0)


def play(voice):
    player = started("pacat", "--playback", stdin=subprocess.PIPE)
    complaint = player.communicate(voice, timeout=SECONDS * 3)[1]
    if player.returncode:
        raise OSError(complaint.decode(errors="replace").strip() or "The sound cannot be played")


def past_the_filter(source):
    """WirePlumber links what belongs to the group of a filter to the device itself"""
    return f"--property=node.link-group=muda-clean-{source}"


def tryout(source, clean=""):
    ways = {"plain": [past_the_filter(source)], "clean": []} if clean else {"play": []}
    with ThreadPoolExecutor() as both:
        voices = dict(zip(ways, both.map(lambda how: listen(source, *how), ways.values())))
    heard = max(map(loudest, voices.values())) > SILENT
    if heard:
        for stage, voice in voices.items():
            say(ok=True, stage=stage)
            play(voice)
    say(ok=True, heard=heard)


if __name__ == "__main__":
    try:
        tryout(*sys.argv[1:])
    except (OSError, TypeError, subprocess.TimeoutExpired) as error:
        say(ok=False, error=str(error))
