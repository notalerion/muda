#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""What changes the files on the desktop: new, rename, bin, undo, copy, move, links, archives, open. Asked by files.qml,
one command each time, answers with one line of JSON.

Security invariants (audited by @review-):
- What lies on the desktop is read by plugins/muda-core/src/desk.rs, which writes nothing.
- `XDG_DESKTOP_DIR="$HOME"` or `"$HOME/"` disables the desktop folder (shows
  Recycle Bin only; never exposes `$HOME` as a desktop).
- Never permanently deletes user files. Emptying the wastebasket is the job of plugins/muda-core/src/bins.rs, with the
  token of the question the user answered. `trash` only moves to freedesktop Trash (`gio trash`, with a Trash Spec 1.0
  fallback into XDG_DATA_HOME/Trash).
- `undo` takes back what this helper itself wrote down (last 20 actions). Each file must still be the one we left (inode, kind, size, time of change), a
  taken name is never overwritten, and what we created goes to the wastebasket.
- Never overwrites existing files on create, rename, or paste: `move` and `first_free` of modules/hooks.py.
- Compressing, new files and shortcuts only create under a free name; moving cut files
  uses rename, or copy plus wastebasket when they are on another disk.
- Every file mutation validates that the target is a direct child of the
  resolved Desktop directory (no `/`, NUL, `.`, `..`, or symlink traversal).
- Only reads regular files (`S_ISREG` + `O_NONBLOCK|O_NOFOLLOW`) when parsing
  `.desktop` files; `paste` only copies regular files, directories, and symlinks
  (rejecting FIFOs, sockets, and device nodes such as `/dev/zero`).
- Never invokes a shell (`shell=False`, argv lists only); launches `.desktop`
  shortcuts only via `gio launch` / `kioclient exec` and ONLY when executable,
  otherwise returns `needsTrust: true` with the raw `Exec=` preview.
- A copied picture or text becomes a file only when it came whole and nothing marks it as a password; looked at again
  after reading, for a copy that changed meanwhile.
- What is dragged out of a program is data: a picture counts only by how its bytes begin, an address only as http or https,
  a name only after `_clean_name`. Nothing is fetched from the net.
- The only file of its own is the list for `undo`, in our state folder.
"""

from __future__ import annotations

import datetime
import errno
import hashlib
import json
import mimetypes
import os
import re
import select
import shutil
import signal
import socket
import stat
import subprocess
import sys
import tarfile
import tempfile
import time
import unicodedata
import urllib.parse
import zipfile
from pathlib import Path
from typing import Any, BinaryIO, NamedTuple

ROOT = Path(os.path.realpath(__file__)).parents[3]
MODULES = Path(os.environ.get("MUDA_MODULES_ROOT") or ROOT / "modules")
sys.path.insert(0, str(MODULES))
import appentry  # noqa: E402
import hooks  # noqa: E402
from notice import Notice  # noqa: E402

MAX_DESKTOP_FILE_BYTES = 65536
FORBIDDEN_CONTROL = re.compile(r"[\x00-\x08\x0b-\x1f\x7f\x85\u2028\u2029\u202a-\u202e\u2066-\u2069]")
MOST_COPIED = 64 << 20
COPIED_WITHIN = 20


class Picture(NamedTuple):
    ending: str
    begins: tuple[bytes, ...]
    ends: bytes = b""


PICTURES_BEST_FIRST = {
    "image/png": Picture(".png", (b"\x89PNG\r\n\x1a\n",), b"IEND\xaeB`\x82"),
    "image/jpeg": Picture(".jpg", (b"\xff\xd8\xff",)),
    "image/webp": Picture(".webp", (b"RIFF",)),
    "image/gif": Picture(".gif", (b"GIF8",)),
    "image/tiff": Picture(".tiff", (b"II*\x00", b"MM\x00*")),
    "image/bmp": Picture(".bmp", (b"BM",)),
}
DRAGGED_PICTURES = (
    *PICTURES_BEST_FIRST.values(),
    Picture(".avif", tuple(bytes((0, 0, 0, size)) + b"ftypavif" for size in range(0x14, 0x40, 4))),
)
PICTURE_ENDING = re.compile(r"\.(png|jpe?g|webp|gif|avif|bmp|tiff?|svg)$", re.IGNORECASE)
LONGEST_ADDRESS = 8000
LONGEST_NAME = 120
WORDS_BEST_FIRST = ("text/plain;charset=utf-8", "UTF8_STRING", "text/plain")
ARCHIVE_TMP, COPY_TMP = ".muda-archive-", ".muda-copy-"
WEB_ADDRESS = re.compile(r"https?://[^\s\x00-\x1f\x7f\"<>\\\\]+")
MIME = re.compile(r"[A-Za-z0-9][A-Za-z0-9.+_-]*/[A-Za-z0-9][A-Za-z0-9.+_-]*")
APP_ID = re.compile(r"[A-Za-z0-9_][A-Za-z0-9_.+-]*\.desktop")
WEB_TYPES = ("x-scheme-handler/http", "x-scheme-handler/https")
ASKERS = {"muda-open-or-ask.desktop", "muda-open-link.desktop"}
LINK = re.compile(r"([a-z][a-z0-9+.-]{0,30}):[\x21-\x7e]{1,8000}")
IN_ADDRESS = "%:/?#[]@!$&'()*+,;=-._~"
WEBMAIL = Path(__file__).resolve().parents[2] / "assets/webmail.json"
IN_ITS_OWN_GROUP = Path(__file__).resolve().parents[2] / "assets/run-app.sh"
QUIET = {"stdin": subprocess.DEVNULL, "stdout": subprocess.DEVNULL, "stderr": subprocess.DEVNULL}
ASKED = {**QUIET, "stdout": subprocess.PIPE}


def resolve_desktop_dir() -> Path | None:
    own = os.environ.get("MUDA_DESKTOP_DIR", "").strip()
    return Path(os.path.abspath(own)) if own else hooks.user_folder("DESKTOP", "Desktop")


def _desktop() -> Path:
    """The real folder of the desktop, made when it is missing."""
    folder = resolve_desktop_dir()
    if folder is None:
        raise ValueError("Desktop folder is disabled")
    folder.mkdir(parents=True, exist_ok=True)
    return Path(os.path.realpath(folder))


def resolve_trash_dir() -> Path:
    return hooks.xdg("DATA") / "Trash"


def validate_name(name: str, *, allow_backslash: bool = True) -> str:
    """Validate a single POSIX filename component (no `/`, NUL, `.`, or `..`)."""
    if not isinstance(name, str):
        raise ValueError("Name must be text")
    cleaned = name.strip()
    if not cleaned:
        raise ValueError("Name cannot be empty")
    if "\x00" in cleaned or "/" in cleaned:
        raise ValueError("Name cannot contain path separators")
    if not allow_backslash and "\\" in cleaned:
        raise ValueError("Name cannot contain backslashes")
    if cleaned in (".", ".."):
        raise ValueError("Invalid name")
    return cleaned


def validate_desktop_child(desktop_dir: Path | None, target_str: str) -> Path:
    """Ensure target_str resolves to a direct child of desktop_dir."""
    if desktop_dir is None:
        raise ValueError("Desktop folder is disabled")
    if not target_str or "\x00" in target_str:
        raise ValueError("Invalid path")
    if not desktop_dir.is_dir():
        raise ValueError("Desktop folder does not exist")
    desktop_real = os.path.realpath(str(desktop_dir))
    candidate = os.path.abspath(target_str)
    parent = os.path.dirname(candidate)
    base = os.path.basename(candidate)
    validate_name(base, allow_backslash=True)
    if os.path.realpath(parent) != desktop_real:
        raise ValueError("This works only with what lies on the desktop itself")
    return Path(desktop_real) / base


def _existing_children(paths: tuple[str, ...]) -> list[Path]:
    desktop_dir = resolve_desktop_dir()
    found = [validate_desktop_child(desktop_dir, p) for p in paths]
    found = [p for p in found if os.path.lexists(p)]
    if not found:
        raise ValueError("Item does not exist")
    return found


def _made(path: Path) -> dict[str, str]:
    return {"id": path.name, "path": str(path), "name": path.name}


UNDO_LIMIT = 20
# What this run did, to be written down for undo: steps that take it back, in their order.
#   ["rename", from, to, id]   ["restore", file in the wastebasket, to, id]   ["trash", path, "", id]
DONE: dict[str, Any] = {"op": "New", "steps": []}


def _file_id(path: str | Path) -> list[int]:
    st = os.lstat(path)
    return [st.st_ino, stat.S_IFMT(st.st_mode), st.st_size, st.st_mtime_ns]


def _did(verb: str, path: str | Path, to: str | Path = "") -> None:
    DONE["steps"].append([verb, str(path), str(to), _file_id(path)])


def _created(path: Path) -> dict[str, str]:
    _did("trash", path)
    return _made(path)


def _undo_file() -> Path:
    state = os.environ.get("MUDA_DESKTOP_STATE_FILE", "").strip()
    return (Path(os.path.abspath(state)).parent if state else hooks.xdg("STATE") / "muda") / "desktop-undo.json"


def _change_undo(change: Any) -> Any:
    """Read, change and write the list of actions; the lock is for a paste running beside."""
    path = _undo_file()
    path.parent.mkdir(parents=True, exist_ok=True)
    with hooks.locked(path.with_suffix(".lock")):
        try:
            log = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            log = []
        log = [a for a in log if isinstance(a, dict) and a.get("steps")] if isinstance(log, list) else []
        res = change(log)
        hooks.write(path, json.dumps(log[-UNDO_LIMIT:]), private=True)
    return res


def cmd_undo() -> dict[str, Any]:
    action = _change_undo(lambda log: log.pop() if log else None)
    if not action:
        return {"ok": False, "error": "Nothing to undo"}
    desktop_dir = resolve_desktop_dir()
    # Look at all files first, so that it is done whole or not at all
    for verb, path, to, was in action["steps"]:
        name = os.path.basename(to or path)
        if verb != "restore":
            folder = os.path.dirname(path)
            if desktop_dir and os.path.realpath(folder) != os.path.realpath(desktop_dir):
                _drop_folder(folder)  # was dropped on a folder that lies on the desktop
            else:
                validate_desktop_child(desktop_dir, path)
        if not os.path.lexists(path) or _file_id(path) != was:
            return {"ok": False, "error": f"Cannot undo: {name} has changed since"}
        if verb != "trash":
            if os.path.lexists(to):
                return {"ok": False, "error": f"Cannot undo: there is already a file named {name}"}
            if not os.path.isdir(os.path.dirname(to)):
                return {"ok": False, "error": f"Cannot undo: the folder of {name} is gone"}
    renamed = []
    for verb, path, to, _ in action["steps"]:
        if verb == "trash":
            _move_to_trash(Path(path))
            continue
        try:
            hooks.move(path, to)
        except OSError as exc:
            if exc.errno != errno.EXDEV:
                raise
            _copy(path, Path(to))
            continue
        if verb == "rename":
            renamed.append({"oldId": os.path.basename(path), "id": os.path.basename(to)})
        else:
            # The note of the wastebasket about a file that is no longer in it
            info = Path(path).parent.parent / "info" / (os.path.basename(path) + ".trashinfo")
            info.unlink(missing_ok=True)
    return {"ok": True, "renamed": renamed}


def _write_new(name: str, data: bytes, folder: Path | None = None) -> dict[str, Any]:
    goal = (folder or _desktop()) / validate_name(name, allow_backslash=False)
    part = goal.with_name(f"{COPY_TMP}{os.getpid()}")
    try:
        with open(part, "xb") as f:
            f.write(data)
        hooks.on_disk(part)
        return {"ok": True, **_created(hooks.first_free(goal, lambda free: hooks.move(part, free)))}
    finally:
        part.unlink(missing_ok=True)


def cmd_new_folder() -> dict[str, Any]:
    return {"ok": True, **_created(hooks.first_free(_desktop() / "New folder", os.mkdir, folder=True))}


def cmd_new_text() -> dict[str, Any]:
    return _write_new("New Text Document.txt", b"")


def cmd_new_zip() -> dict[str, Any]:
    return _write_new("New Compressed (zipped) Folder.zip", b"PK\x05\x06" + bytes(18))


def cmd_new_template(name: str) -> dict[str, Any]:
    folder = hooks.user_folder("TEMPLATES", "Templates")
    if folder is None or validate_name(name).startswith("."):
        return {"ok": False, "error": "Template does not exist"}
    fd = os.open(folder / name, os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW)
    with os.fdopen(fd, "rb") as f:
        if not stat.S_ISREG(os.fstat(fd).st_mode):
            return {"ok": False, "error": "Template is not a regular file"}
        data = f.read()
    return _write_new(name, data)


def _link(source: Path, folder: Path) -> dict[str, str]:
    """Shortcut to a file or folder: a link beside the other icons."""
    # The ending stays last, else the link would open as another kind of file
    end = "" if source.is_dir() else hooks.ending(source.name)
    name = f"{source.name.removesuffix(end)} - Shortcut{end}"
    return _created(hooks.first_free(folder / name, lambda free: os.symlink(source, free), folder=not end))


def _clean_name(text: str) -> str:
    """A name from outside as part of a file name; "" when nothing of it is left."""
    seen = "".join(" " if ch in '/\\:*?"<>|' or unicodedata.category(ch)[0] in "CZ" else ch for ch in text)
    short = " ".join(seen.split()).lstrip(". ").encode()[:LONGEST_NAME].decode(errors="ignore")
    return short.rstrip(". ")


def _new_web_link(address: str, title: str = "", folder: Path | None = None) -> dict[str, Any]:
    host = re.sub(r"[^A-Za-z0-9.-]", "", urllib.parse.urlparse(address).hostname or "")
    name = _clean_name(title) or host or "Web page"
    data = f"[Desktop Entry]\nType=Link\nName={name}\nURL={address}\nIcon=text-html\n"
    return _write_new(f"{name}.desktop", data.encode(), folder)


def cmd_new_shortcut(target: str) -> dict[str, Any]:
    target = target.strip().strip('"').strip()
    if WEB_ADDRESS.fullmatch(target):
        return _new_web_link(target)
    path = urllib.parse.unquote(target[7:]) if target.startswith("file:///") else os.path.expanduser(target)
    if "\x00" in path or not path.startswith("/") or not os.path.exists(path):
        return {"ok": False, "error": "The file or web address cannot be found"}
    return {"ok": True, **_link(Path(os.path.normpath(path)), _desktop())}


def cmd_link(*paths: str) -> dict[str, Any]:
    return {"ok": True, "created": [_link(p, _desktop()) for p in _existing_children(paths)]}


def cmd_paste_links() -> dict[str, Any]:
    sources = [p for p in _clipboard_files() or [] if os.path.exists(p)]
    if not sources:
        return {"ok": False, "error": "Clipboard has no files to paste"}
    return {"ok": True, "created": [_link(Path(p), _desktop()) for p in sources]}


def cmd_rename(old: str, name: str) -> dict[str, Any]:
    src = validate_desktop_child(resolve_desktop_dir(), old)
    if not os.path.lexists(src):
        return {"ok": False, "error": "Source item does not exist"}
    dst = src.parent / validate_name(name)
    if dst != src:
        try:
            hooks.move(src, dst)
        except FileExistsError as exc:
            return {"ok": False, "error": exc.strerror}
        DONE["op"] = "Rename"
        _did("rename", dst, src)
    return {"ok": True, "oldId": src.name, **_made(dst)}


def _trash_by_hand(item: Path) -> Path:
    """As https://specifications.freedesktop.org/trash-spec/1.0/ says: the note first, which also takes the name."""
    files, notes = (resolve_trash_dir() / part for part in ("files", "info"))
    files.mkdir(parents=True, exist_ok=True)
    notes.mkdir(parents=True, exist_ok=True)

    def lay(free: Path) -> None:
        note = notes / f"{free.name}.trashinfo"
        note.touch(0o600, exist_ok=False)
        when = datetime.datetime.now().strftime("%Y-%m-%dT%H:%M:%S")
        note.write_text(f"[Trash Info]\nPath={urllib.parse.quote(os.fsencode(item), safe='/')}\nDeletionDate={when}\n", encoding="utf-8")
        shutil.move(item, free)

    return hooks.first_free(files / item.name, lay, folder=item.is_dir())


def _find_in_trash(folder: Path, was: list[int]) -> Path | None:
    """Where the file went: into the wastebasket at home or into the one of its disk."""
    top = Path(os.path.realpath(folder))
    while not os.path.ismount(top) and top != top.parent:
        top = top.parent
    uid = os.getuid()
    for trash in (resolve_trash_dir(), top / f".Trash-{uid}", top / ".Trash" / str(uid)):
        try:
            with os.scandir(trash / "files") as it:
                for e in it:
                    if e.inode() == was[0] and _file_id(e.path) == was:
                        return Path(e.path)
        except OSError:
            continue
    return None


def _move_to_trash(item: Path) -> Path | None:
    """Returns where it lies now, if that can be found."""
    was = _file_id(item)
    try:
        hooks.to_bin(item, within=10)
        if not os.path.lexists(item):
            return _find_in_trash(item.parent, was)
    except (OSError, subprocess.SubprocessError):
        pass
    return _trash_by_hand(item)


def cmd_trash(*paths: str) -> dict[str, Any]:
    """Move desktop items to Trash. NEVER deletes permanently."""
    DONE["op"] = "Delete"
    trashed = []
    for item in _existing_children(paths):
        gone = _move_to_trash(item)
        if gone:
            _did("restore", gone, item)
        trashed.append(item.name)
    return {"ok": True, "trashed": trashed}


def _parse_uri_list(text: str) -> list[str]:
    paths: list[str] = []
    for raw_line in text.splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or line in ("copy", "cut"):
            continue
        if line.startswith("file://"):
            parsed = urllib.parse.urlparse(line)
            if parsed.netloc not in ("", "localhost"):
                continue
            local = urllib.parse.unquote(parsed.path)
            if local.startswith("/"):
                paths.append(local)
    return paths


def _clipboard(*what: str) -> bytes | None:
    """What wl-paste says; None when it cannot be asked or has nothing of this kind."""
    if not os.environ.get("WAYLAND_DISPLAY"):
        return None
    try:
        proc = subprocess.run(["wl-paste", *what], **ASKED, timeout=0.5, check=False)
    except (OSError, subprocess.SubprocessError):
        return None
    return proc.stdout if proc.returncode == 0 else None


def _clipboard_kinds() -> list[str] | None:
    kinds = _clipboard("--list-types")
    return None if kinds is None else kinds.decode(errors="replace").splitlines()


def _clipboard_files() -> list[str] | None:
    """Files that were copied. None: no clipboard here. It counts also when it holds no files but, say, a text."""
    kinds = _clipboard_kinds()
    if kinds is None:
        return None
    kind = next((k for k in ("text/uri-list", "x-special/gnome-copied-files") if k in kinds), "")
    return _parse_uri_list((_clipboard("--no-newline", "--type", kind) or b"").decode(errors="surrogateescape")) if kind else []


def _clipboard_is_cut() -> bool:
    """Files were cut: the mark of KDE or of GNOME file managers."""
    marks = (("application/x-kde-cutselection", b"1"), ("x-special/gnome-copied-files", b"cut\n"))
    return any((_clipboard("--no-newline", "--type", kind) or b"").startswith(start) for kind, start in marks)


def _is_secret(kinds: list[str]) -> bool:
    """The marks of password managers, the same as in modules/shared-input/clip.py"""
    return any("passwordmanager" in k.lower() or k.lower().split(";")[0] == "sensitive" for k in kinds)


def _content_kind(kinds: list[str], files: list[str]) -> str:
    """The picture, else the words; "" when there is neither or it is a password. The words beside copied files are only their paths."""
    usable = (*PICTURES_BEST_FIRST, *(() if files else WORDS_BEST_FIRST))
    return "" if _is_secret(kinds) else next((k for k in usable if k in kinds), "")


def _end_with_children(proc: subprocess.Popen[bytes]) -> None:
    if proc.poll() is None:
        os.killpg(proc.pid, signal.SIGKILL)


def _read_copied(kind: str) -> bytes:
    """Whole, or an error."""
    whole = bytearray()
    until = time.monotonic() + COPIED_WITHIN
    with subprocess.Popen(["wl-paste", "--no-newline", "--type", kind], **ASKED, start_new_session=True) as proc:
        assert proc.stdout is not None
        try:
            while select.select([proc.stdout], [], [], max(0, until - time.monotonic()))[0]:
                piece = os.read(proc.stdout.fileno(), 1 << 20)
                if not piece:
                    break
                whole += piece
                if len(whole) > MOST_COPIED:
                    raise ValueError(f"What was copied is larger than {MOST_COPIED >> 20} MB")
            else:
                raise ValueError("The program it was copied from does not answer")
            if proc.wait(timeout=2):
                raise ValueError("What was copied cannot be read")
        finally:
            _end_with_children(proc)
    return bytes(whole)


def _paste_content(kinds: list[str], files: list[str]) -> dict[str, Any]:
    if _is_secret(kinds):
        return {"ok": False, "error": "This copy is marked as a password and is not written into a file"}
    kind = _content_kind(kinds, files)
    if not kind:
        return {"ok": False, "error": "There is nothing to paste here"}
    data = _read_copied(kind)
    if set(_clipboard_kinds() or []) != set(kinds):
        return {"ok": False, "error": "The clipboard has changed, paste again"}
    if not data.strip():
        return {"ok": False, "error": "There is nothing to paste here"}
    picture = PICTURES_BEST_FIRST.get(kind)
    if picture and not (data.startswith(picture.begins) and picture.ends in data[-64:]):
        return {"ok": False, "error": "The copied picture did not come whole"}
    today = datetime.date.today().isoformat()
    return _write_new(f"Picture {today}{picture.ending}" if picture else f"Text {today}.txt", data)


def _set_clipboard(kind: str, data: bytes) -> bool:
    if not os.environ.get("WAYLAND_DISPLAY"):
        return False
    try:
        return subprocess.run(["wl-copy", "--type", kind], input=data, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                              timeout=2, check=False).returncode == 0
    except (OSError, subprocess.SubprocessError):
        return False


def _offer_files(mode: str, paths: list[str]) -> bool:
    """Put files on the clipboard with tools/clipboard-files, which stays to serve them."""
    if not os.environ.get("WAYLAND_DISPLAY"):
        return False
    try:
        proc = subprocess.Popen(
            [sys.executable, str(ROOT / "tools" / "clipboard-files"), mode, *paths],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
        assert proc.stdout is not None
        ready, _, _ = select.select([proc.stdout], [], [], 2)
        return bool(ready) and proc.stdout.readline().strip() == b"ok"
    except OSError:
        return False


def cmd_check_clipboard() -> dict[str, Any]:
    found = _clipboard_files()
    valid = [p for p in found or [] if _is_pasteable_path(p)]
    return {"ok": True, "available": found is not None, "hasFiles": bool(valid),
            "hasContent": bool(found is not None and _content_kind(_clipboard_kinds() or [], found)), "cut": valid if valid and _clipboard_is_cut() else []}


def _uri(path: str) -> str:
    return "file://" + urllib.parse.quote(path, safe="/")


def cmd_copy_clipboard(*paths: str) -> dict[str, Any]:
    found = [str(p) for p in _existing_children(paths)]
    done = _offer_files("copy", found) or _set_clipboard("text/uri-list", "".join(f"{_uri(p)}\r\n" for p in found).encode())
    return {"ok": True, "paths": found, "systemClipboard": done}


def cmd_cut_clipboard(*paths: str) -> dict[str, Any]:
    found = [str(p) for p in _existing_children(paths)]
    if not _offer_files("cut", found):
        return {"ok": False, "error": "Could not cut: no clipboard for files"}
    return {"ok": True, "paths": found}


def cmd_copy_path(*paths: str) -> dict[str, Any]:
    text = "\n".join(f'"{p}"' for p in _existing_children(paths))
    if not _set_clipboard("text/plain;charset=utf-8", text.encode(errors="surrogateescape")):
        return {"ok": False, "error": "The clipboard cannot be reached"}
    return {"ok": True}


def _is_pasteable_path(path_str: str) -> bool:
    """Only regular files, directories, and symlinks may be pasted (never FIFOs/devices)."""
    if not path_str or "\x00" in path_str:
        return False
    try:
        st = os.lstat(path_str)
    except OSError:
        return False
    return stat.S_ISREG(st.st_mode) or stat.S_ISDIR(st.st_mode) or stat.S_ISLNK(st.st_mode)


def _special(directory: str, names: list[str]) -> set[str]:
    return {n for n in names if not _is_pasteable_path(os.path.join(directory, n))}


def _trusted_no_more(copied: str, name: str) -> None:
    """The right to run is our mark for a launcher the user said yes to; one from another disk was never asked about here."""
    inside = ((os.path.join(at, n), n) for at, _, names in os.walk(copied) for n in names) if os.path.isdir(copied) else [(copied, name)]
    for path, called in inside:
        mode = os.lstat(path).st_mode
        if called.lower().endswith(".desktop") and stat.S_ISREG(mode) and mode & 0o111:
            os.chmod(path, stat.S_IMODE(mode) & ~0o111)


def _copy(src: str, dst: Path) -> None:
    """Whole or not at all: it gets its name when it is complete."""
    if os.path.islink(src):
        return os.symlink(os.readlink(src), dst)
    is_dir = os.path.isdir(src)
    if is_dir:
        part = tempfile.mkdtemp(prefix=COPY_TMP, dir=dst.parent)
    else:
        fd, part = tempfile.mkstemp(prefix=COPY_TMP, dir=dst.parent)
        os.close(fd)
    try:
        if is_dir:
            shutil.copytree(src, part, symlinks=True, ignore=_special, dirs_exist_ok=True)
        else:
            shutil.copy2(src, part)
        if os.stat(src).st_dev != os.stat(dst.parent).st_dev:
            _trusted_no_more(part, os.path.basename(src))
        hooks.move(part, dst)
    finally:
        if is_dir:
            shutil.rmtree(part, ignore_errors=True)
        elif os.path.lexists(part):
            os.unlink(part)


def _bring(sources: list[str], cut: list[str], folder: Path) -> dict[str, Any]:
    """Files into a real folder, the desktop or one on it: those in `cut` move, the others are copied."""
    DONE["op"] = "Move" if cut else "Copy"
    created: list[dict[str, str]] = []
    there = [p for p in sources if "\x00" not in p and os.path.lexists(p) and os.path.basename(p) not in ("", ".", "..")]
    plain = [p for p in there if _is_pasteable_path(p)]
    for src in plain:
        goal = folder / os.path.basename(src)
        moves = src in cut
        if moves and os.path.realpath(os.path.dirname(src)) == str(folder):
            created.append(_made(goal))
            continue
        is_dir = os.path.isdir(src) and not os.path.islink(src)
        if is_dir and f"{folder}/".startswith(os.path.realpath(src) + os.sep):
            continue  # a folder does not go into itself
        if moves:
            try:
                dst = hooks.first_free(goal, lambda free: hooks.move(src, free), folder=is_dir)
                _did("rename", dst, src)
                created.append(_made(dst))
                continue
            except OSError as exc:
                if exc.errno != errno.EXDEV:
                    raise
        dst = hooks.first_free(goal, lambda free: _copy(src, free), copy=not moves, folder=is_dir)
        created.append(_made(dst))
        if moves:
            # From another disk: the original goes to the wastebasket, never away for good
            gone = _move_to_trash(Path(src))
            if gone:
                _did("restore", gone, src)
        _did("trash", dst)
    if created:
        return {"ok": True, "created": created}
    if sources and not there:
        return {"ok": False, "error": "The file is not there any more"}
    return {"ok": False, "error": "No readable regular files found to paste" if len(plain) == len(there)
            else "Cannot paste special files (pipes, sockets, or devices)"}


def cmd_paste(*fallback: str) -> dict[str, Any]:
    """The clipboard counts; `fallback`, the files copied last here, only where there is none.
    Without files in it a copied picture or text becomes a file."""
    folder = _desktop()
    found = _clipboard_files()
    sources = [os.path.abspath(p) for p in fallback if p] if found is None else found
    if not any(_is_pasteable_path(p) for p in sources):
        kinds = _clipboard_kinds() or []
        if not sources or _content_kind(kinds, sources):
            return _paste_content(kinds, sources)
    cut = found is not None and _clipboard_is_cut()
    res = _bring(sources, sources if cut else [], folder)
    if res["ok"] and cut and _clipboard_files() == found:
        subprocess.run(["wl-copy", "--clear"], stdin=subprocess.DEVNULL, timeout=2, check=False)
    return res


def _drop_folder(path: str) -> Path:
    """A real folder lying directly on the desktop."""
    folder = validate_desktop_child(resolve_desktop_dir(), path)
    if folder.is_symlink() or not folder.is_dir():
        raise ValueError("Not a folder of the desktop")
    return folder


def cmd_drop(action: str, folder: str, *sources: str) -> dict[str, Any]:
    """Files dropped on the desktop, or on a folder there (else empty). Never overwrites.

    action: move, copy, link, or auto: move on the same disk, else copy, as Windows does.
    """
    if action not in ("move", "copy", "link", "auto"):
        return {"ok": False, "error": "Unknown action"}
    target = _drop_folder(folder) if folder else _desktop()
    paths = [os.path.normpath(p) for s in sources for p in (_parse_uri_list(s) if s.startswith("file:") else [s])]
    paths = [p for p in paths if p.startswith("/") and "\x00" not in p and os.path.lexists(p)]
    if action == "link":
        made = [_link(Path(p), target) for p in paths]
        return {"ok": True, "created": made} if made else {"ok": False, "error": "No files to link to"}
    disk = os.stat(target).st_dev
    return _bring(paths, [p for p in paths if action == "move" or action == "auto" and os.lstat(p).st_dev == disk], target)


def _handed_over(path: str) -> bytes:
    if not path:
        return b""
    try:
        return Path(path).read_bytes()
    except OSError:
        return b""
    finally:
        Path(path).unlink(missing_ok=True)


def cmd_drop_content(folder: str, picture: str) -> dict[str, Any]:
    """What was dragged out of a program and is no file. `picture`: the file with its bytes, or empty. The rest comes as
    JSON on stdin: kinds, name, url, title, text."""
    data = _handed_over(picture)
    said = json.load(sys.stdin)
    if _is_secret(said["kinds"]):
        return {"ok": False, "error": "This is marked as a password and is not written into a file"}
    target = _drop_folder(folder) if folder else _desktop()
    today = datetime.date.today().isoformat()
    url = said["url"]
    drawn = next((p for p in DRAGGED_PICTURES if data.startswith(p.begins) and p.ends in data[-64:]), None)
    if drawn:
        name = _clean_name(PICTURE_ENDING.sub("", said["name"].strip())) or f"Picture {today}"
        made = _write_new(f"{name}{drawn.ending}", data, target)
    elif len(url) <= LONGEST_ADDRESS and WEB_ADDRESS.fullmatch(url) and not FORBIDDEN_CONTROL.search(url):
        made = _new_web_link(url, said["title"], target)
    elif said["text"].strip():
        words = said["text"].encode(errors="replace")
        if len(words) > MOST_COPIED:
            raise ValueError(f"What was dragged is larger than {MOST_COPIED >> 20} MB")
        made = _write_new(f"Text {today}.txt", words, target)
    else:
        return {"ok": False, "error": "The program did not hand over what was dragged"}
    return {"ok": True, "created": [made]}


def _regular_files(item: Path) -> list[Path]:
    """The item and everything in it; links to folders, pipes and devices are left out.

    So are unfinished archives: a link to a folder above the desktop would pack its own without end."""
    if not item.is_dir():
        return [item] if item.is_file() else []
    out = [item]
    for folder, dirs, files in os.walk(item):
        dirs[:] = [d for d in dirs if not os.path.islink(os.path.join(folder, d))]
        out += [Path(folder, n) for n in dirs]
        out += [Path(folder, n) for n in files
                if not n.startswith((ARCHIVE_TMP, COPY_TMP)) and os.path.isfile(os.path.join(folder, n))]
    return out


def cmd_compress(kind: str, *paths: str) -> dict[str, Any]:
    if kind not in ("zip", "tar"):
        return {"ok": False, "error": "Unknown archive type"}
    items = _existing_children(paths)
    first = items[0]
    base = first.name if first.is_dir() else first.name.removesuffix(hooks.ending(first.name)) or first.name
    names = [(f, str(f.relative_to(first.parent))) for item in items for f in _regular_files(item)]
    fd, tmp = tempfile.mkstemp(prefix=ARCHIVE_TMP, dir=first.parent)
    try:
        os.fchmod(fd, 0o644)
        with os.fdopen(fd, "wb") as raw:
            if kind == "zip":
                with zipfile.ZipFile(raw, "w", zipfile.ZIP_DEFLATED, strict_timestamps=False) as z:
                    for file, name in names:
                        z.write(file, name)
            else:
                with tarfile.open(fileobj=raw, mode="w") as t:
                    for file, name in names:
                        t.add(file, name, recursive=False)
        return {"ok": True, **_created(hooks.first_free(first.parent / f"{base}.{kind}", lambda free: hooks.move(tmp, free)))}
    finally:
        # Only our own unfinished archive; after the rename the name is gone
        if os.path.lexists(tmp):
            os.unlink(tmp)


def _spawn_detached(argv: list[str], cwd: str | None = None) -> None:
    env = dict(os.environ)
    try:  # same as shell/utils/AppRun.qml: the user's folders, not those of the shell
        for key, value in json.loads(env.pop("MUDA_APP_ENV", "") or "{}").items():
            env.pop(key, None)
            if value is not None:
                env[key] = str(value)
    except (ValueError, AttributeError):
        pass
    subprocess.Popen(
        [str(IN_ITS_OWN_GROUP), *argv],
        cwd=cwd,
        env=env,
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )


def _start(*choices: list[str]) -> bool:
    """The first of these programs that is installed."""
    chosen = next((c for c in choices if shutil.which(c[0])), None)
    if chosen:
        _spawn_detached(chosen)
    return chosen is not None


def _open_folder(target: str) -> bool:
    """Folders open through modules/files/open: a window of our file manager in the look of the style."""
    opener = MODULES / "files" / "open"
    if not os.access(opener, os.X_OK):
        return False
    # It lets the program go by itself, and gives it the user's folders
    subprocess.Popen([str(opener), target], **QUIET, start_new_session=True)
    return True


def _open(target: str, *more: list[str]) -> dict[str, Any]:
    if _start(["gio", "open", target], ["xdg-open", target], *more):
        return {"ok": True}
    return {"ok": False, "error": "Neither gio nor xdg-open is installed"}


def _open_with_default_app(target: str) -> dict[str, Any]:
    return {"ok": True} if os.path.isdir(target) and _open_folder(target) else _open(target)


def cmd_open_trash() -> dict[str, Any]:
    return {"ok": True} if _open_folder("trash") else _open("trash:///", ["dolphin", "trash:///"])


def cmd_open_computer() -> dict[str, Any]:
    """This PC: the page with the disks. Takes no path, so it opens nothing else."""
    return {"ok": True} if _open_folder("computer") else _open("file:///")


def _launch_desktop_file(target: str) -> dict[str, Any]:
    run = MODULES / "graphics" / "run"
    on_its_card = [str(run), Path(target).stem, "--"] if os.access(run, os.X_OK) else []
    if any(shutil.which(way[0]) and _start([*on_its_card, *way]) for way in (["gio", "launch", target], ["kioclient", "exec", target])):
        return {"ok": True}
    return {"ok": False, "error": "No desktop launcher (gio or kioclient) is installed"}


class Shortcut(NamedTuple):
    name: str
    icon: str
    command: str
    kind: str
    url: str
    folder: str
    hidden: str
    digest: str


def _open_shortcut(path: Path) -> BinaryIO:
    """Never through a link, and a pipe or a device does not make it wait."""
    if stat.S_ISREG(os.lstat(path).st_mode):
        file = open(os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW), "rb")
        if stat.S_ISREG(os.fstat(file.fileno()).st_mode):
            return file
        file.close()
    raise ValueError("Shortcut is not a regular file")


def _read_shortcut(file: BinaryIO) -> Shortcut:
    """ValueError for one that must not be opened. desk.rs shows the same ones as broken.

    A line ends only at "\\n", as for GLib, which starts it: both must see the same lines."""
    raw = file.read(MAX_DESKTOP_FILE_BYTES + 1)
    if len(raw) > MAX_DESKTOP_FILE_BYTES:
        raise ValueError("Shortcut file exceeds 64 KB limit")
    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError:
        raise ValueError("Shortcut file is not valid UTF-8") from None
    if FORBIDDEN_CONTROL.search(text):
        raise ValueError("Shortcut contains forbidden control characters")
    keys: dict[str, list[str]] = {}
    inside = False
    for line in (each.strip(" \t") for each in text.split("\n")):
        if line.startswith("[") and line.endswith("]"):
            inside = line == "[Desktop Entry]"
        elif inside and "=" in line and not line.startswith("#"):
            key, value = line.split("=", 1)
            keys.setdefault(key.strip(" \t"), []).append(value.strip(" \t"))
    for key in ("Exec", "Type", "URL", "Path", "DBusActivatable"):
        if len(keys.setdefault(key, [""])) > 1:
            raise ValueError(f"Refusing shortcut with multiple {key} entries")
    hidden = ""
    if {"c", "k", "i"} & set(re.findall(r"%(.)", keys["Exec"][0])):
        hidden = "Shortcut adds hidden text to its command (%c, %k or %i)"
    elif keys["DBusActivatable"][0].lower() in ("true", "1"):
        hidden = "Shortcut does not start the command it shows"
    name, icon = (next(filter(None, keys.get(key, [])), "") for key in ("Name", "Icon"))
    return Shortcut(name=name, icon=icon, command=keys["Exec"][0], kind=keys["Type"][0], url=keys["URL"][0],
                    folder=keys["Path"][0], hidden=hidden, digest=hashlib.sha256(raw).hexdigest())


def _installed_app(path: str) -> str:
    """Real path of a link to an application installed by the system, else ""."""
    if not os.path.islink(path) or not path.endswith(".desktop"):
        return ""
    real = os.path.realpath(path)
    if not real.startswith(("/usr/share/applications/", "/usr/local/share/applications/")):
        return ""
    try:
        st = os.stat(real)
    except OSError:
        return ""
    return real if stat.S_ISREG(st.st_mode) and st.st_uid == 0 and not st.st_mode & 0o022 else ""


def cmd_open(path_str: str, *, as_text: bool = False) -> dict[str, Any]:
    desktop_dir = resolve_desktop_dir()
    target = validate_desktop_child(desktop_dir, path_str)
    if not os.path.lexists(str(target)):
        return {"ok": False, "error": "Item does not exist"}
    abs_target = str(target)
    lst = os.lstat(abs_target)

    installed = _installed_app(abs_target)
    if installed and not as_text:
        return _launch_desktop_file(installed)
    if not as_text and stat.S_ISREG(lst.st_mode) and target.name.endswith(".desktop"):
        with _open_shortcut(target) as file:
            found = _read_shortcut(file)
        if found.kind == "Link":
            if not WEB_ADDRESS.fullmatch(found.url):
                return {"ok": False, "error": "Shortcut does not lead to a web address"}
            return _open_with_default_app(found.url)
        if lst.st_mode & 0o111:
            return _launch_desktop_file(abs_target)
        if found.hidden:
            return {"ok": False, "error": found.hidden}
        if not found.command:
            return {"ok": False, "error": "Shortcut has no Exec command"}
        return {
            "ok": False,
            "needsTrust": True,
            "path": abs_target,
            "name": target.name,
            "displayName": found.name or target.name,
            "execPreview": found.command,
            "workDir": found.folder,
            "sha256": found.digest,
            "error": "Shortcut is not marked executable",
        }

    choices = app_choices(abs_target) if not as_text and stat.S_ISREG(lst.st_mode) else None
    if choices and not choices["apps"]:
        return {"ok": False, "needsApp": True, "path": abs_target, "mime": choices["mime"], "error": "No application opens this type of file"}
    return _open_with_default_app(abs_target)


def cmd_open_text(path: str) -> dict[str, Any]:
    return cmd_open(path, as_text=True)


def cmd_trust_and_open(path_str: str, expected_exec: str, expected_sha256: str) -> dict[str, Any]:
    """Verify shortcut matches the exact prompt preview (Exec + SHA-256), fchmod u+x, and launch."""
    desktop_dir = resolve_desktop_dir()
    target = validate_desktop_child(desktop_dir, path_str)
    abs_target = str(target)
    if not expected_exec or not expected_sha256:
        return {"ok": False, "error": "Missing verified command digest"}
    if not target.name.endswith(".desktop"):
        return {"ok": False, "error": "Target is not a .desktop shortcut"}

    with _open_shortcut(target) as file:
        found = _read_shortcut(file)
        if found.hidden:
            return {"ok": False, "error": found.hidden}
        if (found.command, found.digest) != (expected_exec, expected_sha256):
            return {"ok": False, "error": "Shortcut changed after prompt; launch cancelled"}
        os.fchmod(file.fileno(), stat.S_IMODE(os.fstat(file.fileno()).st_mode) | 0o100)
    return _launch_desktop_file(abs_target)


def cmd_open_terminal(path: str = "") -> dict[str, Any]:
    desktop_dir = resolve_desktop_dir()
    if not path:
        folder = desktop_dir if desktop_dir and desktop_dir.is_dir() else Path.home()
    elif desktop_dir and os.path.realpath(path) == os.path.realpath(desktop_dir):
        folder = Path(os.path.realpath(path))
    else:
        folder = validate_desktop_child(desktop_dir, path)
        if not folder.is_dir():
            return {"ok": False, "error": "Target is not a directory"}
    asked = [os.environ.get(key, "").strip() for key in ("MUDA_TERMINAL", "TERMINAL")]
    ways = {"kitty": ["--directory", str(folder)], "konsole": ["--workdir", str(folder)], "alacritty": ["--working-directory", str(folder)],
            "foot": ["--working-directory", str(folder)], "wezterm": ["start", "--cwd", str(folder)], "xterm": []}
    for term in [*(t for t in asked if t and "/" not in t), *ways]:
        if shutil.which(term):
            _spawn_detached([term, *ways.get(term, [])], cwd=str(folder))
            return {"ok": True}
    return {"ok": False, "error": "No supported terminal emulator found"}


def cmd_properties(*paths: str) -> dict[str, Any]:
    """Our own window (modules/twins); without it, or for the wastebasket, the file manager's."""
    uris = list(paths)
    if uris != ["trash:///"]:
        found = [str(p) for p in _existing_children(paths)]
        twins = MODULES / "twins"
        if (twins / "properties.qml").is_file() and os.access(twins / "open", os.X_OK) and shutil.which("qs"):
            _spawn_detached([str(twins / "open"), "properties", *found])
            return {"ok": True}
        uris = [_uri(p) for p in found]
    proc = subprocess.run(
        ["gdbus", "call", "--session", "--timeout", "10", "--dest", "org.freedesktop.FileManager1",
         "--object-path", "/org/freedesktop/FileManager1",
         "--method", "org.freedesktop.FileManager1.ShowItemProperties", str(uris), ""],
        **QUIET, timeout=12, check=False,
    )
    return {"ok": True} if proc.returncode == 0 else {"ok": False, "error": "No file manager can show the properties"}


def cmd_share(*paths: str) -> dict[str, Any]:
    """To a phone or computer nearby: KDE Connect, else Bluetooth. Both ask for the device."""
    files = [str(p) for p in _existing_children(paths) if p.is_file()]
    if not files:
        return {"ok": False, "error": "Only files can be shared"}
    phone = [["kdeconnect-handler", _uri(files[0])]] if len(files) == 1 else []
    if _start(*phone, ["bluedevil-sendfile", *[a for f in files for a in ("--files", f)]]):
        return {"ok": True}
    return {"ok": False, "error": "Nothing installed to share with"}


def _app_file(app_id: str) -> Path | None:
    return appentry.file_of(app_id) if APP_ID.fullmatch(app_id) else None


def _app_keys(app_id: str) -> dict[str, str] | None:
    path = _app_file(app_id)
    keys = appentry.keys_of(path) if path else {}
    if keys.get("Type") != "Application" or keys.get("Hidden") == "true" or not keys.get("Exec"):
        return None
    return keys


def _app_entry(app_id: str) -> dict[str, str] | None:
    keys = _app_keys(app_id)
    if keys is None:
        return None
    lang = (os.environ.get("LC_ALL") or os.environ.get("LC_MESSAGES") or os.environ.get("LANG") or "").split(".")[0]
    name = keys.get(f"Name[{lang}]") or keys.get(f"Name[{lang.split('_')[0]}]") or keys.get("Name", app_id)
    return {"id": app_id, "name": name, "icon": keys.get("Icon", ""), "listed": keys.get("NoDisplay") != "true",
            "files": bool(re.search(r"%[fFuU]", keys["Exec"])), "opens": keys.get("MimeType", "").split(";")}


def _ini_lists(path: Path, section: str) -> dict[str, list[str]]:
    out: dict[str, list[str]] = {}
    inside = False
    try:
        for line in path.read_text(encoding="utf-8", errors="replace").split("\n"):
            if line.startswith("["):
                inside = line.strip() == f"[{section}]"
            elif inside and "=" in line:
                mime, apps = line.split("=", 1)
                out[mime.strip()] = [a.strip() for a in apps.split(";") if a.strip()]
    except OSError:
        pass
    return out


def _pairs(name: str) -> list[list[str]]:
    try:
        lines = Path("/usr/share/mime", name).read_text(encoding="utf-8").splitlines()
    except OSError:
        return []
    return [p for p in (line.split() for line in lines) if len(p) == 2]


def _other_names(mime: str) -> list[str]:
    """What a program may call the same type: image/x-psd and image/vnd.adobe.photoshop."""
    return [other for other, name in _pairs("aliases") if name == mime]


def _parents(mime: str) -> list[str]:
    """What the type is a kind of: a .docx is a zip."""
    return [parent for kind, parent in _pairs("subclasses") if kind == mime]


def _mime_of(path: str) -> str:
    if os.path.isdir(path):
        return "inode/directory"
    try:
        proc = subprocess.run(["gio", "info", "-a", "standard::content-type", path], text=True,
                              stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=3, check=False)
        m = re.search(r"standard::content-type: (\S+)", proc.stdout)
        if m:
            return m.group(1)
    except (OSError, subprocess.SubprocessError):
        pass
    return mimetypes.guess_type(path)[0] or "application/octet-stream"


def app_choices(target: str) -> dict[str, Any]:
    return {"path": target, **apps_for(_mime_of(target))}


def _only_passes_on(entry: dict[str, Any], mime: str) -> bool:
    """A browser says that it opens mail links, but asks the desktop again: https://searchfox.org/mozilla-central/source/uriloader/exthandler"""
    return mime.startswith("x-scheme-handler/") and mime not in WEB_TYPES and WEB_TYPES[1] in entry["opens"]


def apps_for(mime: str) -> dict[str, Any]:
    """Applications for a type, the default one first, and all others that take files."""
    mimes = [mime, *_other_names(mime)] + (["text/plain"] if mime.startswith("text/") and mime != "text/plain" else [])
    lists = [hooks.xdg("CONFIG") / "mimeapps.list"] + [d / "mimeapps.list" for d in appentry.folders()]
    ids: list[str] = []
    for section in ("Default Applications", "Added Associations"):
        for m in mimes:
            for f in lists:
                ids += _ini_lists(f, section).get(m, [])
    chosen = set(ids)
    for m in mimes:
        for d in appentry.folders():
            ids += _ini_lists(d / "mimeinfo.cache", "MIME Cache").get(m, [])
    removed = _ini_lists(lists[0], "Removed Associations").get(mime, [])
    # mimeinfo.cache is written some time after a program is installed: https://man.archlinux.org/man/alpm-hooks.5
    entries = {i: _app_entry(i) for i in {f.name for d in appentry.folders() if d.is_dir() for f in d.glob("*.desktop")} | set(ids)}
    entries = {i: e for i, e in entries.items() if e and i not in ASKERS}
    ids = [i for i in ids if i in chosen or i in entries and not _only_passes_on(entries[i], mime)]
    ids += sorted(i for i, e in entries.items() if set(mimes) & set(e["opens"]) and not _only_passes_on(e, mime))
    for entry in entries.values():
        del entry["opens"]
    apps = [entries[i] for i in dict.fromkeys(ids) if i in entries and i not in removed]
    # The same program often has several entries; one row per name is enough
    seen: set[str] = set()
    apps = [a for a in apps if not (a["name"] in seen or seen.add(a["name"]))]
    known, names = {a["id"] for a in apps}, {a["name"] for a in apps}
    others = [e for i, e in entries.items() if i not in known and e["listed"] and e["files"] and e["name"] not in names]
    others.sort(key=lambda e: e["name"].lower())
    return {"ok": True, "mime": mime, "apps": apps[:12], "others": others}


def cmd_open_with_list(path: str) -> dict[str, Any]:
    return app_choices(str(_existing_children((path,))[0]))


def _known_type(mime: str) -> str:
    if not MIME.fullmatch(mime):
        raise ValueError(f"Not a type: {mime}")
    return mime


def cmd_open_with_type(mime: str) -> dict[str, Any]:
    return apps_for(_known_type(mime))


def cmd_open_always(mime: str, app_id: str) -> dict[str, Any]:
    if _app_file(app_id) is None:
        return {"ok": False, "error": "Application not found"}
    subprocess.run(["gio", "mime", _known_type(mime), app_id], **QUIET, timeout=5, check=False)
    return {"ok": True}


def cmd_open_with(path: str, app_id: str, always: str = "") -> dict[str, Any]:
    target = str(_existing_children((path,))[0])
    if _app_file(app_id) is None:
        return {"ok": False, "error": "Application not found"}
    if always == "always":
        subprocess.run(["gio", "mime", _mime_of(target), app_id], **QUIET, timeout=5, check=False)
    return {"ok": True} if _launch(app_id, target) else {"ok": False, "error": "Application not found"}


def _file(path: str) -> str:
    if not os.path.isabs(path) or not os.path.isfile(path):
        raise ValueError(f"Not a file: {path}")
    return path


def _address(text: str) -> str:
    """The scheme in small letters, all else percent-encoded where it is not plain ASCII; never a file, never an option."""
    scheme, _, rest = text.partition(":")
    link = f"{scheme.lower()}:{urllib.parse.quote(rest, safe=IN_ADDRESS)}"
    if not LINK.fullmatch(link) or scheme.lower() == "file":
        raise ValueError("Not a link")
    return link


def _type_of_link(link: str) -> str:
    return f"x-scheme-handler/{link.partition(':')[0]}"


def _launch(app_id: str, path: str) -> bool:
    app = _app_file(app_id)
    if app is None or not shutil.which("gio"):
        return False
    _spawn_detached(["gio", "launch", str(app), path])
    return True


def cmd_open_fitting(path: str) -> dict[str, Any]:
    """Any file, not only of the desktop, with the program that opens its type. None: opened is false, nothing happens."""
    found = app_choices(_file(path))
    return {"ok": True, "mime": found["mime"], "opened": bool(found["apps"]) and _launch(found["apps"][0]["id"], path)}


def cmd_open_fitting_link(text: str) -> dict[str, Any]:
    link = _address(text)
    mime = _type_of_link(link)
    apps = apps_for(mime)["apps"]
    return {"ok": True, "mime": mime, "opened": bool(apps) and _launch(apps[0]["id"], link)}


def _web_mails() -> list[dict[str, str]]:
    return json.loads(WEBMAIL.read_text(encoding="utf-8"))["mails"]


def cmd_web_mails() -> dict[str, Any]:
    return {"ok": True, "mails": [{"id": m["id"], "name": m["name"], "site": m["site"]} for m in _web_mails()]}


def cmd_web_mail(which: str, text: str) -> dict[str, Any]:
    """What the entries muda-mail-ID.desktop (modules/filetools) run: a new message on the page of this mail."""
    link = _address(text)
    mail = next((m for m in _web_mails() if m["id"] == which), None)
    if mail is None or not link.startswith("mailto:"):
        raise ValueError("Not a mail in the browser")
    page = mail["address"]
    if {"attach", "attachment"} & {key.lower() for key in urllib.parse.parse_qs(link.partition("?")[2])}:
        return _tell_of_mail(_takes_no_file(mail["name"]))
    return _open(page.replace("%s", urllib.parse.quote(link, safe="")))


def cmd_choose_web_mail(which: str, text: str) -> dict[str, Any]:
    opened = cmd_web_mail(which, text)
    return {**cmd_open_always("x-scheme-handler/mailto", f"muda-mail-{which}.desktop"), "opened": opened["ok"]}


QUESTION_SHOWN_WITHIN = 3


def _ask_shell(question: dict[str, str]) -> str:
    """The last word of the shell, see asks.qml. A person may take as long as they want, once the question is shown."""
    word = "no"
    with socket.socket(socket.AF_UNIX) as link:
        link.settimeout(QUESTION_SHOWN_WITHIN)
        link.connect(f"{os.environ['XDG_RUNTIME_DIR']}/muda-asks.sock")
        link.sendall(json.dumps(question).encode() + b"\n")
        for line in link.makefile(encoding="utf-8"):
            link.settimeout(None)
            if line.strip() != "shown":
                word = line.strip()
    return word


def cmd_open_or_ask(path: str) -> dict[str, Any]:
    """What the entry muda-open-or-ask.desktop (modules/filetools) runs: it stands behind all other programs."""
    said = cmd_open_fitting(path)
    if said["opened"]:
        return said
    try:
        word, _, app = _ask_shell({"kind": "open", "type": said["mime"], "file": os.path.basename(path), "path": path}).partition(" ")
    except (OSError, KeyError):
        above = [a["id"] for parent in _parents(said["mime"]) for a in apps_for(parent)["apps"]]
        return {"ok": True, "opened": bool(above) and _launch(above[0], path)}
    return {"ok": True, "opened": word in ("yes", "always") and _launch(f"{app}.desktop", path)}


def cmd_open_link_or_ask(text: str) -> dict[str, Any]:
    """What the entry muda-open-link.desktop (modules/filetools) runs: it stands behind all other programs."""
    link = _address(text)
    said = cmd_open_fitting_link(link)
    if said["opened"]:
        return said
    word, _, app = _ask_shell({"kind": "open", "type": said["mime"], "scheme": link.partition(":")[0], "link": link}).partition(" ")
    return {"ok": True, "opened": word in ("yes", "always") and _launch(f"{app}.desktop", link)}


MAIL_LINK = "x-scheme-handler/mailto"


def _by_compose(files: list[str]) -> list[str]:
    """https://searchfox.org/comm-central/source/mail/components/compose/content/MsgComposeCommands.js, GetArgs: a mailto link may bring no file"""
    return ["-compose", f"attachment='{','.join(map(_uri, files))}'"]


def _by_link(files: list[str]) -> list[str]:
    return ["mailto:?" + "&".join(f"attach={urllib.parse.quote(f, safe='/')}" for f in files)]


def _by_attach(files: list[str]) -> list[str]:
    return ["--attach", *map(_uri, files)]


TAKES_FILES = {
    **dict.fromkeys(("thunderbird", "org.mozilla.Thunderbird", "org.mozilla.thunderbird", "net.thunderbird.Thunderbird", "betterbird", "eu.betterbird.Betterbird"), _by_compose),
    **dict.fromkeys(("org.gnome.Evolution", "evolution", "org.gnome.Geary"), _by_link),
    **dict.fromkeys(("org.kde.kmail2", "claws-mail", "org.claws_mail.Claws-Mail"), _by_attach),
}


def _takes_no_file(name: str) -> str:
    return f"{name} takes no file from outside. Write the letter there and add the file by hand."


def _tell_of_mail(error: str) -> dict[str, Any]:
    Notice("Muda", "Send by mail", "mail-client").send("Send by mail", error)
    return {"ok": False, "error": error}


def _lent(app: str, path: str) -> str:
    """The file where a program from Flathub may read it: https://docs.flatpak.org/en/latest/flatpak-command-reference.html#flatpak-document-export"""
    proc = subprocess.run(["flatpak", "document-export", "--transient", "--allow-read", f"--app={app}", os.path.realpath(path)],
                          stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=10, check=False)
    place = os.fsdecode(proc.stdout.removesuffix(b"\n"))
    if proc.returncode or not os.path.isabs(place):
        raise ValueError(f"{os.path.basename(path)} could not be handed to the mail program.")
    return place


def _for_a_letter(path: str) -> str:
    name = os.path.basename(path)
    if os.path.isdir(path):
        raise ValueError(f"{name} is a folder. Pack it first, then send the archive.")
    if not os.path.isabs(path) or not os.path.isfile(path) or not os.access(path, os.R_OK):
        raise ValueError(f"{name} cannot be read.")
    return path


def _mail_program(first: str) -> str | None:
    apps = apps_for(MAIL_LINK)["apps"]
    if apps:
        return apps[0]["id"]
    try:
        word, _, app = _ask_shell({"kind": "open", "type": MAIL_LINK, "scheme": "mailto", "app": "org.kde.dolphin", "file": os.path.basename(first)}).partition(" ")
    except (OSError, KeyError):
        raise ValueError("No program on this computer writes mail.") from None
    return f"{app}.desktop" if word in ("yes", "always") else None


def _write_letter(paths: tuple[str, ...]) -> None:
    files = [_for_a_letter(p) for p in paths]
    if not files:
        raise ValueError("No file was chosen.")
    app_id = _mail_program(files[0])
    if app_id is None:
        return
    keys = _app_keys(app_id)
    if keys is None:
        raise ValueError("The mail program was not found.")
    letter = TAKES_FILES.get(app_id.removesuffix(".desktop"))
    if letter is None:
        raise ValueError(_takes_no_file(keys.get("Name", app_id)))
    if "X-Flatpak" in keys:
        files = [_lent(keys["X-Flatpak"], f) for f in files]
    _spawn_detached(appentry.start_words(keys) + letter(files))


def cmd_mail_now(*paths: str) -> dict[str, Any]:
    """What the entry "Send by mail" (modules/filetools) runs: a new letter with these files in it, never sent. What does not go is said in a notice."""
    try:
        _write_letter(paths)
    except UnicodeError:
        return _tell_of_mail("A file name has letters that mail programs cannot read. Rename the file first.")
    except (ValueError, OSError, subprocess.SubprocessError) as wrong:
        return _tell_of_mail(str(wrong) if isinstance(wrong, ValueError) else "The mail program did not start.")
    return {"ok": True}


def cmd_mail(*paths: str) -> dict[str, Any]:
    """From the desktop: the question for a mail program may stand as long as it likes, files.qml does not wait for it."""
    _spawn_detached([sys.executable, "-B", os.path.realpath(__file__), "mail-now", *map(str, _existing_children(paths))])
    return {"ok": True}


def _use_folders_of_the_user() -> None:
    """The shell may run with folders of its own; the wastebasket and the default apps are the user's."""
    try:
        theirs = json.loads(os.environ.get("MUDA_APP_ENV") or "{}")
        for key in ("XDG_DATA_HOME", "XDG_CONFIG_HOME"):
            if key in theirs:
                os.environ.pop(key, None)
                if theirs[key]:
                    os.environ[key] = str(theirs[key])
    except (ValueError, TypeError):
        pass


COMMANDS = {name[4:].replace("_", "-"): run for name, run in list(globals().items()) if name.startswith("cmd_")}


def main(argv: list[str]) -> int:
    _use_folders_of_the_user()
    cmd = argv[1] if len(argv) > 1 else ""
    try:
        res = COMMANDS[cmd](*argv[2:]) if cmd in COMMANDS else {"ok": False, "error": f"Unknown command: {cmd}"}
    except Exception as exc:
        res = {"ok": False, "error": str(exc)}

    # Also after an error half way: what was done can be undone
    try:
        if DONE["steps"] and cmd != "undo":
            _change_undo(lambda log: log.append(DONE))
    except OSError:
        pass  # the action itself is done; only its undo is missing

    print(json.dumps(res, ensure_ascii=False))
    return 0 if res.get("ok") else 1


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
