#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# New: looked at AppImageLauncher (a service of its own, changes files by itself), Gear Lever and AM (move the file); the pictures as plugins/muda-core/src/icons.rs reads them
"""A program one has downloaded: AppImages start after a yes, those of other systems say what they are.

    programs.py started FILE   starts it when the person said yes to exactly this content before, or opens the page of the Store
                               that a .flatpakref of Flathub means; else it ends with 1
    programs.py where ID       the file behind an entry of Start
    programs.py out ID         takes the entry out of Start; the file stays

Nothing of a file is run before the yes. Name and picture inside come from outside: one line of text, and a picture that is drawn anew.
"""
import contextlib
import fcntl
import hashlib
import json
import os
import platform
import re
import shutil
import subprocess
import sys
import tempfile
import unicodedata
from pathlib import Path
from urllib.parse import urlsplit

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import cage  # noqa: E402
import hooks  # noqa: E402

STATE = hooks.state_dir()
KEPT = hooks.Kept(STATE / "programs.json", private=True)
PICTURES = STATE / "programs"
CACHE = hooks.xdg("CACHE") / "muda" / "programs"
ENTRIES = hooks.xdg("DATA") / "applications"
OPENER = hooks.config_dir() / "filetools/open"
STORE = HERE.parent / "store/open"
MOST_ANSWERS = 500
LARGEST_PICTURE = 4 << 20
LARGEST_TEXT = 64 << 10
LONGEST_LIST = 16 << 20
PNG = b"\x89PNG\r\n\x1a\n"
MACHINES = {"x86_64": (62, 3), "aarch64": (183,)}
WINDOWS, PACKAGE, APPIMAGE, REFERENCE = "windows", "package", "appimage", "reference"
ENDINGS = {".exe": WINDOWS, ".msi": WINDOWS, ".deb": PACKAGE, ".rpm": PACKAGE, ".appimage": APPIMAGE, ".flatpakref": REFERENCE}
STARTS = {b"MZ": WINDOWS, b"!<arch>\ndebian": PACKAGE, b"\xed\xab\xee\xdb": PACKAGE}
FLATHUB = {"dl.flathub.org", "flathub.org"}
RUNS_WINDOWS = {"wine.desktop": "Wine", "com.usebottles.bottles.desktop": "Bottles"}
NOT_THE_NAME = {"setup", "install", "installer", "portable", "win", "windows", "win32", "win64", "x64", "x86", "amd64", "arm64", "i386", "noarch",
                "user", "current", "latest", "stable", "release", "linux", "full", "offline", "web"}
OF_OUR_WINDOW = ("QT_QUICK_CONTROLS_STYLE", "QML_IMPORT_PATH", "MUDA_ICON_FONT", "MUDA_TOOL", "MUDA_TOOL_FILES")


class Wrong(Exception):
    """Something the user should read"""


def plain(text, most=80):
    """One line without signs that nobody sees, such as those that turn the direction of the text"""
    return "".join(c for c in str(text) if unicodedata.category(c)[0] != "C").strip()[:most]


def place_of(file):
    return hashlib.sha256(os.fsencode(Path(file).resolve())).hexdigest()


def ident(file):
    return place_of(file)[:12]


def answer_for(content, file):
    """The yes counts for this content at this place: an AppImage takes FILE.home and FILE.config beside it as its folders"""
    return f"{content} {place_of(file)}"


def digest(file):
    with open(file, "rb") as data:
        return hashlib.file_digest(data, "sha256").hexdigest()


@contextlib.contextmanager
def changing():
    STATE.mkdir(parents=True, exist_ok=True)
    with open(STATE / "programs.lock", "a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        values = {"version": 1, "allowed": {}, "kept": {}, **KEPT.read()}
        yield values
        values["allowed"] = dict(list(values["allowed"].items())[-MOST_ANSWERS:])
        KEPT.write(values)


def kept():
    return KEPT.read().get("kept", {})


def word_of(name):
    """What to look for in the Store: "Firefox Setup 128.0.exe" is firefox"""
    stem = re.sub(r"(?i)(user|system)?(setup|installer)$", "", re.split(r"(?i)[-_. ]v?\d", Path(name).stem)[0])
    words = [w for w in re.split(r"[-_. ()\[\]+]+", stem) if w and w.lower() not in NOT_THE_NAME]
    return " ".join(words[:3]) or plain(Path(name).stem)


def reference(file):
    """(id, whether it is an app of Flathub) of a .flatpakref: https://docs.flatpak.org/en/latest/flatpak-command-reference.html#flatpakref"""
    with open(file, "rb") as data:
        says = keys_of(data.read(LARGEST_TEXT).decode("utf-8", "replace"), "Flatpak Ref")
    name = says.get("Name", "")
    if not re.fullmatch(r"[A-Za-z_][\w-]*(\.[\w-]+){2,}", name, re.ASCII) or len(name) > 255:
        return "", False
    try:
        host = urlsplit(says.get("Url", "")).hostname
    except ValueError:
        host = None
    return name, host in FLATHUB and says.get("IsRuntime", "false").lower() != "true"


def word_for(file):
    named = reference(file)[0] if Path(file).suffix.lower() == ".flatpakref" and os.path.isfile(file) else ""
    return named.rsplit(".", 1)[-1] or word_of(Path(file).name)


def kind_of(name, head):
    if head[8:10] == b"AI" and head[:4] == b"\x7fELF":
        return APPIMAGE
    return next((kind for start, kind in STARTS.items() if head.startswith(start)), ENDINGS.get(Path(name).suffix.lower(), ""))


def number(head, at, long):
    return int.from_bytes(head[at:at + long], "little")


def disk_at(head):
    """Where the files of an AppImage begin, behind the program that opens them"""
    wide = head[4] == 2
    return (number(head, 40, 8) if wide else number(head, 32, 4)) + number(head, 58 if wide else 46, 2) * number(head, 60 if wide else 48, 2)


def fault_of(file, head):
    """Why an AppImage cannot start, "" when nothing speaks against it"""
    if len(head) < 64 or head[:4] != b"\x7fELF" or head[8:10] != b"AI":
        return "This is not a whole program. Download it again."
    if number(head, 18, 2) not in MACHINES.get(platform.machine(), (number(head, 18, 2),)):
        return "This program is made for another kind of processor. Look for one for this computer on the same page."
    if head[10] == 2:
        with open(file, "rb") as data:
            data.seek(disk_at(head))
            disk = data.read(48)
        if os.path.getsize(file) < disk_at(head) + (number(disk, 40, 8) if disk[:4] == b"hsqs" else 1):
            return "The download did not come to its end. Download it again."
    return ""


def head_of(file):
    with open(file, "rb") as data:
        return data.read(64)


def desktop_file(name):
    folders = [hooks.xdg("DATA"), *map(Path, (os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":")),
               hooks.xdg("DATA") / "flatpak/exports/share", Path("/var/lib/flatpak/exports/share")]
    return next((f for f in (folder / "applications" / name for folder in folders) if f.is_file()), None)


def about(ask):
    file = ask["files"][0]
    said = {"ok": True, "name": plain(Path(file).name), "word": word_for(file), "kept": ident(file) in kept(), "fault": "", "with": [], "seen": ""}
    if not os.path.isfile(file):
        return {**said, "kind": "gone"}
    head = head_of(file)
    kind = kind_of(file, head)
    if kind == APPIMAGE:
        fault = fault_of(file, head)
        return {**said, "kind": kind, "fault": fault, "seen": "" if fault else digest(file)}
    if kind == WINDOWS:
        said["with"] = [{"id": name, "name": label} for name, label in RUNS_WINDOWS.items() if desktop_file(name)]
    return {**said, "kind": kind or PACKAGE, "archive": shutil.which("7z") is not None}


def folder_to_unpack(kind):
    """A new one of the user alone for each "start" or "look", and a lock on it that the program holds while it lives; those nobody holds go away"""
    CACHE.mkdir(mode=0o700, parents=True, exist_ok=True)
    for old in [*CACHE.glob("start-*"), *CACHE.glob("look-*")]:
        with contextlib.suppress(OSError), open(old / "lock") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            shutil.rmtree(old, ignore_errors=True)
    folder = tempfile.mkdtemp(prefix=f"{kind}-", dir=CACHE)
    lock = os.open(Path(folder) / "lock", os.O_CREAT | os.O_WRONLY, 0o600)
    fcntl.flock(lock, fcntl.LOCK_EX)
    return folder, lock


def unpacks_itself(file):
    """Older ones need libfuse2; without it they can unpack: https://docs.appimage.org/user-guide/troubleshooting/fuse.html"""
    if Path("/usr/lib/libfuse.so.2").exists():
        return False
    with open(file, "rb") as data:
        return b"libfuse.so.2" in data.read(1 << 20)


def environment():
    env = {name: value for name, value in os.environ.items() if name not in OF_OUR_WINDOW}
    with contextlib.suppress(ValueError, AttributeError):
        for name, value in json.loads(env.pop("MUDA_APP_ENV", "") or "{}").items():
            env.pop(name, None)
            if value is not None:
                env[name] = str(value)
    return env


def detached(command, env=None, held=()):
    return subprocess.Popen(command, env=env, cwd=Path.home(), pass_fds=held, start_new_session=True, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def run(file):
    if not os.access(file, os.X_OK):
        try:
            os.chmod(file, os.stat(file).st_mode & 0o777 | 0o100)
        except OSError:
            raise Wrong("It may not be started from this place. Copy it to a folder of yours first.") from None
    if not os.access(file, os.X_OK):
        raise Wrong("Nothing can be started from this drive. Copy it to a folder of yours first.")
    env, held = environment(), ()
    if unpacks_itself(file):
        folder, lock = folder_to_unpack("start")
        env |= {"APPIMAGE_EXTRACT_AND_RUN": "1", "TMPDIR": folder}
        held = (lock,)
    own_group = HERE.parents[1] / "shell/assets/run-app.sh"
    return detached([str(own_group), str(file)] if own_group.is_file() else [str(file)], env, held)


def start(ask):
    file, seen = Path(ask["files"][0]).resolve(), ask["seen"]
    if fault := fault_of(file, head_of(file)):
        raise Wrong(fault)
    if not seen or digest(file) != seen:
        raise Wrong("The file has changed since you opened it. Close this and open it again.")
    program = run(file)
    try:
        ended = program.wait(2)
    except subprocess.TimeoutExpired:
        ended = 0
    if ended:
        raise Wrong("It ended at once. It may need something that is not on this computer.")
    with changing() as values:
        values["allowed"][answer_for(seen, file)] = plain(file.name)
    return {"ok": True}


def started(file):
    file = Path(file).resolve()
    if not os.path.isfile(file):
        return False
    head = head_of(file)
    if kind_of(file, head) == REFERENCE:
        name, ours = reference(file)
        if ours:
            detached([str(STORE), name])
        return ours
    allowed = KEPT.read().get("allowed", {})
    if not allowed or kind_of(file, head) != APPIMAGE or fault_of(file, head) or answer_for(digest(file), file) not in allowed:
        return False
    run(file)
    return True


def open_with(ask):
    entry = desktop_file(ask["with"]) if ask["with"] in RUNS_WINDOWS else None
    if not entry:
        raise Wrong("This program is not here any more.")
    detached(["gio", "launch", str(entry), ask["files"][0]])
    return {"ok": True}


def store(ask):
    detached([str(STORE), f"search:{word_for(ask['files'][0])}"])
    return {"ok": True}


def inside(ask):
    detached([str(HERE / "open"), "archive", ask["files"][0]])
    return {"ok": True}


def entry(name, what):
    """The text of an entry. It names our number for the file, so no name from outside stands in a command"""
    value = lambda text: hooks.desktop_value(text).replace("\\", "\\\\")
    picture = PICTURES / f"{name}.png"
    lines = ["[Desktop Entry]", "Type=Application", f"Name={value(what['name'])}", f"Icon={value(picture) if picture.is_file() else 'application-x-executable'}",
             f'Exec="{OPENER}" kept {name}', "Terminal=false", *([f"StartupWMClass={value(what['class'])}"] if what["class"] else []), "Actions=out;",
             "", "[Desktop Action out]", "Name=Take out of Start", f'Exec="{OPENER}" out {name}']
    return "\n".join(lines) + "\n"


def entries():
    """{ path: text } of all programs that are kept"""
    return {ENTRIES / f"muda-program-{name}.desktop": entry(name, what) for name, what in kept().items() if re.fullmatch(r"[0-9a-f]{12}", name)}


def listed(disk):
    said = cage.said_of(disk, "7z", "l", "-ba", "-slt", "--", "/in", most=LONGEST_LIST).decode("utf-8", "replace")
    for block in said.split("\n\n"):
        fields = dict(line.split(" = ", 1) for line in block.splitlines() if " = " in line)
        if fields.get("Path") and fields["Path"][0] not in "@-" and fields.get("Size", "").isdigit() and not fields.get("Symbolic Link"):
            yield fields["Path"], int(fields["Size"])


def taken(disk, path, most):
    return cage.said_of(disk, "7z", "x", "-so", "-spd", "--", "/in", path, most=most)


def drawn_anew(picture, folder):
    vector = picture.lstrip(b"\xef\xbb\xbf \t\r\n").startswith(b"<") and b"<svg" in picture[:4000]
    if not vector and not picture.startswith(PNG):
        return b""
    source = Path(folder) / "picture"
    source.write_bytes(picture)
    drawn = cage.said_of(source, "vips", "thumbnail", "/in", ".png", "256", most=LARGEST_PICTURE)
    return drawn if drawn.startswith(PNG) else b""


def keys_of(text, section="Desktop Entry"):
    first = text.split(f"[{section}]", 1)[-1].split("\n[", 1)[0]
    return {key.strip(): value.strip() for key, mark, value in (line.partition("=") for line in first.splitlines()) if mark}


def best_picture(files, icon):
    def worth(path):
        stem, size = Path(path).stem.lower(), re.search(r"/(\d{2,4})x\d+/", path)
        return (stem == icon.lower(), "/icons/" in path, "/" not in path, min(int(size[1]), 512) if size else 256 if path.endswith(".svg") else 0)
    fitting = [path for path, size in files if path.lower().endswith((".png", ".svg")) and 200 <= size <= LARGEST_PICTURE]
    fitting = [path for path in fitting if any(worth(path)[:3])]
    return max(fitting, key=worth, default="")


def look_inside(file, picture):
    """Name and window of the program as it says itself; draws its picture. Reads only"""
    if not all(map(shutil.which, ("7z", "bwrap", "prlimit"))):
        return {}
    head = head_of(file)
    folder, lock = folder_to_unpack("look")
    try:
        disk = Path(folder) / "disk"
        with open(file, "rb") as data, open(disk, "wb") as out:
            data.seek(disk_at(head) if head[10] == 2 else 0)
            shutil.copyfileobj(data, out, 1 << 20)
        files = list(listed(disk))
        texts = sorted((path for path, size in files if re.fullmatch(r"([^/]+|usr/share/applications/[^/]+)\.desktop", path) and size <= LARGEST_TEXT), key=len)
        says = keys_of(taken(disk, texts[0], LARGEST_TEXT).decode("utf-8", "replace")) if texts else {}
        if path := best_picture(files, says.get("Icon", "")):
            if drawn := drawn_anew(taken(disk, path, LARGEST_PICTURE), folder):
                hooks.write(picture, drawn)
    finally:
        shutil.rmtree(folder, ignore_errors=True)
        os.close(lock)
    return says


def keep(ask):
    file = Path(ask["files"][0]).resolve()
    if fault := fault_of(file, head_of(file)):
        raise Wrong(fault)
    if any("\ud800" <= c <= "\udfff" for c in str(file)):
        raise Wrong("Its name has signs that cannot be read. Give it another name first.")
    name = ident(file)
    try:
        says = look_inside(file, PICTURES / f"{name}.png")
    except (OSError, subprocess.SubprocessError):
        says = {}
    window = says.get("StartupWMClass", "")
    what = {"path": str(file), "name": plain(says.get("Name", "")) or word_of(file.name),
            "class": window if re.fullmatch(r"[\w.+ -]{1,100}", window) else ""}
    with changing() as values:
        values["kept"][name] = what
    hooks.write(ENTRIES / f"muda-program-{name}.desktop", entry(name, what), executable=True)
    return {"ok": True}


def out(name):
    if not re.fullmatch(r"[0-9a-f]{12}", name):
        raise Wrong("There is no such program")
    (ENTRIES / f"muda-program-{name}.desktop").unlink(missing_ok=True)
    (PICTURES / f"{name}.png").unlink(missing_ok=True)
    with changing() as values:
        values["kept"].pop(name, None)
    return {"ok": True}


def drop(ask):
    return out(ident(ask["files"][0]))


ANSWERS = {"about": about, "start": start, "with": open_with, "store": store, "inside": inside, "keep": keep, "drop": drop}


def main():
    match sys.argv[1:]:
        case ["started", file]:
            try:
                sys.exit(0 if started(file) else 1)
            except (Wrong, OSError):
                sys.exit(1)
        case ["where", name]:
            print(kept().get(name, {}).get("path", ""))
        case ["out", name]:
            out(name)
        case _:
            sys.exit(__doc__)


if __name__ == "__main__":
    main()
