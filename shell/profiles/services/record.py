#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Records the screen with wf-recorder or gpu-screen-recorder, the first that is there and works.
#   record.py can FOLDER...                            what there is, as JSON; rescue: a recording was left there
#   record.py start FOLDER USUAL "X,Y WxH" [--sound] [--mic]  an area; stays until the recording ends
#   record.py start FOLDER USUAL SCREEN [--sound] [--mic]     a whole screen, by its name
#                                                      USUAL: the folder that is taken while FOLDER cannot be used
#   record.py stop | pause | discard                    pause again: goes on
#   record.py finish                                    stops it and returns when its file is whole
#   record.py audio sound|mic on|off                    while it records
#   record.py rescue FOLDER...                         what a power cut or a crash left there gets its name
#   record.py replay USUAL SCREEN SECONDS [--sound] [--mic]  keeps the last seconds; stays
#   record.py replay-save FOLDER | replay-stop
#   record.py portal-stop [PID]                         ends what a program records through the portal
# wf-recorder comes first: it asks the compositor, so windows kept out of recordings stay out.
# gpu-screen-recorder reads the screen itself; only it can keep the last seconds.
# The state is written the way Caelestia does, so its Recorder shows ours too.
import contextlib
import fcntl
import glob
import html
import itertools
import os
import re
import select
import shutil
import signal
import subprocess
import sys
import time
from operator import attrgetter
from pathlib import Path

MODULES = os.environ.get("MUDA_MODULES_ROOT") or str(Path(__file__).resolve().parents[3] / "modules")
sys.path.insert(0, MODULES)
import hooks  # noqa: E402

RUN = Path(os.environ["XDG_RUNTIME_DIR"]) / "caelestia"
STATE = RUN / "record.json"
REPLAY = RUN / "muda-replay.json"
LOG = RUN / "record.log"
LOCK = RUN / "muda-record.lock"
MIX = "muda_record"
PORTAL = "org.freedesktop.impl.portal.desktop.hyprland"
SECONDS_BETWEEN_LOOKS = 5
FULL = f"Less than {hooks.ROOM_FOR_VIDEO >> 20} MB are free on its disk"
PIECE = re.compile(r"\.(\d+)-((?:Screen Recording |recording_).+\.mp4)")
AREA = re.compile(r"(-?\d+),(-?\d+) (\d+)x(\d+)")

TELL = {"stop": signal.SIGINT, "pause": signal.SIGUSR2, "discard": signal.SIGUSR1}
ENDS = {**dict.fromkeys((signal.SIGTERM, signal.SIGINT, signal.SIGHUP), "stop"), signal.SIGUSR1: "discard"}
WANTED_AFTER = {
    "film": {**ENDS, signal.SIGUSR2: "pause"},
    "pause": {**ENDS, signal.SIGUSR2: "film"},
    "stop": {signal.SIGUSR1: "discard"},
    "discard": {},
}


NOTICE = ["notify-send", "-a", "Screen recorder", "-i", "media-record", "-h", "boolean:x-muda:true"]


def note(title, text, *more):
    hooks.asked([*NOTICE, *more, title, text], 120)


def answer_to(title, text, picture, *actions):
    """What was pressed within two minutes; then the notice stays without its buttons, for nobody hears them any more"""
    with contextlib.suppress(OSError):
        made = picture.stat().st_mtime_ns if picture else 0
        shown = ["-h", f"string:image-path:{picture}"] if picture else []
        with subprocess.Popen([*NOTICE, "-p", *shown, *actions, title, text], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True) as asked:
            number = asked.stdout.readline().strip()
            try:
                return asked.communicate(timeout=120)[0].strip()
            except subprocess.TimeoutExpired:
                asked.kill()
        note(title, text, "-r", number, *(shown if picture and picture.stat().st_mtime_ns == made else []))
    return ""


def live(file=STATE):
    state = hooks.read_json(file) or {}
    return state if state.get("pid") and hooks.ticks(state["pid"]) == state["startTicks"] else None


def claim(file):
    """The lock, held until it is closed; None while another process has it"""
    file.parent.mkdir(parents=True, exist_ok=True)
    lock = file.open("w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        return None
    return lock


def now():
    return int(time.time() * 1000)


def pactl(*words):
    status, said = hooks.asked(["pactl", *words], 5)
    return status == 0, said.strip()


def mixed_in():
    """Sound of the computer and microphone in one track: a silent output of ours, "mix", that both are copied to, so
    each can be switched while it records. { kind: its modules in the sound server }"""
    found = {}
    for line in pactl("list", "short", "modules")[1].splitlines():
        number, name, words = (line.split("\t") + ["", ""])[:3]
        if MIX in words:
            kind = "mix" if name == "module-null-sink" else "sound" if "source=" in words else "mic"
            found.setdefault(kind, []).append(number)
    return found


def unload(modules):
    for number in modules:
        pactl("unload-module", number)


def switch(kind, on):
    there = mixed_in()
    if "mix" not in there or on == (kind in there):
        return
    if not on:
        unload(there[kind])
        return
    source = []
    if kind == "sound":
        output = pactl("get-default-sink")[1]
        if output in ("", MIX):
            return
        source = [f"source={output}.monitor"]
    pactl("load-module", "module-loopback", *source, f"sink={MIX}", "latency_msec=30")


def close_mix():
    unload(itertools.chain(*mixed_in().values()))


def open_mix(sound, mic):
    close_mix()
    made, _ = pactl("load-module", "module-null-sink", f"sink_name={MIX}", "sink_properties=device.description=Recording")
    if made:
        switch("sound", sound)
        switch("mic", mic)
    return made


def recorders():
    return [name for name, *needs in (("wf-recorder", "ffmpeg"), ("gpu-screen-recorder",)) if all(map(shutil.which, (name, *needs)))]


def recording(program, target, mixed, file):
    """The recorder first, then who writes the file. Either way it can be opened after a power cut: gpu-screen-recorder
    sees to that itself, wf-recorder has no option for it: https://github.com/ammen99/wf-recorder/blob/v0.6.0/src/frame-writer.cpp#L692"""
    area = AREA.fullmatch(target)
    with LOG.open("w") as log:
        quiet = {"stdin": subprocess.DEVNULL, "stdout": log, "stderr": log}
        if program != "wf-recorder":
            where = ["region", "-region", "{2}x{3}+{0}+{1}".format(*area.groups())] if area else [target]
            heard = ["-a", f"device:{MIX}.monitor"] if mixed else []
            return [subprocess.Popen([program, "-w", *where, "-f", "60", *heard, "-o", str(file)], **quiet)]
        heard = [f"--audio={MIX}.monitor", "--audio-backend=pulse"] if mixed else []
        out, into = os.pipe()
        try:
            writer = subprocess.Popen(["ffmpeg", "-nostdin", "-v", "error", "-f", "nut", "-i", "pipe:0", "-map", "0", "-c", "copy", "-movflags", "+hybrid_fragmented", "-frag_duration", "2000000", "-flush_packets", "1", str(file)],
                                      stdin=out, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            # The usual video format wants even sizes. -D: without it a still picture never lets it end
            return [subprocess.Popen([program, "-D", "-m", "nut", "-f", f"pipe:{into}", "-F", "crop=trunc(iw/2)*2:trunc(ih/2)*2", "-g" if area else "-o", target, *heard],
                                     pass_fds=(into,), **quiet), writer]
        finally:
            os.close(out)
            os.close(into)


def roomy(folder):
    try:
        return shutil.disk_usage(folder).free > hooks.ROOM_FOR_VIDEO
    except OSError:
        return False


def filled(file):
    try:
        return file.stat().st_size > 0
    except OSError:
        return False


def place(folder, usual):
    there = hooks.place(folder, usual, hooks.ROOM_FOR_VIDEO)
    if there != folder:
        note("The folder for recordings cannot be used", html.escape(f"{folder} is gone, full or read only. The recording goes to {usual}", quote=False))
    return there


def drop(file):
    with contextlib.suppress(OSError):
        file.unlink()


def moved(video, goal):
    """Under that name or the next free one, also on another disk; the old one goes only when the new one is whole"""
    goal = hooks.reserve(goal)
    try:
        with contextlib.suppress(OSError):
            return video.replace(goal)
        shutil.copyfile(video, goal)
        hooks.on_disk(goal)
    except OSError:
        drop(goal)
        raise
    drop(video)
    return goal


def named(video, *goals):
    """Under the first of these names that can be had, else it stays as it is: a recording is never lost"""
    for goal in goals:
        if goal == video:
            break
        with contextlib.suppress(OSError):
            return moved(video, goal)
    return video


def joined(pieces, whole):
    listing = pieces[0].with_suffix(".txt")
    drop(whole)
    try:
        if shutil.disk_usage(whole.parent).free < sum(piece.stat().st_size for piece in pieces) + hooks.ROOM_FOR_VIDEO:
            return False
        listing.write_text("".join("file '" + str(piece).replace("'", "'\\''") + "'\n" for piece in pieces))
        status, _ = hooks.asked(["ffmpeg", "-nostdin", "-v", "error", "-f", "concat", "-safe", "0", "-i", str(listing), "-c", "copy", str(whole)], None)
        if status or not filled(whole):
            return False
        hooks.on_disk(whole)
        return True
    except OSError:
        return False
    finally:
        drop(listing)


def join(pieces, file, usual):
    """The pieces between the pauses as one video, and they go only when it has its name; where that fails they stay, one file each"""
    whole = pieces[0].with_name(f".whole-{file.name}")
    goals = (file, usual / file.name)
    if len(pieces) > 1 and joined(pieces, whole):
        video = named(whole, *goals)
        for piece in pieces:
            drop(piece)
        return [video]
    drop(whole)
    return [named(piece, *goals) for piece in pieces]


def start(folder, usual, target, sound, mic):
    lock = claim(LOCK)
    if not lock or live():
        return
    there = recorders()
    if not there:
        note("The screen cannot be recorded", "It needs the program wf-recorder or gpu-screen-recorder")
        return
    # A signal is a byte in a pipe, so none is lost between two waits: https://docs.python.org/3/library/signal.html#signal.set_wakeup_fd
    signals, teller = os.pipe2(os.O_NONBLOCK | os.O_CLOEXEC)
    signal.set_wakeup_fd(teller)
    for number in (signal.SIGCHLD, *WANTED_AFTER["film"]):
        signal.signal(number, lambda *_: None)

    def after_signals(wanted, seconds):
        """What is wanted after all that came; waits so long for the first"""
        while select.select([signals], [], [], seconds)[0]:
            wanted = WANTED_AFTER[wanted].get(os.read(signals, 1)[0], wanted)
            seconds = 0
        return wanted

    folder = place(folder, usual)
    # The list in Caelestia's own panel knows its recordings by their name
    name = time.strftime("Screen Recording %Y-%m-%d %H%M%S.mp4" if usual.name == "Screen recordings" else "recording_%Y%m%d_%H-%M-%S.mp4")
    area, screen = (target, "") if " " in target else ("", target)
    state = {"pid": os.getpid(), "startTicks": hooks.ticks(os.getpid()), "outputPath": str(folder / name), "region": area,
             "startedAt": now(), "pausedSince": 0, "pausedTotal": 0, "program": there[0], "screen": screen}
    hooks.write_json(STATE, state)
    # Also silent at first, so that sound can be switched on later
    mixed = open_mix(sound, mic)
    if (sound or mic) and not mixed:
        note("Recording without sound", "It needs the program pactl")
    state["startedAt"] = now()
    wanted = "film"
    pieces = []
    full = False
    while (wanted := after_signals(wanted, 0)) in ("film", "pause"):
        if wanted == "pause":
            state["pausedSince"] = now()
            hooks.write_json(STATE, state)
            while wanted == "pause":
                wanted = after_signals(wanted, None)
            state["pausedTotal"] += now() - state["pausedSince"]
            state["pausedSince"] = 0
            continue
        folder = place(folder, usual)
        if full := not roomy(folder):
            break
        piece = folder / f".{len(pieces)}-{name}"
        pieces.append(piece)
        begun = time.monotonic()
        child, *writer = recording(there[0], target, mixed, piece)
        state |= {"outputPath": str(folder / name), "program": there[0]}
        hooks.write_json(STATE, state)
        asked = False
        while child.poll() is None:
            full = full or not roomy(folder)
            if not asked and (full or wanted != "film"):
                child.send_signal(signal.SIGINT)
                asked = True
            wanted = after_signals(wanted, SECONDS_BETWEEN_LOOKS)
        for each in writer:
            each.wait()
        full = full or not roomy(folder)
        another_folder = folder != usual and (full or hooks.place(folder, usual, hooks.ROOM_FOR_VIDEO) == usual)
        if wanted != "film" or another_folder or (asked and not full):
            continue
        began = any(map(filled, pieces)) or time.monotonic() - begun > 3
        if full or began or len(there) == 1:
            break
        there = there[1:]
    STATE.unlink(missing_ok=True)
    if mixed:
        close_mix()
    kept = [piece for piece in pieces if filled(piece) and wanted != "discard"]
    for piece in pieces:
        if piece not in kept:
            drop(piece)
    if not kept:
        if wanted == "film":
            lines = LOG.read_text(errors="replace").strip().splitlines() if LOG.exists() else []
            note("The screen could not be recorded", FULL if full else lines[-1][:200] if lines else "")
        return
    done = [video for there, some in itertools.groupby(kept, attrgetter("parent")) for video in join(list(some), there / name, usual)]
    lock.close()
    if folder != usual and any(video.parent == usual for video in done):
        place(folder, usual)
    if full and wanted == "film":
        saved(done[0], "The recording ended, the disk is almost full", f"{FULL}. Saved until then: {done[0].name}")
    else:
        saved(done[0])


def readable(video):
    return hooks.asked(["ffprobe", "-v", "error", "-select_streams", "v:0", "-read_intervals", "%+#1", "-show_entries", "packet=size", "-of", "csv=p=0", str(video)], 60)[1].strip() != ""


def pieces_in(folder):
    """{ name of the recording: its pieces in order }"""
    found = {}
    with contextlib.suppress(OSError):
        for file in folder.iterdir():
            if (known := PIECE.fullmatch(file.name)) and filled(file):
                found.setdefault(known[2], []).append((int(known[1]), file))
    return {name: [file for _, file in sorted(pieces)] for name, pieces in found.items()}


def rescue(folders):
    alone = claim(RUN / "muda-rescue.lock")
    recorder = claim(LOCK)
    if not alone or not recorder:
        return
    left = [(folder / name, pieces) for folder in dict.fromkeys(folders) for name, pieces in pieces_in(folder).items()]
    recorder.close()
    done = []
    for file, pieces in left:
        if whole := list(filter(readable, pieces)):
            done += join(whole, file, file.parent)
    alone.close()
    if done:
        hooks.asked(["gdbus", "wait", "--session", "--timeout", "60", "org.freedesktop.Notifications"], None)
        saved(done[-1], "A recording that was cut off is saved", ", ".join(video.name for video in done[-3:]))


def saved(video, title="Screen recording saved", text=""):
    frame = RUN / "record.png"
    status, _ = hooks.asked(["ffmpeg", "-nostdin", "-v", "error", "-y", "-i", str(video), "-frames:v", "1", "-vf", "scale=640:-2", str(frame)], 20)
    answer = answer_to(title, text or video.name, None if status else frame, "--action=default=Open", "--action=copy=Copy", "--action=folder=Folder")
    if answer == "copy":
        subprocess.run(["wl-copy", "--type", "text/uri-list"], input=f"{video.absolute().as_uri()}\r\n".encode(), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    elif answer in ("default", "folder"):
        subprocess.Popen([f"{MODULES}/files/open", *(["--select"] if answer == "folder" else []), str(video)], start_new_session=True)


def replay(folder, screen, seconds, sound, mic):
    if live(REPLAY):
        return
    folder.mkdir(parents=True, exist_ok=True)
    audio = "|".join(device for device, on in (("default_output", sound), ("default_input", mic)) if on)
    before = set(folder.iterdir())
    child = subprocess.Popen(["gpu-screen-recorder", "-w", screen, "-f", "60", "-c", "mp4", "-r", str(int(seconds)), *(["-a", audio] if audio else []), "-o", str(folder)],
                             stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True)
    for number in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
        signal.signal(number, lambda *_: child.send_signal(signal.SIGINT))
    hooks.write_json(REPLAY, {"pid": child.pid, "startTicks": hooks.ticks(child.pid) or 0, "screen": screen, "usual": str(folder)})
    last = ""
    begun = time.monotonic()
    try:
        # It says every second how many pictures it got
        for line in child.stderr:
            if found := re.search(r"update fps: (\d+)", line):
                hooks.say({"fps": int(found[1])})
            else:
                last = line.strip() or last
            still_open = set(map(os.path.realpath, glob.glob(f"/proc/{child.pid}/fd/*")))
            for file in set(folder.glob("Replay_*.mp4")) - before:
                if os.path.realpath(file) not in still_open:
                    before.add(file)
                    chosen = Path((live(REPLAY) or {}).get("folder", folder))
                    hooks.say({"saved": str(named(file, place(chosen, folder) / file.name))})
    except BrokenPipeError:
        os.dup2(os.open(os.devnull, os.O_WRONLY), 1)
    finally:
        if child.poll() is None:
            child.send_signal(signal.SIGINT)
        child.wait()
        REPLAY.unlink(missing_ok=True)
    if child.returncode and time.monotonic() - begun < 5:
        note("The last seconds cannot be kept", last[:200])


def busctl(*words):
    return hooks.asked(["busctl", "--user", *words], 5)[1].split()


def portal_stop(pid):
    """Closes the session of that program, as the portal itself would. The name of the one who asked
    is in the path: .../session/1_234/TOKEN. A program may record from a helper process of its own."""
    owners = {}
    for path in busctl("--list", "tree", PORTAL):
        if found := re.search(r"/session/(\d+_\d+)/[^/]+$", path):
            owner = busctl("call", "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "GetConnectionUnixProcessID", "s", ":" + found[1].replace("_", "."))
            owners[path] = int(owner[1]) if len(owner) == 2 else 0
    program = os.path.realpath(f"/proc/{pid}/exe")
    chosen = [path for path, owner in owners.items() if owner == pid] or [path for path, owner in owners.items() if os.path.realpath(f"/proc/{owner}/exe") == program]
    for path in chosen:
        busctl("call", PORTAL, path, "org.freedesktop.impl.portal.Session", "Close")
    hooks.say({"ok": bool(chosen)})


def can(folders):
    return {"recorder": next(iter(recorders()), ""), "pause": bool(recorders() and shutil.which("ffmpeg")), "replay": bool(shutil.which("gpu-screen-recorder")),
            "sound": bool(shutil.which("pactl")), "obs": bool(shutil.which("obs")), "text": bool(shutil.which("tesseract")),
            "rescue": not live() and any(map(pieces_in, folders))}


def main(what, *words):
    flags = ("--sound" in words, "--mic" in words)
    if what == "can":
        hooks.say(can(map(Path, words)))
    elif what == "start":
        start(Path(words[0]), Path(words[1]), words[2], *flags)
    elif what == "rescue":
        rescue(map(Path, words))
    elif what == "finish":
        if state := live():
            os.kill(state["pid"], TELL["stop"])
        with hooks.locked(LOCK):
            pass
    elif what in TELL and (state := live()):
        os.kill(state["pid"], TELL[what])
    elif what == "audio" and live():
        switch(words[0], words[1] == "on")
    elif what == "replay":
        replay(Path(words[0]), *words[1:3], *flags)
    elif what == "replay-save" and (kept := live(REPLAY)):
        if roomy(kept["usual"]):
            hooks.write_json(REPLAY, {**kept, "folder": words[0]})
            os.kill(kept["pid"], signal.SIGUSR1)
        else:
            note("The last seconds are not saved", FULL)
    elif what == "replay-stop" and (kept := live(REPLAY)):
        os.kill(kept["pid"], signal.SIGINT)
    elif what == "portal-stop":
        portal_stop(int(words[0]))


main(*sys.argv[1:])
