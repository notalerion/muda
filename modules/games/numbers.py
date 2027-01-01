#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# New: looked at MangoHud 0.8.4 (it draws and limits, this only writes its file), GOverlay and MangoJuice (they write the one file of the user)
"""The strip with numbers over a game, and its limit of frames. MangoHud does both; it reads its file again when it changes.

  numbers.py write              what is wanted as JSON on stdin; answers { ok, there, both, ids }
  numbers.py ids                { ok, run, ids }: the installed programs that have to be started by graphics/run
  numbers.py who PID            { ok, key }: which game a process belongs to, as its launcher names it: "steam:570"
  numbers.py watch              a line { fps } each second, -1 while no game says any
  numbers.py words ID CMD...    what graphics/run gives to env(1)

Nobody who never wanted a strip or a limit has any of it: no file, and each game starts as ever.
"""
import contextlib
import json
import os
import re
import secrets
import shlex
import shutil
import stat
import subprocess
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE.parent), str(HERE.parent / "graphics")]
import graphics  # noqa: E402
import hooks  # noqa: E402

OURS = hooks.xdg("STATE") / "muda" / "mangohud"
FRAMES = hooks.xdg("CACHE") / "muda" / "frames"
LARGEST_LOG = 2 << 20
# https://github.com/flightlessmango/MangoHud/blob/v0.8.4/src/logging.cpp
LOG_NAME = re.compile(r".*_\d{4}-\d\d-\d\d_\d\d-\d\d-\d\d(?P<summary>_summary)?\.csv", re.DOTALL)
SANDBOXES = Path.home() / ".var" / "app"
STATE = OURS / "state.json"
STYLES = HERE.parents[1] / "prototype" / "profiles" / "styles"
BOTH = Path("/usr/lib32/mangohud")
SHIM = "/usr/$LIB/mangohud/libMangoHud_shim.so"
# The list of its own start script /usr/bin/mangohud
NOT_PRELOADED = ("cs2.sh", "RiseOfTheTombRaider.sh")
KEYS_OF_ITS_OWN = ("toggle_hud", "toggle_hud_position", "toggle_preset", "toggle_fps_limit", "toggle_logging", "reload_cfg",
                   "upload_log", "upload_logs", "reset_fps_metrics")
SHOWN = {
    "frames": ("fps_only",),
    "parts": ("fps", "cpu_stats", "gpu_stats"),
    "all": ("fps", "frametime", "cpu_stats", "cpu_temp", "gpu_stats", "gpu_temp", "vram", "ram", "frame_timing"),
}
USUALLY_ON = ("cpu_stats", "gpu_stats", "frametime", "frame_timing")
INKS = ("gpu_color", "cpu_color", "vram_color", "ram_color", "engine_color", "frametime_color")
NAMED_BY_LAUNCHER = {"SteamAppId": "steam", "HEROIC_APP_NAME": "heroic", "GAME_NAME": "name", "MUDA_GAME": "muda"}
NO_GAME = {"", "0"}
MOST_PROGRAMS, DEEPEST = 200, 6


def hex_of(colour):
    found = re.fullmatch(r"#(?:[0-9a-fA-F]{2})?([0-9a-fA-F]{6})", str(colour))
    return found[1] if found else ""


def config(wish, font, frames, left_out):
    """The file of MangoHud: https://github.com/flightlessmango/MangoHud/blob/v0.8.4/data/MangoHud.conf"""
    look, show = wish.get("look") or {}, wish.get("show")
    shown = SHOWN.get(show, SHOWN["frames"])
    size = round(20 * hooks.clamp(look.get("scale"), 1, 4, 1.0))
    lines = ["legacy_layout=0", f"no_display={int(show not in SHOWN or wish.get('hidden') is True)}"]
    lines += [f"{name}=0" for name in USUALLY_ON if name not in shown] + [f"{name}=1" for name in shown]
    lines += [f"{name}=" for name in KEYS_OF_ITS_OWN]
    lines += [f"font_size={size}", "fps_text=FPS", "hide_fps_superscript=1", "text_outline=0", "background_alpha=0.75",
              f"round_corners={round(hooks.clamp(look.get('corner'), 0, 24, 0))}"]
    lines += [f"width={size * 3}"] if shown == SHOWN["frames"] else []
    colours = {"background_color": hex_of(look.get("back")), "text_color": hex_of(look.get("text")), **dict.fromkeys(INKS, hex_of(look.get("ink")))}
    lines += [f"{name}={value}" for name, value in colours.items() if value]
    lines += [f"font_file={font}"] if font else []
    lines += [f"fps_limit={round(hooks.clamp(wish.get('limit'), 0, 1000, 0))}"]
    # Its log is the only place where it tells the number; with an interval of its own it would go on in a thread that a new file ends badly
    lines += ["log_interval=0", "autostart_log=1", f"output_folder={frames}"] if wish.get("watched") is True else []
    lines += [f"blacklist={','.join(left_out)}"] if left_out else []
    return "\n".join(lines) + "\n"


def programs_in(folder):
    """What the processes of a game can be called: nobody else knows it before the game has run"""
    root = Path(folder)
    if not folder or not root.is_dir() or root in (Path("/"), Path.home()):
        return []
    found = set()
    for path, folders, files in os.walk(root):
        if len(Path(path).relative_to(root).parts) >= DEEPEST:
            folders.clear()
        for name in files:
            if name.lower().endswith(".exe") or os.access(os.path.join(path, name), os.X_OK) and not re.search(r"\.(so|dll|sh|py)\b", name):
                found.add(name)
        if len(found) >= MOST_PROGRAMS:
            break
    return sorted(name for name in found if not re.search(r"[,:+#=\n]", name))[:MOST_PROGRAMS]


def font_file(names):
    """MangoHud wants a file, a style may name a family"""
    for name in names if isinstance(names, list) else []:
        if "/" in str(name):
            if (STYLES / name).is_file():
                return STYLES / name
            continue
        said = hooks.asked(["fc-match", "-f", "%{family}\n%{file}", str(name)], 5)[1]
        family, _, file = said.partition("\n")
        if str(name) in family.split(",") and file.endswith((".ttf", ".otf")):
            return Path(file)
    return None


def sandboxes():
    """A shell on trial has folders of its own and leaves those of the person alone"""
    on_trial = hooks.xdg("STATE") != Path.home() / hooks.XDG["STATE"]
    return [] if on_trial or not SANDBOXES.is_dir() else sorted(os.listdir(SANDBOXES))


def config_place(app):
    return SANDBOXES, (app, "config", "muda-mangohud")


def frames_place(app):
    return SANDBOXES, (app, "cache", "muda-frames")


@contextlib.contextmanager
def opened(place, make=False):
    """The folder, for calls with dir_fd. The program of a sandbox can put a link there at any moment: none is followed below the base"""
    base, names = place
    if make:
        base.mkdir(parents=True, exist_ok=True)
    folder = os.open(base, os.O_RDONLY | os.O_DIRECTORY)
    try:
        for name in names:
            if make:
                with contextlib.suppress(FileExistsError):
                    os.mkdir(name, dir_fd=folder)
            deeper = os.open(name, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=folder)
            os.close(folder)
            folder = deeper
        yield folder
    finally:
        os.close(folder)


@contextlib.contextmanager
def opened_file(folder, name, how=os.O_RDONLY):
    file = os.open(name, how | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=folder)
    try:
        if not stat.S_ISREG(os.fstat(file).st_mode):
            raise OSError(f"{name} is no file")
        yield file
    finally:
        os.close(file)


def holds(folder, name, content):
    try:
        with opened_file(folder, name) as file:
            return os.fstat(file).st_size == len(content) and os.pread(file, len(content), 0) == content
    except OSError:
        return False


def lay(folder, name, content):
    if holds(folder, name, content):
        return
    fresh = f".{name}.{secrets.token_hex(8)}.tmp"
    try:
        with open(os.open(fresh, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o644, dir_fd=folder), "wb") as out:
            out.write(content)
            out.flush()
            os.fsync(out.fileno())
        os.replace(fresh, name, src_dir_fd=folder, dst_dir_fd=folder)
    except BaseException:
        with contextlib.suppress(OSError):
            os.unlink(fresh, dir_fd=folder)
        raise


def put(place, frames, wish, font, left_out):
    # A game of Steam has a /usr of its own and sees no font there: it lies beside the file
    beside = f"font{font.suffix}" if font else ""
    if wish.get("watched") is True:
        with opened(frames, make=True):
            pass
    says = config(wish, place[0].joinpath(*place[1], beside) if font else "", frames[0].joinpath(*frames[1]), left_out)
    with opened(place, make=True) as folder:
        if font:
            lay(folder, beside, font.read_bytes())
        lay(folder, "MangoHud.conf", says.encode())


def is_game(entry):
    return "Game" in entry.get("Categories", "").split(";")


def games_and_launchers(left_out):
    found = {}
    for folder in graphics.folders():
        for path in folder.glob("*.desktop"):
            says = graphics.main_part(graphics.text(path))
            try:
                command = shlex.split(says.get("Exec", ""))
            except ValueError:
                continue
            launcher = graphics.starts_games(command)
            found.setdefault(path.stem, launcher or is_game(says) and path.stem not in left_out)
    return sorted(app for app, wanted in found.items() if wanted)


def state():
    kept = hooks.read_json(STATE) or {}
    return {"on": kept.get("on") is True, "ids": kept.get("ids", []), "entries": kept.get("entries", [])}


def ids():
    now = state()
    return {"ok": True, "run": str(HERE.parent / "graphics" / "run"), "ids": games_and_launchers(now["entries"]) if now["on"] else []}


def refresh_entries():
    subprocess.run([sys.executable, "-I", str(HERE.parent / "apps" / "apply.py"), "refresh"], check=False, stdout=subprocess.DEVNULL, timeout=30)


def write():
    wish = json.loads(sys.stdin.read())
    there = shutil.which("mangohud") is not None
    before, was = ids()["ids"], state()
    on = wish.get("on") is True and there
    if not on and not was["on"]:
        return {"ok": True, "there": there, "both": BOTH.is_dir(), "ids": []}
    without = [game for game in wish.get("without", []) if isinstance(game, dict)]
    hooks.write_json(STATE, {"on": on, "ids": [game.get("id") for game in without], "entries": [game.get("entry") for game in without if game.get("entry")]})
    after = ids()["ids"]
    names = sorted({name for game in without for name in programs_in(game.get("folder"))})
    font = font_file((wish.get("look") or {}).get("fonts"))
    # Switched off it stays, hidden and without a limit: a game that loses its file shows the strip MangoHud comes with
    now = wish if on else {**wish, "show": "", "limit": 0, "watched": False}
    put((OURS, ()), (FRAMES, ()), now, font, names)
    for app in sandboxes():
        if app in (after or before):
            with contextlib.suppress(OSError):
                put(config_place(app), frames_place(app), now, font, names)
    if wish.get("watched") is not True:
        forget_frames()
    if after != before:
        refresh_entries()
    return {"ok": True, "there": there, "both": BOTH.is_dir(), "ids": after}


def who(pid):
    said = Path(f"/proc/{int(pid)}/environ").read_bytes().decode("utf-8", "replace").split("\0")
    env = dict(item.split("=", 1) for item in said if "=" in item)
    return {"ok": True, "key": next((f"{kind}:{env[name]}" for name, kind in NAMED_BY_LAUNCHER.items() if env.get(name, "") not in NO_GAME), "")}


def last_second(said):
    """Frames in the last second of a log: columns fps, frametime in ms, ..."""
    spent = frames = 0
    for row in reversed(said.decode("utf-8", "replace").splitlines()[1:]):
        try:
            took = float(row.split(",")[1])
        except (IndexError, ValueError):
            break
        if not 0.01 <= took <= 60_000:
            break
        spent += took
        frames += 1
        if spent >= 1000:
            break
    return round(1000 * frames / spent) if frames else -1


def frames_places():
    return [(FRAMES, ()), *map(frames_place, sandboxes())]


def logs_in(folder):
    return [found for found in map(LOG_NAME.fullmatch, os.listdir(folder)) if found]


def forget_frames():
    for place in frames_places():
        with contextlib.suppress(OSError), opened(place) as folder:
            for log in logs_in(folder):
                os.unlink(log[0], dir_fd=folder)


def newest_log():
    found = []
    for place in frames_places():
        with contextlib.suppress(OSError), opened(place) as folder:
            found += [(os.stat(log[0], dir_fd=folder, follow_symlinks=False).st_mtime, place, log[0]) for log in logs_in(folder) if not log["summary"]]
    return max(found, default=(0, None, ""))


def fps_now():
    """MangoHud only appends, so it goes on in a log that was emptied"""
    written, place, name = newest_log()
    if time.time() - written >= 2:
        return -1
    try:
        with opened(place) as folder, opened_file(folder, name, os.O_RDWR) as log:
            size = os.fstat(log).st_size
            fps = last_second(os.pread(log, 200_000, max(0, size - 200_000)))
            if size > LARGEST_LOG:
                os.ftruncate(log, 0)
            return fps
    except OSError:
        return -1


def watch():
    forget_frames()
    while True:
        time.sleep(1)
        print(json.dumps({"fps": fps_now()}), flush=True)


def words(app="", *command):
    """A launcher hands it on to all its games. Only MANGOHUD there, which is for Vulkan: preloaded into Steam it stops some games"""
    now = state()
    if not now["on"] or os.environ.get("MANGOHUD_CONFIG") or os.environ.get("MANGOHUD_CONFIGFILE"):
        return
    launcher = graphics.starts_games(command)
    if not (launcher or "MUDA_GAME" in os.environ or is_game(graphics.main_part(graphics.entry_of(app)))):
        return
    if not launcher and (os.environ.get("MUDA_GAME", "-") in now["ids"] or app in now["entries"]):
        return
    sandbox = next((word for word in command if "." in word and "/" not in word and (SANDBOXES / word).is_dir()), "")
    file = (SANDBOXES / sandbox / "config" / "muda-mangohud" if sandbox else OURS) / "MangoHud.conf"
    if not file.is_file() or re.search(r"\s", str(file)):
        return
    said = ["MANGOHUD=1", f"MANGOHUD_CONFIGFILE={file}"]
    before = os.environ.get("LD_PRELOAD", "")
    if not (launcher or sandbox or re.search(r"\s", before) or any(name in word for word in command for name in NOT_PRELOADED)):
        said.append("LD_PRELOAD=" + ":".join(filter(None, [before, SHIM])))
    print(*said)


def main(args):
    if args[:1] == ["words"]:
        words(*args[1:])
    elif args == ["watch"]:
        watch()
    else:
        hooks.serve({"write": write, "ids": ids, "who": who})


if __name__ == "__main__":
    main(sys.argv[1:])
