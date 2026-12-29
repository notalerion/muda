# SPDX-License-Identifier: GPL-3.0-or-later
"""What clean.py, backup.py and care.py share: the wishes, what happened, and the clock.

CONFIG  ~/.config/muda/care.json         what the user wants, format 1
STATE   ~/.local/state/muda/care/        what happened: clean.json, backup.json, test.json
RUNTIME $XDG_RUNTIME_DIR/muda-care/      progress of a running backup, previews
"""

import contextlib
import fcntl
import json
import os
import shutil
import subprocess
import tempfile
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
HOME = Path.home()
XDG = {name: Path(os.environ.get(f"XDG_{name}_HOME") or HOME / other) for name, other in (("CONFIG", ".config"), ("STATE", ".local/state"), ("DATA", ".local/share"))}
CONFIG = Path(os.environ.get("MUDA_USER_DIR") or XDG["CONFIG"] / "muda") / "care.json"
STATE = XDG["STATE"] / "muda" / "care"
RUNTIME = Path(os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}") / "muda-care"
UNITS = XDG["CONFIG"] / "systemd" / "user"
TIMER = "muda-care.timer"
START = {
    "format": 1,
    # Ages in days; 0 is never. The bin and downloads are the user's own things, so they start with never
    "clean": {"on": False, "every": "week", "thumbnails": 30, "caches": 60, "bin": 0, "downloads": 0},
    "backup": {"on": False, "every": "day", "keep": "years", "target": None, "folders": [str(HOME)], "skip": ["games", "machines", "code"], "patterns": []},
}


class Problem(Exception):
    """A word that the service translates, or the text of a program."""


def read(path, other):
    try:
        got = json.loads(Path(path).read_text())
        return got if isinstance(got, type(other)) else other
    except (OSError, ValueError):
        return other


def write(path, what, mode=0o600):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    handle, name = tempfile.mkstemp(dir=path.parent, prefix=f".{path.name}.")
    try:
        with os.fdopen(handle, "w") as file:
            json.dump(what, file, indent=1)
        os.chmod(name, mode)
        os.replace(name, path)
    except BaseException:
        with contextlib.suppress(OSError):
            os.unlink(name)
        raise


def wishes():
    got = read(CONFIG, {})
    return {"format": 1, **{part: {**START[part], **(got.get(part) if isinstance(got.get(part), dict) else {})} for part in ("clean", "backup")}}


def wish(part, **changes):
    """Changes some wishes, one program at a time, and sets the clock to them."""
    with lock("wishes", True):
        if CONFIG.exists():
            got = read(CONFIG, {})
            if not got:  # damaged: put aside, never written over
                CONFIG.rename(CONFIG.with_name(f"care.json.damaged.{int(time.time())}"))
            elif got.get("format", 1) > 1:
                raise Problem("newer")
        now = wishes()
        now[part].update(changes)
        write(CONFIG, now)
    clock()
    return now


@contextlib.contextmanager
def lock(name, wait=False):
    """Gives False when another one has it."""
    STATE.mkdir(parents=True, exist_ok=True)
    with open(STATE / f".{name}.lock", "w", encoding="ascii") as file:
        try:
            fcntl.flock(file, fcntl.LOCK_EX | (0 if wait else fcntl.LOCK_NB))
        except OSError:
            yield False
            return
        yield True


def systemctl(*args):
    if shutil.which("systemctl"):
        subprocess.run(["systemctl", "--user", *args], capture_output=True, check=False, timeout=30)


def clock(off=False):
    """One timer, each hour, only while something is planned. It works without the shell."""
    now = wishes()
    wanted = not off and (now["clean"]["on"] or now["backup"]["on"] and now["backup"]["target"])
    timer, service = UNITS / TIMER, UNITS / "muda-care.service"
    if not wanted:
        if timer.exists() or service.exists():
            systemctl("disable", "--now", TIMER)
            timer.unlink(missing_ok=True)
            service.unlink(missing_ok=True)
            systemctl("daemon-reload")
        return
    # An installed copy goes away with an update; `current` stays
    installed = XDG["DATA"] / "muda" / "current" / "modules" / "care"
    program = (installed if (installed / "care.py").exists() else HERE) / "care.py"
    texts = {
        timer: f"[Unit]\nDescription=Backup and cleaning of muda, when they are due\n\n[Timer]\nOnCalendar=hourly\nRandomizedDelaySec=5min\nPersistent=true\n\n[Install]\nWantedBy=timers.target\n",
        service: "[Unit]\nDescription=Backup and cleaning of muda\n"
                 f"ConditionPathExists={program}\n\n[Service]\nType=oneshot\nExecStart=/usr/bin/python3 -B \"{program}\" due\nNice=15\nIOSchedulingClass=idle\n",
    }
    if all(path.exists() and path.read_text() == text for path, text in texts.items()):
        return
    UNITS.mkdir(parents=True, exist_ok=True)
    for path, text in texts.items():
        path.write_text(text)
    systemctl("daemon-reload")
    systemctl("enable", "--now", TIMER)


def tell(title, text, icon):
    if shutil.which("notify-send"):
        subprocess.run(["notify-send", "-a", "Muda", "-i", icon, "--", title, text], capture_output=True, check=False, timeout=10)
