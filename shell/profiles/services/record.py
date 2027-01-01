#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Records the screen with wf-recorder or gpu-screen-recorder, the first that is there and works.
#   record.py can                                      what there is, as JSON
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
import errno
import fcntl
import html
import json
import os
import queue
import re
import select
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
SECONDS_BETWEEN_LOOKS = 5
FULL = f"Less than {hooks.ROOM_FOR_VIDEO >> 20} MB are free on its disk"
PIECE = re.compile(r"\.(\d+)-((?:Screen Recording |recording_).+\.mp4)")


def note(title, text, *more):
    try:
        return subprocess.run(["notify-send", "-a", "Screen recorder", "-i", "media-record", "-h", "boolean:x-muda:true", *more, title, text], capture_output=True, text=True, timeout=120).stdout.strip()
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


def claim(name):
    """The lock of that name, held until it is closed; None while another process has it"""
    RUN.mkdir(parents=True, exist_ok=True)
    lock = open(RUN / name, "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        lock.close()
        return None
    return lock


def output(*command):
    """What it says; None when it failed"""
    try:
        done = subprocess.run(command, capture_output=True, text=True, timeout=5)
    except (OSError, subprocess.TimeoutExpired):
        return None
    return done.stdout.strip() if done.returncode == 0 else None


def pactl(*args):
    return output("pactl", *args)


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


def recorders():
    return [p for p in RECORDERS if shutil.which(p) and (p != "wf-recorder" or shutil.which("ffmpeg"))]


def command(program, target, mixed, file):
    area = re.fullmatch(r"(-?\d+),(-?\d+) (\d+)x(\d+)", target)
    if program == "wf-recorder":
        # The usual video format wants even sizes. -D: without it a still picture never lets it end
        out = [program, "-D", "-m", "nut", "-f", file, "-F", "crop=trunc(iw/2)*2:trunc(ih/2)*2"]
        out += ["-g", target] if area else ["-o", target]
        return out + ([f"--audio={MIX}.monitor", "--audio-backend=pulse"] if mixed else [])
    if area:
        x, y, w, h = (int(v) for v in area.groups())
        where = ["-w", "region", "-region", f"{w}x{h}+{x}+{y}"]
    else:
        where = ["-w", target]
    return [program, *where, "-f", "60", *(["-a", f"device:{MIX}.monitor"] if mixed else []), "-o", str(file)]


def recording(program, target, mixed, file, log):
    """The recorder first, then who writes the file. Either way it can be opened after a power cut: gpu-screen-recorder
    sees to that itself, wf-recorder has no option for it: https://github.com/ammen99/wf-recorder/blob/v0.6.0/src/frame-writer.cpp#L692"""
    if program != "wf-recorder":
        return [subprocess.Popen(command(program, target, mixed, file), stdin=subprocess.DEVNULL, stdout=log, stderr=log)]
    out, into = os.pipe()
    try:
        writer = subprocess.Popen(["ffmpeg", "-nostdin", "-v", "error", "-f", "nut", "-i", "pipe:0", "-map", "0", "-c", "copy", "-movflags", "+hybrid_fragmented", "-frag_duration", "2000000", "-flush_packets", "1", str(file)],
                                  stdin=out, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return [subprocess.Popen(command(program, target, mixed, f"pipe:{into}"), stdin=subprocess.DEVNULL, stdout=log, stderr=log, pass_fds=(into,)), writer]
    finally:
        os.close(out)
        os.close(into)


def roomy(folder):
    try:
        return shutil.disk_usage(folder).free > hooks.ROOM_FOR_VIDEO
    except OSError:
        return False


def ended_for_room(child, folder):
    """Waits for its end, and ends it while there is still room to finish the file"""
    try:
        gone = os.pidfd_open(child.pid)
    except ProcessLookupError:
        return False
    try:
        while not select.select([gone], [], [], SECONDS_BETWEEN_LOOKS)[0]:
            if not roomy(folder):
                child.send_signal(signal.SIGINT)
                return True
        return False
    finally:
        os.close(gone)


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


def named(part, file, usual):
    """In its folder, else in the usual one, else it stays as it is: a recording is never lost"""
    for goal in dict.fromkeys((file, usual / file.name)):
        with contextlib.suppress(OSError):
            return moved(part, goal)
    return part


def join(parts, file, usual):
    """The pieces between the pauses as one video"""
    if len(parts) == 1:
        return [named(parts[0], file, usual)]
    listing = parts[0].with_suffix(".txt")
    work = parts[0].with_name(f".whole-{file.name}")
    drop(work)
    try:
        if shutil.disk_usage(work.parent).free < sum(p.stat().st_size for p in parts) + hooks.ROOM_FOR_VIDEO:
            raise OSError(errno.ENOSPC, FULL)
        listing.write_text("".join("file '" + str(p).replace("'", "'\\''") + "'\n" for p in parts))
        joined = subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-f", "concat", "-safe", "0", "-i", str(listing), "-c", "copy", str(work)], capture_output=True).returncode == 0 and filled(work)
        if joined:
            hooks.on_disk(work)
    except OSError:
        joined = False
    drop(listing)
    if joined:
        whole = named(work, file, usual)
        for p in parts:
            drop(p)
        return [whole]
    # Nothing is lost: the pieces stay, one file each
    drop(work)
    return [named(p, file, usual) for p in parts]


def start(folder, usual, target, sound, mic):
    lock = claim("muda-record.lock")
    if not lock or live():
        return
    there = recorders()
    if not there:
        note("The screen cannot be recorded", "It needs the program wf-recorder or gpu-screen-recorder")
        return
    folder = place(folder, usual)
    # The list in Caelestia's own panel knows its recordings by their name
    file = folder / time.strftime("Screen Recording %Y-%m-%d %H%M%S.mp4" if usual.name == "Screen recordings" else "recording_%Y%m%d_%H-%M-%S.mp4")
    child = None
    end = pause = discard = full = False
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

    log = RUN / "record.log"
    state = {"pid": os.getpid(), "startTicks": ticks(os.getpid()), "outputPath": str(file), "region": target if " " in target else "",
             "startedAt": int(time.time() * 1000), "pausedSince": 0, "pausedTotal": 0, "program": there[0], "screen": "" if " " in target else target}
    save(state)
    # Also silent at first, so that sound can be switched on later
    mixed = Mix.open(sound, mic)
    if (sound or mic) and not mixed:
        note("Recording without sound", "It needs the program pactl")
    state["startedAt"] = int(time.time() * 1000)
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
        if folder != usual and hooks.place(folder, usual, hooks.ROOM_FOR_VIDEO) == usual:
            folder = place(folder, usual)
            file = folder / file.name
            state["outputPath"] = str(file)
        full = not roomy(folder)
        if full:
            break
        part = folder / f".{len(parts)}-{file.name}"
        begun = time.monotonic()
        with open(log, "w") as out:
            child, *writer = recording(there[0], target, mixed, part, out)
        state["program"] = there[0]
        save(state)
        if end or pause:
            interrupt()
        full = ended_for_room(child, folder)
        for each in (child, *writer):
            each.wait()
        full = not end and not pause and (full or not roomy(folder))
        if not end and not pause and folder != usual and (full or hooks.place(folder, usual, hooks.ROOM_FOR_VIDEO) == usual):
            parts.append(part)
            continue
        if filled(part):
            parts.append(part)
            if not pause:
                break
        else:
            drop(part)
            if end or pause:
                continue
            # Did not even begin: the other one
            if time.monotonic() - begun > 3 or parts or len(there) == 1:
                break
            there = there[1:]
    STATE.unlink(missing_ok=True)
    if mixed:
        Mix.close()
    parts = [p for p in parts if filled(p)]
    if discard:
        for p in parts:
            drop(p)
        return
    if not parts:
        lines = log.read_text(errors="replace").strip().splitlines() if log.exists() else []
        if not end:
            note("The screen could not be recorded", FULL if full else lines[-1][:200] if lines else "")
        return
    done = [video for there in dict.fromkeys(p.parent for p in parts) for video in join([p for p in parts if p.parent == there], there / file.name, usual)]
    lock.close()
    if folder != usual and any(video.parent == usual for video in done):
        place(folder, usual)
    if full:
        saved(done[0], "The recording ended, the disk is almost full", f"{FULL}. Saved until then: {done[0].name}")
    else:
        saved(done[0])


def finish():
    if state := live():
        os.kill(state["pid"], signal.SIGINT)
    RUN.mkdir(parents=True, exist_ok=True)
    with open(RUN / "muda-record.lock", "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)


def readable(video):
    asked = ["ffprobe", "-v", "error", "-select_streams", "v:0", "-read_intervals", "%+#1", "-show_entries", "packet=size", "-of", "csv=p=0", str(video)]
    try:
        return bool(subprocess.run(asked, capture_output=True, timeout=60).stdout.strip())
    except (OSError, subprocess.TimeoutExpired):
        return False


def pieces_in(folder):
    """{ name of the recording: its pieces in order }"""
    found = {}
    with contextlib.suppress(OSError):
        for file in folder.iterdir():
            if (known := PIECE.fullmatch(file.name)) and filled(file):
                found.setdefault(known[2], []).append((int(known[1]), file))
    return {name: [file for _, file in sorted(pieces)] for name, pieces in found.items()}


def rescue(folders):
    alone = claim("muda-rescue.lock")
    recorder = claim("muda-record.lock")
    if not alone or not recorder:
        return
    left = [(folder, name, pieces) for folder in dict.fromkeys(folders) for name, pieces in pieces_in(folder).items()]
    recorder.close()
    done = []
    for folder, name, pieces in left:
        if whole := [p for p in pieces if readable(p)]:
            done += join(whole, folder / name, folder)
    alone.close()
    if done:
        subprocess.run(["gdbus", "wait", "--session", "--timeout", "60", "org.freedesktop.Notifications"], capture_output=True)
        saved(done[-1], "A recording that was cut off is saved", ", ".join(video.name for video in done[-3:]))


def picture(video):
    """A frame of the video for the notice"""
    out = RUN / "record.png"
    try:
        done = subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-i", str(video), "-frames:v", "1", "-vf", "scale=640:-2", str(out)], capture_output=True, timeout=20)
    except (OSError, subprocess.TimeoutExpired):
        return []
    return ["-h", f"string:image-path:{out}"] if done.returncode == 0 else []


def saved(video, title="Screen recording saved", text=""):
    answer = note(title, text or video.name, *picture(video), "--action=default=Open", "--action=copy=Copy", "--action=folder=Folder")
    if answer == "copy":
        subprocess.run(["wl-copy", "--type", "text/uri-list"], input=f"{video.absolute().as_uri()}\r\n".encode(), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    elif answer in ("default", "folder"):
        modules = os.environ.get("MUDA_MODULES_ROOT") or Path(__file__).resolve().parents[3] / "modules"
        subprocess.Popen([str(Path(modules) / "files/open"), *([] if answer == "default" else ["--select"]), str(video)], start_new_session=True)


def is_open(pid, file):
    try:
        return any(os.path.realpath(fd) == os.path.realpath(file) for fd in Path(f"/proc/{pid}/fd").iterdir())
    except OSError:
        return False


def brought(video, folder):
    """Into the chosen folder; it stays where it is while that one cannot be used"""
    if place(folder, video.parent) == video.parent:
        return video
    try:
        return moved(video, folder / video.name)
    except OSError:
        return video


def replay(folder, screen, seconds, sound, mic):
    RUN.mkdir(parents=True, exist_ok=True)
    if live(REPLAY):
        return
    folder.mkdir(parents=True, exist_ok=True)
    audio = "|".join((["default_output"] if sound else []) + (["default_input"] if mic else []))
    before = set(folder.iterdir())
    child = subprocess.Popen(["gpu-screen-recorder", "-w", screen, "-f", "60", "-c", "mp4", "-r", str(int(seconds)), *(["-a", audio] if audio else []), "-o", str(folder)],
                             stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True)
    for number in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
        signal.signal(number, lambda *_: child.send_signal(signal.SIGINT))
    save({"pid": child.pid, "startTicks": ticks(child.pid) or 0, "screen": screen, "usual": str(folder)}, REPLAY)
    last = ""
    begun = time.monotonic()

    def tell_new():
        for file in {f for f in folder.iterdir() if f.suffix == ".mp4" and f.name.startswith("Replay_")} - before:
            if is_open(child.pid, file):
                continue
            before.add(file)
            chosen = (live(REPLAY) or {}).get("folder")
            print(json.dumps({"saved": str(brought(file, Path(chosen)) if chosen else file)}), flush=True)

    try:
        # It says every second how many pictures it got
        for line in child.stderr:
            found = re.search(r"update fps: (\d+)", line)
            if found:
                print(json.dumps({"fps": int(found.group(1))}), flush=True)
            elif line.strip():
                last = line.strip()
            tell_new()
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
    return output("busctl", "--user", *args) or ""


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
        name = next(iter(recorders()), "")
        print(json.dumps({"recorder": name, "pause": bool(name and shutil.which("ffmpeg")), "replay": bool(shutil.which("gpu-screen-recorder")),
                          "sound": bool(shutil.which("pactl")), "obs": bool(shutil.which("obs")),
                          "text": bool(shutil.which("tesseract"))}))
    elif what == "start":
        start(Path(args[1]), Path(args[2]), args[3], *flags)
    elif what == "rescue":
        rescue([Path(folder) for folder in args[1:]])
    elif what == "finish":
        finish()
    elif what in ("stop", "pause", "discard") and state:
        os.kill(state["pid"], {"stop": signal.SIGINT, "pause": signal.SIGUSR2, "discard": signal.SIGUSR1}[what])
    elif what == "audio" and state:
        Mix.switch("mic" if args[1] == "mic" else "sound", args[2] == "on")
    elif what == "replay":
        replay(Path(args[1]), args[2], args[3], *flags)
    elif what == "replay-save" and (kept := live(REPLAY)):
        if roomy(kept["usual"]):
            save({**kept, "folder": args[1]}, REPLAY)
            os.kill(kept["pid"], signal.SIGUSR1)
        else:
            note("The last seconds are not saved", FULL)
    elif what == "replay-stop" and (kept := live(REPLAY)):
        os.kill(kept["pid"], signal.SIGINT)
    elif what == "portal-stop":
        portal_stop(int(args[1]))


main(sys.argv[1:])
