# SPDX-License-Identifier: GPL-3.0-or-later
# New: from modules/{files,apps,icons,terminal,shell-prompt,fetch}, where each had its own; nothing of the standard library
# keeps the mode of a file or a block in it
"""What the hooks of the modules do alike: folders, JSON, whole files, one marked block in a file of the user, the way in.

A hook takes it in with `sys.path.insert(0, str(Path(__file__).resolve().parent.parent))`. For a module of the user, which
does not lie beside this file, the engine names the folder in PYTHONPATH. The contract is docs/MODULES.md.
"""
from __future__ import annotations

import contextlib
import ctypes
import errno
import fcntl
import glob
import itertools
import json
import os
import re
import shutil
import stat
import subprocess
import sys
import tempfile
from collections import namedtuple
from datetime import datetime
from pathlib import Path, PurePosixPath

TYPE_CHECKING = False
if TYPE_CHECKING:
    from collections.abc import Callable, Iterable, Iterator
    from typing import Any

PROFILES = Path(__file__).resolve().parents[1] / "themes/profiles"
XDG = {"CONFIG": ".config", "DATA": ".local/share", "STATE": ".local/state", "CACHE": ".cache"}


def xdg(kind: str) -> Path:
    return Path(os.environ.get(f"XDG_{kind}_HOME", "").strip() or Path.home() / XDG[kind])


def user_folder(kind: str, usual: str) -> Path | None:
    """A folder of user-dirs.dirs; None when it is switched off, which there means the home folder itself."""
    home = os.path.abspath(Path.home())
    try:
        text = (xdg("CONFIG") / "user-dirs.dirs").read_text(encoding="utf-8", errors="replace")
    except OSError:
        text = ""
    line = re.search(rf'^\s*XDG_{kind}_DIR="([^"]+)"\s*$', text, re.M)
    path = re.sub(r"^\$HOME(?=/|$)", lambda _: home, line[1].strip() if line else f"$HOME/{usual}")
    if not path.startswith("/") or os.path.realpath(path) == os.path.realpath(home):
        return None
    return Path(os.path.abspath(path))


def config_dir(asked: dict[str, Any] | None = None) -> Path:
    return Path((asked or {}).get("configDir") or os.environ.get("MUDA_USER_DIR", "").strip() or xdg("CONFIG") / "muda")


def state_dir(asked: dict[str, Any] | None = None) -> Path:
    return Path((asked or {}).get("stateDir") or os.environ.get("MUDA_STATE_DIR", "").strip() or xdg("STATE") / "muda")


def asked_on_stdin() -> dict[str, Any]:
    raw = "" if sys.stdin.isatty() else sys.stdin.read().strip()
    try:
        asked = json.loads(raw or "{}")
    except ValueError as error:
        raise ValueError(f"invalid hook JSON on stdin: {error}") from None
    return asked if isinstance(asked, dict) else {}


def settings_of(asked: dict[str, Any]) -> dict[str, Any]:
    return asked["settings"] if isinstance(asked.get("settings"), dict) else {}


def is_safe_name(name: Any) -> bool:
    return isinstance(name, str) and re.fullmatch(r"[a-zA-Z0-9_-]+", name) is not None


def desktop_value(text: Any) -> str:
    """One line, so that a name can never bring keys of its own into a .desktop file"""
    return re.sub(r"[\x00-\x1f\x7f]", "", str(text or "")).strip()


def exec_word(path: str | Path) -> str:
    """A path as one word behind Exec=: https://specifications.freedesktop.org/desktop-entry-spec/latest/exec-variables.html"""
    return '"' + re.sub(r'(["`$\\])', r"\\\1", str(path)).replace("%", "%%") + '"'


def refuse_links(folder: Path, name: str) -> None:
    for part in Path(name).parts:
        folder = folder / part
        if folder.is_symlink():
            raise ValueError(f"{folder} is a symlink")


def owned(base: Path, *parts: str) -> Path:
    """Our folder in `base`; never through a link, never in a folder of the system"""
    if base.resolve() in (Path("/"), Path("/usr"), Path("/etc")):
        raise ValueError(f"refusing unsafe base directory: {base}")
    folder = base
    for part in parts:
        folder = folder / part
        if folder.is_symlink():
            raise ValueError(f"refusing to write through symlink: {folder}")
    return folder


def styles_of(asked: dict[str, Any]) -> list[str]:
    """The worn style, then the one it extends; empty for "default", which is no style. By hand a hook may hear only `profile`"""
    named = asked["styles"] if isinstance(asked.get("styles"), list) else [asked.get("profile"), asked.get("fallback")]
    return [name for name in dict.fromkeys(filter(is_safe_name, named)) if name != "default"]


def first_with(styles: Iterable[str], has: Callable[[str], Any]) -> str:
    """The first of `styles` that has what is asked for, "" where none has it"""
    return next(filter(has, styles), "")


def profile_says(styles: Iterable[str], part: str) -> dict[str, Any]:
    """What the profile file of the first style that says something about `part` has there; empty where none does"""
    def said(style: str) -> dict[str, Any]:
        found = (read_json(PROFILES / f"{style}.json") or {}).get(part)
        return found if isinstance(found, dict) else {}

    style = first_with(styles, said)
    return said(style) if style else {}


TERMINAL_COLOURS = Path(__file__).resolve().parent / "terminal" / "kitty" / "themes"


def terminal_colours(styles: Iterable[str], mode: str, folder: Path = TERMINAL_COLOURS) -> Path | None:
    """The kitty theme of the first style that has one: the only place where terminal colours are written down"""
    style = first_with(styles, lambda name: (folder / f"{name}.conf").is_file())
    light = folder / f"{style}-light.conf"
    if mode == "light" and light.is_file():
        return light
    return folder / f"{style}.conf" if style else None


def installed_font(names: Iterable[str], usual: str) -> str:
    for name in names:
        with contextlib.suppress(OSError, subprocess.SubprocessError):
            if subprocess.run(["fc-list", f":family={name}", "family"], capture_output=True, text=True, timeout=5).stdout.strip():
                return name
    return usual


def ticks(pid: int | str) -> int | None:
    """When the process started; None if it is gone"""
    try:
        fields = Path(f"/proc/{pid}/stat").read_text(errors="replace").rpartition(")")[2].split()
    except OSError:
        return None
    return None if fields[0] == "Z" else int(fields[19])


def catches(pid: int | str, number: int) -> bool:
    try:
        caught = re.search(r"^SigCgt:\s*(\w+)", Path(f"/proc/{pid}/status").read_text(errors="replace"), re.MULTILINE)
    except OSError:
        return False
    return caught is not None and bool(int(caught[1], 16) >> (number - 1) & 1)


def signal_open(names: tuple[str, ...], number: int) -> None:
    """To the programs of this session that read their config again on it; one that still starts does not catch it and would end"""
    def session(env: Any) -> list[str]:
        return [env.get("XDG_RUNTIME_DIR", ""), env.get("WAYLAND_DISPLAY", ""), env.get("XDG_CONFIG_HOME") or f"{env.get('HOME', '')}/.config"]

    for entry in Path("/proc").glob("[0-9]*"):
        try:
            if entry.stat().st_uid != os.getuid() or (entry / "comm").read_text(errors="replace").strip() not in names:
                continue
            said = (entry / "environ").read_bytes().decode("utf-8", "surrogateescape").split("\0")
            theirs = session(dict(item.split("=", 1) for item in said if "=" in item))
            if all(not own or own == other for own, other in zip(session(os.environ), theirs)) and catches(entry.name, number):
                os.kill(int(entry.name), number)
        except OSError:
            continue


def clamp(value: Any, lowest: float, highest: float, usual: Any) -> Any:
    if isinstance(value, bool):
        return usual
    try:
        return max(lowest, min(highest, type(usual)(value)))
    except (TypeError, ValueError, OverflowError):
        return usual


def asked(argv: Iterable[str], within: float = 3) -> tuple[int, str]:
    """How a program ended and what it said; 127 and nothing where it is missing or too slow"""
    try:
        done = subprocess.run(argv, stdin=subprocess.DEVNULL, capture_output=True, text=True, errors="replace", timeout=within, check=False)
        return done.returncode, done.stdout
    except (OSError, subprocess.SubprocessError):
        return 127, ""


def ran(*argv: str, within: float | None = 8) -> tuple[int, str, str]:
    """Status, answer and complaint in English, as somebody reads them by their words; 127 when the program is not there"""
    try:
        done = subprocess.run(argv, stdin=subprocess.DEVNULL, capture_output=True, text=True, errors="replace", timeout=within,
                              env={**os.environ, "LC_ALL": "C.UTF-8", "LANGUAGE": ""})
        return done.returncode, done.stdout.strip(), done.stderr.strip()
    except FileNotFoundError:
        return 127, "", f"{argv[0]} is not installed"
    except (OSError, subprocess.TimeoutExpired) as error:
        return 1, "", str(error)


def bus(verb: str, *words: str, options: Iterable[str] = ("--system",), within: int = 20) -> Any:
    """The values of an answer on D-Bus, None for an empty one; an OSError in the words of the service"""
    done = subprocess.run(["busctl", "--json=short", f"--timeout={within}", *options, verb, *words], stdin=subprocess.DEVNULL,
                          capture_output=True, text=True, timeout=within + 5)
    if done.returncode:
        raise OSError(done.stderr.strip().removeprefix("Call failed: ") or "missing")
    return json.loads(done.stdout)["data"] if done.stdout.strip() else None


def text_scale(ask: Callable[[list[str]], tuple[int, str]] = asked) -> float:
    """"Text size" in the settings. GTK programs and browsers take it themselves, Qt programs need larger fonts"""
    code, said = ask(["gsettings", "get", "org.gnome.desktop.interface", "text-scaling-factor"])
    return clamp(said.strip(), 0.5, 3.0, 1.0) if code == 0 else 1.0


def larger(size: float, scale: float) -> int:
    return int(size * scale + 0.5)


def read_json(path: Path) -> dict[str, Any] | None:
    try:
        found = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    return found if isinstance(found, dict) else None


def read(path: Path) -> str:
    """A file of the user, byte for byte: `write` gives back line ends and letters that are not UTF-8 as they were"""
    try:
        return path.read_bytes().decode("utf-8", "surrogateescape")
    except FileNotFoundError:
        return ""


def ensure_dir(folder: Path) -> None:
    try:
        folder.mkdir(parents=True, exist_ok=True)
    except FileExistsError:
        if folder.is_symlink():
            Path(os.path.realpath(folder)).mkdir(parents=True, exist_ok=True)
        else:
            raise


def write(path: Path, content: str | bytes, *, executable: bool = False, private: bool = False) -> None:
    """Whole or not at all, with the mode the file had; `private` is for the user alone. Takes the place of a link; for the file behind it give path.resolve()"""
    data = content if isinstance(content, bytes) else content.encode("utf-8", "surrogateescape")
    ensure_dir(path.parent)
    ours = path.is_file() and not path.is_symlink()
    had = stat.S_IMODE(path.stat().st_mode) if ours else 0o644
    mode = 0o600 if private else had | 0o111 if executable else had
    if ours and mode == had and path.read_bytes() == data:
        os.utime(path)
        return
    handle, fresh = tempfile.mkstemp(prefix=f".{path.name}.", suffix=".tmp", dir=path.parent)
    try:
        with os.fdopen(handle, "wb") as out:
            out.write(data)
            out.flush()
            os.fsync(out.fileno())
        os.chmod(fresh, mode)
        os.replace(fresh, path)
    except BaseException:
        with contextlib.suppress(OSError):
            os.unlink(fresh)
        raise


TARS = (".tar", ".tar.gz", ".tgz", ".tar.bz2", ".tbz2", ".tar.xz", ".txz", ".tar.zst", ".tzst", ".tar.lz4", ".tar.lzma")


def ending(name: str) -> str:
    """The ending with its dot; .tar.gz counts as one"""
    low = name.lower()
    tar = next((t for t in TARS if low.endswith(t) and len(low) > len(t)), "")
    return name[-len(tar):] if tar else os.path.splitext(name)[1]


def move(old: str | Path, new: str | Path) -> None:
    """Renames, but never over something that is there"""
    taken = FileExistsError(errno.EEXIST, "A file or folder with that name already exists", str(new))
    libc = ctypes.CDLL(None, use_errno=True)
    if libc.renameat2(-100, os.fsencode(old), -100, os.fsencode(new), 1) == 0:  # AT_FDCWD, RENAME_NOREPLACE
        return
    code = ctypes.get_errno()
    if code == errno.EEXIST:
        raise taken
    if code not in (errno.EINVAL, errno.ENOSYS):  # a file system that cannot promise it (some network ones)
        raise OSError(code, os.strerror(code), str(new))
    if os.path.lexists(new):
        raise taken
    os.rename(old, new)


def first_free(path: Path, make: Callable[[Path], Any], *, copy: bool = False, folder: bool = False) -> Path:
    """make(name) under the first name nobody has: "name", "name (2)", for a copy "name - Copy", "name - Copy (2)".
    `make` refuses a taken name with FileExistsError, so what is there is never written over, also with two at once"""
    end = "" if folder else ending(path.name)
    stem = path.name.removesuffix(end)
    word = " - Copy" if copy else ""
    for mark in itertools.chain(dict.fromkeys(("", word)), (f"{word} ({n})" for n in range(2, 10000))):
        free = path.with_name(f"{stem}{mark}{end}")
        if not os.path.lexists(free):
            with contextlib.suppress(FileExistsError):
                make(free)
                return free
    raise FileExistsError(errno.EEXIST, "No free name", str(path))


def reserve(path: Path) -> Path:
    """An empty file of that name, or the next free one"""
    ensure_dir(path.parent)
    return first_free(path, lambda free: free.open("xb").close())


def on_disk(path: Path) -> None:
    """Comes back when what is in the file no longer lies only in memory"""
    with path.open("rb") as file:
        os.fsync(file.fileno())


ROOM_FOR_VIDEO = 200 << 20


def place(folder: Path, usual: Path, room: int) -> Path:
    """The chosen folder, or the usual one while the chosen one is gone, full or closed to us.
    Only the usual one is made: under a stick that was pulled out a new folder would fill the disk below"""
    if folder != usual:
        with contextlib.suppress(OSError), tempfile.TemporaryFile(dir=folder):
            if shutil.disk_usage(folder).free > room:
                return folder
    usual.mkdir(parents=True, exist_ok=True)
    return usual


def to_bin(*paths: str | Path, within: float | None = None) -> None:
    """Into the bin of its disk; nothing is deleted. The error says why it stays"""
    code, _, why = ran("gio", "trash", "--", *map(str, paths), within=within)
    if code and re.search("across filesystem boundaries|on system internal mounts|find or create trash directory", why):
        raise OSError("This disk has no bin, so it stays where it is")
    if code:
        raise OSError(re.sub(r"^gio: \S+: ", "", why)[-300:] or "It could not be moved to the bin")


def write_json(path: Path, content: dict[str, Any]) -> None:
    write(path, json.dumps(content, indent=2, sort_keys=True, ensure_ascii=False) + "\n")


class Newer(OSError):
    """The file is from a newer Muda and stays as it is"""


class Kept(namedtuple("Kept", ("path", "version", "kind", "private"), defaults=(1, dict, False))):
    """One file of choices as JSON, with the promise of shell/utils/Kept.qml: written whole, the last good one beside it in good/.
    That one counts for a file that is damaged or from a newer Muda; a damaged one is copied before it is written over"""

    @property
    def good(self) -> Path:
        return self.path.parent / "good" / (f"{self.path.stem}.{self.version}{self.path.suffix}" if self.version > 1 else self.path.name)

    def parsed(self, path: Path) -> Any:
        try:
            found = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            return None
        return found if isinstance(found, self.kind) else None

    def is_newer(self, found: Any) -> bool:
        named = [found.get(key) for key in ("version", "format")] if isinstance(found, dict) else []
        return any(isinstance(each, int) and each > self.version for each in named)

    def read(self) -> Any:
        """Empty where there is no file"""
        found = self.parsed(self.path)
        if found is not None and not self.is_newer(found):
            return found
        return (self.parsed(self.good) if self.path.exists() else None) or self.kind()

    def write(self, values: Any) -> None:
        found = self.parsed(self.path)
        if self.is_newer(found):
            raise Newer(errno.EPERM, "It is from a newer Muda", str(self.path))
        if found is None and self.path.exists():
            shutil.copy2(self.path, self.path.with_name(f"{self.path.name}.damaged-{datetime.now():%Y%m%d-%H%M%S}"))
        text = json.dumps(values, indent=2, ensure_ascii=False) + "\n"
        write(self.path, text, private=self.private)
        write(self.good, text, private=self.private)

    def forget(self) -> None:
        """The file, the last good one and the copies of damaged ones"""
        for path in (self.good, *self.path.parent.glob(f"{glob.escape(self.path.name)}.damaged-*"), self.path):
            path.unlink(missing_ok=True)


def link(target: str, path: Path) -> None:
    ensure_dir(path.parent)
    fresh = path.with_name(f".{path.name}.{os.getpid()}.tmp")
    fresh.unlink(missing_ok=True)
    fresh.symlink_to(target)
    try:
        fresh.replace(path)
    except OSError:
        fresh.unlink()
        raise


@contextlib.contextmanager
def locked(path: Path) -> Iterator[None]:
    ensure_dir(path.parent)
    with open(path, "a") as handle:
        fcntl.flock(handle, fcntl.LOCK_EX)
        yield


def take_away(folder: Path, names: Iterable[Any]) -> None:
    """Only the named files, never one outside the folder; then the folders that are empty"""
    root = folder.resolve()
    parents = {folder}
    for name in names:
        if not isinstance(name, str) or not name or name.startswith("/") or ".." in PurePosixPath(name).parts:
            continue
        path = folder / name
        if not path.parent.resolve().is_relative_to(root):
            continue
        with contextlib.suppress(OSError):
            path.unlink(missing_ok=True)
        parents.update(folder / above for above in PurePosixPath(name).parents)
    for parent in sorted(parents, key=lambda p: len(p.parts), reverse=True):
        with contextlib.suppress(OSError):
            parent.rmdir()


class Block(namedtuple("Block", ("module", "starts"))):
    """Three lines in a file of the user: our mark, one line, our mark. `starts` is how that line may begin"""

    def text(self, user_file: Path, line: str | None) -> str:
        """The file with `line` in the block, or without the block, before anything is written: marks that are not as we wrote them are a ValueError"""
        begin = f"# >>> muda {self.module} module (managed; undo removes this block) >>>"
        end = f"# <<< muda {self.module} module <<<"
        block = f"{begin}\n{line}\n{end}\n" if line else ""
        text = read(user_file)
        lines = text.splitlines(keepends=True)
        begins = [i for i, each in enumerate(lines) if each.rstrip("\r\n") == begin]
        ends = [i for i, each in enumerate(lines) if each.rstrip("\r\n") == end]
        if not begins and not ends:
            return text + ("\n" if block and text and not text.endswith("\n") else "") + block
        if len(begins) != 1 or len(ends) != 1:
            why = "malformed or duplicated muda managed block markers"
        elif ends[0] != begins[0] + 2:
            why = "managed block markers do not enclose a single managed line"
        elif not lines[begins[0] + 1].startswith(self.starts):
            why = "unexpected line inside muda managed block"
        else:
            return "".join(lines[: begins[0]]) + block + "".join(lines[ends[0] + 1 :])
        raise ValueError(f"refusing to modify {user_file}: {why}")

    def put(self, user_file: Path, text: str, before: dict[str, Any], copy: Path) -> dict[str, Any]:
        """Writes `text`, after a copy of a file that was there. Gives what `take` needs, for the state of the module"""
        existed = bool(before["existedBefore"]) if "existedBefore" in before else user_file.exists() or user_file.is_symlink()
        kept = str(before.get("backupPath") or "")
        if existed and not kept and user_file.is_file():
            copy.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(user_file, copy)
            kept = str(copy)
        write(user_file.resolve(), text)
        return {"existedBefore": existed, "backupPath": kept}

    def take(self, user_file: Path, state: dict[str, Any]) -> None:
        if user_file.is_file():
            text = self.text(user_file, None)
            copy = Path(state.get("backupPath") or "/nonexistent")
            if text == read(copy) + "\n":
                text = text[:-1]
            if not state.get("existedBefore", True) and not user_file.is_symlink() and not text.strip():
                user_file.unlink()
            elif text != read(user_file):
                write(user_file.resolve(), text)

    @staticmethod
    def forget_copy(state: dict[str, Any]) -> None:
        if state.get("backupPath"):
            copy = Path(state["backupPath"])
            with contextlib.suppress(OSError):
                copy.unlink(missing_ok=True)
                copy.parent.rmdir()


def run(name: str, **actions: Callable[[dict[str, Any]], None]) -> None:
    """`hook.py ACTION`, what is asked as JSON on stdin; an error is one line, the engine shows it"""
    action = actions.get(sys.argv[1]) if len(sys.argv) > 1 else None
    if action is None:
        print(f"usage: hook.py {'|'.join(actions)}", file=sys.stderr)
        raise SystemExit(2)
    try:
        action(asked_on_stdin())
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
        raise SystemExit(f"{name}: {error}") from None


def say(answer: dict[str, Any]) -> None:
    print(json.dumps(answer), flush=True)


def serve(actions: dict[str, Callable[..., dict[str, Any] | None]], *faults: type[Exception]) -> None:
    """`helper.py ACTION WORDS`, asked by HelperProcess of the shell: one line of JSON with `ok`, and `error` where it failed; `faults` are errors of its own"""
    name, words = (sys.argv[1] if len(sys.argv) > 1 else ""), sys.argv[2:]
    try:
        if name not in actions:
            raise ValueError(f"Unknown command: {name}")
        say({"ok": True, **(actions[name](*words) or {})})
    except (OSError, ValueError, KeyError, TypeError, IndexError, AttributeError, subprocess.SubprocessError, *faults) as error:
        say({"ok": False, "error": str(error)})
