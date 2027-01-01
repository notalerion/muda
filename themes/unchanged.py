# SPDX-License-Identifier: GPL-3.0-or-later
"""Whether everything is still as the last `apply` left it: then the next one has nothing to do, as at most sign-ins.

Seen are the wish itself, what can be chosen from (folders of themes, fonts), what the user chose, and each file and
setting that apply.py wrote. The pointer is not: modules/pointer/pointers.py puts it on after the theme.

New: looked at make and at systemd's ConditionNeedsUpdate; both compare one time stamp, and here other programs write too.
"""

import hashlib
import json
import os
import subprocess

HOME = os.path.expanduser("~")
CONFIG = os.environ.get("XDG_CONFIG_HOME") or HOME + "/.config"
DATA = os.environ.get("XDG_DATA_HOME") or HOME + "/.local/share"
CACHE = os.environ.get("XDG_CACHE_HOME") or HOME + "/.cache"
STATE = os.environ.get("XDG_STATE_HOME") or HOME + "/.local/state"
MINE = STATE + "/muda"
STAMP = MINE + "/theme-unchanged"
HERE = os.path.dirname(os.path.realpath(__file__))
SHARED = ("/usr/share", "/usr/local/share")
CHOICE = [
    *(f"{root}/{kind}" for root in (DATA, *SHARED) for kind in ("themes", "icons", "color-schemes", "fonts")),
    f"{DATA}/muda/private/windows-icons", f"{DATA}/muda/private/windows-icons/icons", f"{HOME}/.fonts",
    f"{CONFIG}/Kvantum", *(f"{root}/Kvantum" for root in SHARED),
    *(f"/usr/{lib}/{qt}/plugins/styles" for lib in ("lib", "lib64") for qt in ("qt6", "qt")),
]
OVERRIDE = (os.environ.get("FLATPAK_USER_DIR") or DATA + "/flatpak") + "/overrides/global"
FONTS = [f"{CACHE}/fontconfig", "/var/cache/fontconfig"]
POINTER = ("cursor-theme", "cursor-size")


def content(path):
    try:
        with open(path, "rb") as file:
            return hashlib.sha256(file.read()).hexdigest()
    except OSError:
        return ""


def touched(path):
    try:
        stat = os.stat(path)
        return [stat.st_mtime_ns, stat.st_size]
    except OSError:
        return None


def names(folder):
    """Not its time: pointers.py tries something in a hidden folder there at each start without a network"""
    try:
        return sorted(name for name in os.listdir(folder) if not name.startswith("."))
    except OSError:
        return None


def load(path):
    try:
        with open(path, encoding="utf-8") as file:
            data = json.load(file)
        return data if isinstance(data, dict) else {}
    except (OSError, ValueError):
        return {}


def settings(schemas):
    lines = []
    for schema in schemas:
        try:
            told = subprocess.run(["gsettings", "list-recursively", schema], capture_output=True, text=True, timeout=3, check=False).stdout
        except (OSError, subprocess.SubprocessError):
            told = ""
        lines += [line for line in told.splitlines() if line.split(" ")[1:2] not in ([key] for key in POINTER)]
    return sorted(lines)


def now(wish):
    backup = load(MINE + "/theme-backup.json")
    resolved = load(MINE + "/theme-state.json").get("resolved") or {}
    sources = [resolved.get(key) for key in ("gtk_theme_dir", "kvantum_file", "kde_color_scheme_file")]
    boxed = load(MINE + "/flatpak-look.json").get("themes") or {}
    sources += [folder for source, *_ in boxed.values() for folder in (source, source + "/gtk-3.0", source + "/gtk-4.0")]
    written = [f"{CONFIG}/{name}" for bucket in ("ini", "json", "css") for name in backup.get(bucket) or {}]
    told = [
        wish, HERE,
        [names(path) for path in CHOICE],
        [touched(path) for path in (*FONTS, "/usr/bin/flatpak", *sorted(entry.path for folder in (HERE, HERE + "/profiles") for entry in os.scandir(folder) if entry.is_file()))],
        [touched(path) for path in sources if path],
        [content(path) for path in (*written, *(MINE + name for name in ("/theme-backup.json", "/theme-state.json", "/program-fonts.json", "/flatpak-look.json")), OVERRIDE, STATE + "/caelestia/scheme.json")],
        load(MINE + "/access.json").get("pointers"),
        settings(sorted({key.split(":")[0] for key in backup.get("gsettings") or {}})),
    ]
    return hashlib.sha256(json.dumps(told, sort_keys=True).encode()).hexdigest()


def is_so(wish):
    try:
        with open(STAMP, encoding="ascii") as file:
            return file.read() == now(wish)
    except (OSError, ValueError, TypeError, AttributeError):  # a damaged file is no reason to stand without a theme
        return False


def remember(wish):
    try:
        with open(STAMP + ".new", "w", encoding="ascii") as file:
            file.write(now(wish))
        os.replace(STAMP + ".new", STAMP)
    except (OSError, ValueError, TypeError, AttributeError):
        pass

