#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Records the screen with wf-recorder or gpu-screen-recorder, the first that is there and works.
#   record.py can                                      what there is, as JSON
#   record.py start FOLDER "X,Y WxH" [--sound] [--mic]  an area; stays until the recording ends
#   record.py start FOLDER SCREEN [--sound] [--mic]     a whole screen, by its name
#   record.py stop | pause | discard                    pause again: goes on
#   record.py audio sound|mic on|off                    while it records
#   record.py replay FOLDER SCREEN SECONDS [--sound] [--mic]  keeps the last seconds; stays
#   record.py replay-save | replay-stop
#   record.py portal-stop [PID]                         ends what a program records through the portal
# wf-recorder comes first: it asks the compositor, so windows kept out of recordings stay out.
# gpu-screen-recorder reads the screen itself; only it can keep the last seconds.
# The state is written the way Caelestia does, so its Recorder shows ours too.
import fcntl
import json
import os
import queue
import re
import shutil
import signal
import subprocess
import sys
import time
from pathlib import Path

sys.path.insert(0, os.environ.get("MUDA_MODULES_ROOT") or str(Path(__file__).resolve().parents[3] / "modules"))
import hooks  # noqa: E402

RUN = Path(os.environ["XDG_RUNTIME_DIR"]) / "caelestia"
STATE = RUN / "record.json"
REPLAY = RUN / "muda-replay.json"
RECORDERS = ("wf-recorder", "gpu-screen-recorder")
MIX = "muda_record"


def note(title, text, *more):
    try:
        return subprocess.run(["notify-send", "-a", "Screen recorder", "-i", "media-record", *more, title, text], capture_output=True, text=True, timeout=120).stdout.strip()
    except (OSError, subprocess.TimeoutExpired):
        return ""


def ticks(pid):
    """When the process started; None if it is gone"""
    try:
        fields = Path(f"/proc/{pid}/stat").read_text().rpartition(")")[2].split()
    except OSError:
        return None
    return None if fields[0] == "Z" else int(fields[19])


def save(state, file=STATE):
    hooks.write(file, json.dumps(state))


def live(file=STATE):
    try:
        state = json.loads(file.read_text())
    except (OSError, ValueError):
        return None
    return state if state.get("pid") and ticks(state["pid"]) == state["startTicks"] else None


def pactl(*args):
    try:
        done = subprocess.run(["pactl", *args], capture_output=True, text=True, timeout=5)
    except (OSError, subprocess.TimeoutExpired):
        return None
    return done.stdout.strip() if done.returncode == 0 else None


class Mix:
    """Sound of the computer and microphone in one track: a silent output of ours that both are
    copied to, so each can be switched while it records. Gone when the recording ends."""

    @staticmethod
    def parts():
        out = {}
        for line in (pactl("list", "short", "modules") or "").splitlines():
            number, name, args = (line.split("\t") + ["", ""])[:3]
            if MIX in args:
                kind = "mix" if name == "module-null-sink" else "sound" if "source=" in args else "mic"
                out.setdefault(kind, []).append(number)
        return out

    @staticmethod
    def switch(kind, on):
        there = Mix.parts()
        if "mix" not in there or on == (kind in there):
            return
        if not on:
            for number in there[kind]:
                pactl("unload-module", number)
            return
        source = []
        if kind == "sound":
            sink = pactl("get-default-sink")
            if not sink or sink == MIX:
                return
            source = [f"source={sink}.monitor"]
        pactl("load-module", "module-loopback", *source, f"sink={MIX}", "latency_msec=30")

    @staticmethod
    def open(sound, mic):
        Mix.close()
        if pactl("load-module", "module-null-sink", f"sink_name={MIX}", "sink_properties=device.description=Recording") is None:
            return False
        Mix.switch("sound", sound)
        Mix.switch("mic", mic)
        return True

    @staticmethod
    def close():
        for numbers in Mix.parts().values():
            for number in numbers:
                pactl("unload-module", number)


def command(program, target, mixed, file):
    area = re.fullmatch(r"(-?\d+),(-?\d+) (\d+)x(\d+)", target)
    if program == "wf-recorder":
        # The usual video format wants even sizes. -D: without it a still picture never lets it end
        out = [program, "-D", "-f", str(file), "-F", "crop=trunc(iw/2)*2:trunc(ih/2)*2"]
        out += ["-g", target] if area else ["-o", target]
        return out + ([f"--audio={MIX}.monitor", "--audio-backend=pulse"] if mixed else [])
    if area:
        x, y, w, h = (int(v) for v in area.groups())
        where = ["-w", "region", "-region", f"{w}x{h}+{x}+{y}"]
    else:
        where = ["-w", target]
    return [program, *where, "-f", "60", *(["-a", f"device:{MIX}.monitor"] if mixed else []), "-o", str(file)]


def join(parts, file):
    """The pieces between the pauses as one video"""
    if len(parts) == 1:
        return [parts[0].rename(hooks.reserve(file))]
    listing = parts[0].with_suffix(".txt")
    listing.write_text("".join("file '" + str(p).replace("'", "'\\''") + "'\n" for p in parts))
    work = parts[0].with_name(f".whole-{file.name}")
    done = subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-f", "concat", "-safe", "0", "-i", str(listing), "-c", "copy", str(work)], capture_output=True)
    listing.unlink()
    if done.returncode == 0 and work.stat().st_size > 0:
        whole = work.rename(hooks.reserve(file))
        for p in parts:
            p.unlink()
        return [whole]
    # Nothing is lost: the pieces stay, one file each
    work.unlink(missing_ok=True)
    return [p.rename(hooks.reserve(file)) for p in parts]


def start(folder, target, sound, mic):
    RUN.mkdir(parents=True, exist_ok=True)
    lock = open(RUN / "muda-record.lock", "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        return
    if live():
        return
    there = [p for p in RECORDERS if shutil.which(p)]
    if not there:
        note("The screen cannot be recorded", "It needs the program wf-recorder or gpu-screen-recorder")
        return
    folder = Path(folder)
    folder.mkdir(parents=True, exist_ok=True)
    # The list in Caelestia's own panel knows its recordings by their name
    file = folder / time.strftime("Screen Recording %Y-%m-%d %H%M%S.mp4" if folder.name == "Screen recordings" else "recording_%Y%m%d_%H-%M-%S.mp4")
    child = None
    end = pause = discard = False
    told = queue.SimpleQueue()  # its put() may be called while get() runs: https://docs.python.org/3/library/queue.html#queue.SimpleQueue.put

    def interrupt():
        if child and child.poll() is None:
            child.send_signal(signal.SIGINT)

    def on_stop(*_):
        nonlocal end
        end = True
        told.put(None)
        interrupt()

    def on_discard(*_):
        nonlocal discard
        discard = True
        on_stop()

    def on_pause(*_):
        nonlocal pause
        pause = not pause
        told.put(None)
        if pause:
            interrupt()

    # At logout the video is finished first
    for number in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
        signal.signal(number, on_stop)
    signal.signal(signal.SIGUSR1, on_discard)
    signal.signal(signal.SIGUSR2, on_pause)

    # Also silent at first, so that sound can be switched on later
    mixed = Mix.open(sound, mic)
    if (sound or mic) and not mixed:
        note("Recording without sound", "It needs the program pactl")
    log = RUN / "record.log"
    state = {"pid": os.getpid(), "startTicks": ticks(os.getpid()), "outputPath": str(file), "region": target if " " in target else "",
             "startedAt": int(time.time() * 1000), "pausedSince": 0, "pausedTotal": 0, "program": there[0], "screen": "" if " " in target else target}
    parts = []
    while not end:
        if pause:
            state["pausedSince"] = int(time.time() * 1000)
            save(state)
            while pause and not end:
                told.get()
            state["pausedTotal"] += int(time.time() * 1000) - state["pausedSince"]
            state["pausedSince"] = 0
            continue
        part = folder / f".{len(parts)}-{file.name}"
        begun = time.monotonic()
        with open(log, "w") as out:
            child = subprocess.Popen(command(there[0], target, mixed, part), stdin=subprocess.DEVNULL, stdout=out, stderr=out)
        state["program"] = there[0]
        save(state)
        if end or pause:
            interrupt()
        child.wait()
        if part.exists() and part.stat().st_size > 0:
            parts.append(part)
            if not pause:
                break
        else:
            part.unlink(missing_ok=True)
            if end or pause:
                continue
            # Did not even begin: the other one
            if time.monotonic() - begun > 3 or parts or len(there) == 1:
                break
            there = there[1:]
    STATE.unlink(missing_ok=True)
    if mixed:
        Mix.close()
    if discard:
        for p in parts:
            p.unlink(missing_ok=True)
        return
    if not parts:
        lines = log.read_text(errors="replace").strip().splitlines() if log.exists() else []
        if not end:
            note("The screen could not be recorded", lines[-1][:200] if lines else "")
        return
    done = join(parts, file)
    lock.close()
    saved(done[0])


def picture(video):
    """A frame of the video for the notice"""
    out = RUN / "record.png"
    try:
        done = subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-i", str(video), "-frames:v", "1", "-vf", "scale=640:-2", str(out)], capture_output=True, timeout=20)
    except (OSError, subprocess.TimeoutExpired):
        return []
    return ["-h", f"string:image-path:{out}"] if done.returncode == 0 else []


def saved(video):
    answer = note("Screen recording saved", video.name, *picture(video), "--action=default=Open", "--action=copy=Copy", "--action=folder=Folder")
    if answer == "copy":
        subprocess.run(["wl-copy", "--type", "text/uri-list"], input=f"{video.absolute().as_uri()}\r\n".encode(), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    elif answer in ("default", "folder"):
        modules = os.environ.get("MUDA_MODULES_ROOT") or Path(__file__).resolve().parents[3] / "modules"
        subprocess.Popen([str(Path(modules) / "files/open"), *([] if answer == "default" else ["--select"]), str(video)], start_new_session=True)


def replay(folder, screen, seconds, sound, mic):
    RUN.mkdir(parents=True, exist_ok=True)
    if live(REPLAY):
        return
    folder = Path(folder)
    folder.mkdir(parents=True, exist_ok=True)
    audio = "|".join((["default_output"] if sound else []) + (["default_input"] if mic else []))
    before = set(folder.iterdir())
    child = subprocess.Popen(["gpu-screen-recorder", "-w", screen, "-f", "60", "-c", "mp4", "-r", str(int(seconds)), *(["-a", audio] if audio else []), "-o", str(folder)],
                             stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True)
    for number in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
        signal.signal(number, lambda *_: child.send_signal(signal.SIGINT))
    save({"pid": child.pid, "startTicks": ticks(child.pid) or 0, "screen": screen}, REPLAY)
    last = ""
    begun = time.monotonic()
    try:
        # It says every second how many pictures it got
        for line in child.stderr:
            found = re.search(r"update fps: (\d+)", line)
            if found:
                print(json.dumps({"fps": int(found.group(1))}), flush=True)
            elif line.strip():
                last = line.strip()
            new = {f for f in folder.iterdir() if f.suffix == ".mp4" and f.name.startswith("Replay_")} - before
            for file in new:
                before.add(file)
                print(json.dumps({"saved": str(file)}), flush=True)
    except BrokenPipeError:
        os.dup2(os.open(os.devnull, os.O_WRONLY), 1)
    finally:
        if child.poll() is None:
            child.send_signal(signal.SIGINT)
        child.wait()
        REPLAY.unlink(missing_ok=True)
    if child.returncode and time.monotonic() - begun < 5:
        note("The last seconds cannot be kept", last[:200])


BACKEND = "org.freedesktop.impl.portal.desktop.hyprland"


def busctl(*args):
    try:
        done = subprocess.run(["busctl", "--user", *args], capture_output=True, text=True, timeout=5)
    except (OSError, subprocess.TimeoutExpired):
        return ""
    return done.stdout if done.returncode == 0 else ""


def program(pid):
    try:
        return os.readlink(f"/proc/{pid}/exe")
    except OSError:
        return ""


def portal_stop(pid):
    """Closes the session of that program, as the portal itself would. The name of the one who asked
    is in the path: .../session/1_234/TOKEN. A program may record from a helper process of its own."""
    sessions = []
    for path in busctl("--list", "tree", BACKEND).split():
        found = re.search(r"/session/(\d+_\d+)/[^/]+$", path)
        if found:
            owner = busctl("call", "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "GetConnectionUnixProcessID", "s", ":" + found.group(1).replace("_", ".")).split()
            sessions.append((path, int(owner[1]) if len(owner) == 2 else 0))
    chosen = [s for s in sessions if s[1] == pid] or [s for s in sessions if s[1] and program(pid) and program(s[1]) == program(pid)]
    for path, _ in chosen:
        busctl("call", BACKEND, path, "org.freedesktop.impl.portal.Session", "Close")
    print(json.dumps({"ok": bool(chosen)}))


def main(args):
    state = live()
    what = args[0]
    flags = ("--sound" in args, "--mic" in args)
    if what == "can":
        name = next(filter(shutil.which, RECORDERS), "")
        print(json.dumps({"recorder": name, "pause": bool(name and shutil.which("ffmpeg")), "replay": bool(shutil.which("gpu-screen-recorder")),
                          "sound": bool(shutil.which("pactl")), "obs": bool(shutil.which("obs")),
                          "text": bool(shutil.which("tesseract"))}))
    elif what == "start":
        start(args[1], args[2], *flags)
    elif what in ("stop", "pause", "discard") and state:
        os.kill(state["pid"], {"stop": signal.SIGINT, "pause": signal.SIGUSR2, "discard": signal.SIGUSR1}[what])
    elif what == "audio" and state:
        Mix.switch("mic" if args[1] == "mic" else "sound", args[2] == "on")
    elif what == "replay":
        replay(args[1], args[2], args[3], *flags)
    elif what in ("replay-save", "replay-stop") and live(REPLAY):
        os.kill(live(REPLAY)["pid"], signal.SIGUSR1 if what == "replay-save" else signal.SIGINT)
    elif what == "portal-stop":
        portal_stop(int(args[1]))


main(sys.argv[1:])
