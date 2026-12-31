#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""What changes the files on the desktop: new, rename, bin, undo, copy, move, links, archives, open. Asked by files.qml,
one command each time, answers with one line of JSON.

Security invariants (audited by @review-):
- What lies on the desktop is read by plugins/muda-core/src/desk.rs, which writes nothing.
- `XDG_DESKTOP_DIR="$HOME"` or `"$HOME/"` disables the desktop folder (shows
  Recycle Bin only; never exposes `$HOME` as a desktop).
- Never permanently deletes user files, but for one command: `empty-trash` empties the
  wastebasket with `gio trash --empty`, and only with the token of the question the user
  answered: when the wastebasket holds something else by then, it asks again. `trash` only
  moves to freedesktop Trash (`gio trash`, with a Trash Spec 1.0 fallback into
  XDG_DATA_HOME/Trash).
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
import stat
import subprocess
import sys
import tarfile
import tempfile
import urllib.parse
import zipfile
from pathlib import Path
from typing import Any

ROOT = Path(os.path.realpath(__file__)).parents[3]
MODULES = Path(os.environ.get("MUDA_MODULES_ROOT") or ROOT / "modules")
sys.path.insert(0, str(MODULES))
import hooks  # noqa: E402

MAX_DESKTOP_FILE_BYTES = 65536
ARCHIVE_TMP, COPY_TMP = ".muda-archive-", ".muda-copy-"
WEB_ADDRESS = re.compile(r"https?://[^\s\x00-\x1f\x7f\"<>\\\\]+")
APP_ID = re.compile(r"[A-Za-z0-9_][A-Za-z0-9_.+-]*\.desktop")
QUIET = {"stdin": subprocess.DEVNULL, "stdout": subprocess.DEVNULL, "stderr": subprocess.DEVNULL}
ASKED = {**QUIET, "stdout": subprocess.PIPE}


def _user_folder(kind: str, usual: str) -> Path | None:
    """A folder of user-dirs.dirs; None when it is switched off, which there means the home folder itself."""
    home = os.path.abspath(Path.home())
    try:
        text = (hooks.xdg("CONFIG") / "user-dirs.dirs").read_text(encoding="utf-8", errors="replace")
    except OSError:
        text = ""
    line = re.search(rf'^\s*XDG_{kind}_DIR="([^"]+)"\s*$', text, re.M)
    path = re.sub(r"^\$HOME(?=/|$)", lambda _: home, line[1].strip() if line else f"$HOME/{usual}")
    if not path.startswith("/") or os.path.realpath(path) == os.path.realpath(home):
        return None
    return Path(os.path.abspath(path))


def resolve_desktop_dir() -> Path | None:
    own = os.environ.get("MUDA_DESKTOP_DIR", "").strip()
    return Path(os.path.abspath(own)) if own else _user_folder("DESKTOP", "Desktop")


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


def _write_new(name: str, data: bytes) -> dict[str, Any]:
    def write(free: Path) -> None:
        with open(free, "xb") as f:
            f.write(data)
    return {"ok": True, **_made(hooks.first_free(_desktop() / validate_name(name, allow_backslash=False), write))}


def cmd_new_folder() -> dict[str, Any]:
    return {"ok": True, **_made(hooks.first_free(_desktop() / "New folder", os.mkdir, folder=True))}


def cmd_new_text() -> dict[str, Any]:
    return _write_new("New Text Document.txt", b"")


def cmd_new_zip() -> dict[str, Any]:
    return _write_new("New Compressed (zipped) Folder.zip", b"PK\x05\x06" + bytes(18))


def cmd_new_template(name: str) -> dict[str, Any]:
    folder = _user_folder("TEMPLATES", "Templates")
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
    return _made(hooks.first_free(folder / name, lambda free: os.symlink(source, free), folder=not end))


def cmd_new_shortcut(target: str) -> dict[str, Any]:
    target = target.strip().strip('"').strip()
    if WEB_ADDRESS.fullmatch(target):
        name = re.sub(r"[^A-Za-z0-9.-]", "", urllib.parse.urlparse(target).hostname or "") or "Web page"
        data = f"[Desktop Entry]\nType=Link\nName={name}\nURL={target}\nIcon=text-html\n"
        return _write_new(f"{name}.desktop", data.encode())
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


def _trash_fallback_move(target: Path) -> Path:
    """Move target into XDG Trash Spec 1.0 directory without permanent deletion."""
    trash_dir = resolve_trash_dir()
    files_dir = trash_dir / "files"
    info_dir = trash_dir / "info"
    files_dir.mkdir(parents=True, exist_ok=True)
    info_dir.mkdir(parents=True, exist_ok=True)

    stem, ext = (target.name, "") if target.is_dir() else os.path.splitext(target.name)
    for n in range(1, 10000):
        trash_name = target.name if n == 1 else f"{stem}.{n}{ext}"
        info_path = info_dir / f"{trash_name}.trashinfo"
        dest_path = files_dir / trash_name
        if os.path.lexists(str(dest_path)):
            continue
        try:
            fd = os.open(str(info_path), os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600)
        except FileExistsError:
            continue
        try:
            encoded = urllib.parse.quote(str(target), safe="/")
            stamp = datetime.datetime.now().strftime("%Y-%m-%dT%H:%M:%S")
            payload = f"[Trash Info]\nPath={encoded}\nDeletionDate={stamp}\n".encode("utf-8")
            os.write(fd, payload)
        finally:
            os.close(fd)
        shutil.move(str(target), str(dest_path))
        return dest_path
    raise RuntimeError("Could not allocate a free Trash entry")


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
    gio = shutil.which("gio")
    if gio:
        try:
            proc = subprocess.run(
                [gio, "trash", "--", str(item)],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.PIPE,
                timeout=10,
                check=False,
            )
            if proc.returncode == 0 and not os.path.lexists(str(item)):
                return _find_in_trash(item.parent, was)
        except (OSError, subprocess.SubprocessError):
            pass
    return _trash_fallback_move(item)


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


def _trash_list() -> tuple[int, str] | None:
    """How many items the wastebaskets of all disks hold, and a token for exactly these."""
    proc = subprocess.run(["gio", "trash", "--list"], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                          stderr=subprocess.DEVNULL, timeout=20, check=False)
    if proc.returncode != 0:
        return None
    lines = sorted(line for line in proc.stdout.split(b"\n") if line.startswith(b"trash:///"))
    return len(lines), hashlib.sha256(b"\n".join(lines)).hexdigest()


def cmd_trash_info() -> dict[str, Any]:
    found = _trash_list()
    if found is None and not Path("/usr/lib/gvfsd-trash").exists():
        return {"ok": False, "missing": "gvfs", "error": "The Recycle Bin needs the package gvfs. Press here to find it in the Store"}
    if found is None:
        return {"ok": False, "error": "The Recycle Bin cannot be read"}
    if found[0] == 0:
        return {"ok": False, "error": "The Recycle Bin is empty"}
    return {"ok": True, "count": found[0], "token": found[1]}


def cmd_empty_trash(token: str) -> dict[str, Any]:
    """The only permanent deletion. TOKEN comes from trash-info: what the question was about."""
    asked = cmd_trash_info()
    if not asked["ok"]:
        return asked
    if asked["token"] != token:
        return {**asked, "ok": False, "askAgain": True, "error": "The Recycle Bin has changed"}
    proc = subprocess.run(["gio", "trash", "--empty"], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                          stderr=subprocess.DEVNULL, check=False)
    if proc.returncode != 0:
        return {"ok": False, "error": "Not everything in the Recycle Bin could be deleted"}
    return {"ok": True}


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


def _clipboard_files() -> list[str] | None:
    """Files that were copied. None: no clipboard here. It counts also when it holds no files but, say, a text."""
    kinds = _clipboard("--list-types")
    if kinds is None:
        return None
    kind = next((k for k in ("text/uri-list", "x-special/gnome-copied-files") if k.encode() in kinds.split()), "")
    return _parse_uri_list((_clipboard("--no-newline", "--type", kind) or b"").decode(errors="surrogateescape")) if kind else []


def _clipboard_is_cut() -> bool:
    """Files were cut: the mark of KDE or of GNOME file managers."""
    marks = (("application/x-kde-cutselection", b"1"), ("x-special/gnome-copied-files", b"cut\n"))
    return any((_clipboard("--no-newline", "--type", kind) or b"").startswith(start) for kind, start in marks)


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
    return {"ok": True, "available": found is not None, "hasFiles": bool(valid), "cut": valid if valid and _clipboard_is_cut() else []}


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
        hooks.move(part, dst)
    finally:
        if is_dir:
            shutil.rmtree(part, ignore_errors=True)
        elif os.path.lexists(part):
            os.unlink(part)


def _bring(sources: list[str], action: str, folder: Path) -> dict[str, Any]:
    """Copy or move files into a real folder: the desktop or one on it."""
    cut = action == "move"
    DONE["op"] = "Move" if cut else "Copy"
    created: list[dict[str, str]] = []
    there = [p for p in sources if "\x00" not in p and os.path.lexists(p) and os.path.basename(p) not in ("", ".", "..")]
    plain = [p for p in there if _is_pasteable_path(p)]
    for src in plain:
        goal = folder / os.path.basename(src)
        if cut and os.path.realpath(os.path.dirname(src)) == str(folder):
            created.append(_made(goal))
            continue
        is_dir = os.path.isdir(src) and not os.path.islink(src)
        if is_dir and f"{folder}/".startswith(os.path.realpath(src) + os.sep):
            continue  # a folder does not go into itself
        if cut:
            try:
                dst = hooks.first_free(goal, lambda free: hooks.move(src, free), folder=is_dir)
                _did("rename", dst, src)
                created.append(_made(dst))
                continue
            except OSError as exc:
                if exc.errno != errno.EXDEV:
                    raise
        dst = hooks.first_free(goal, lambda free: _copy(src, free), copy=not cut, folder=is_dir)
        created.append(_made(dst))
        if cut:
            # From another disk: the original goes to the wastebasket, never away for good
            gone = _move_to_trash(Path(src))
            if gone:
                _did("restore", gone, src)
        _did("trash", dst)
    if created:
        return {"ok": True, "created": created}
    return {"ok": False, "error": "No readable regular files found to paste" if len(plain) == len(there)
            else "Cannot paste special files (pipes, sockets, or devices)"}


def cmd_paste(*fallback: str) -> dict[str, Any]:
    """The clipboard counts; `fallback`, the files copied last here, only where there is none."""
    folder = _desktop()
    found = _clipboard_files()
    sources = [os.path.abspath(p) for p in fallback if p] if found is None else found
    if not sources:
        return {"ok": False, "error": "Clipboard has no files to paste"}
    cut = found is not None and _clipboard_is_cut()
    res = _bring(sources, "move" if cut else "copy", folder)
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
    target = _desktop()
    if folder:
        target = _drop_folder(folder)
    paths = [os.path.normpath(p) for s in sources for p in (_parse_uri_list(s) if s.startswith("file:") else [s])]
    paths = [p for p in paths if p.startswith("/") and "\x00" not in p and os.path.lexists(p)]
    if action == "link":
        made = [_link(Path(p), target) for p in paths]
        for link in made:
            _did("trash", link["path"])
        return {"ok": True, "created": made} if made else {"ok": False, "error": "No files to link to"}
    if action != "auto":
        return _bring(paths, action, target)
    disk = os.stat(target).st_dev
    near = [p for p in paths if os.lstat(p).st_dev == disk]
    if len(near) in (0, len(paths)):
        return _bring(paths, "move" if near else "copy", target)
    first, second = _bring(near, "move", target), _bring([p for p in paths if p not in near], "copy", target)
    DONE["op"] = "Move"
    return {
        "ok": first["ok"] and second["ok"],
        "error": first.get("error") or second.get("error") or "",
        "created": first.get("created", []) + second.get("created", []),
    }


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
        return {"ok": True, **_made(hooks.first_free(first.parent / f"{base}.{kind}", lambda free: hooks.move(tmp, free)))}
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
    # a group of its own, not that of the shell (as shell/assets/run-app.sh)
    if shutil.which("systemd-run") and subprocess.run(["systemctl", "--user", "show", "-P", "Version"], capture_output=True).returncode == 0:
        argv = ["systemd-run", "--user", "--scope", "--quiet", "--collect", "--slice=app.slice", "--", *argv]
    subprocess.Popen(
        argv,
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
    if _start(["gio", "launch", target], ["kioclient", "exec", target]):
        return {"ok": True}
    return {"ok": False, "error": "No desktop launcher (gio or kioclient) is installed"}


def _has_forbidden_control_chars(text: str) -> bool:
    for ch in text:
        code = ord(ch)
        if code < 0x20 and ch not in ("\n", "\t"):
            return True
        if code == 0x7F:
            return True
        if code in (0x0085, 0x2028, 0x2029) or (0x202A <= code <= 0x202E) or (0x2066 <= code <= 0x2069):
            return True
    return False


def _inspect_desktop_shortcut(path: Path) -> dict[str, Any]:
    """Safely inspect a regular .desktop file for Name, Icon, Exec, and SHA-256.

    - Uses O_NONBLOCK | O_NOFOLLOW + fstat(S_ISREG) so FIFOs/devices never hang.
    - Rejects files > 64 KB, forbidden control/bidi characters, and multiple Exec lines.
    - Splits strictly on '\\n' (matching GLib line parsing without Unicode line-break tricks).
    """
    result: dict[str, Any] = {
        "valid": False,
        "error": "Invalid shortcut file",
        "displayName": "",
        "iconName": "",
        "execLine": "",
        "type": "",
        "url": "",
        "workDir": "",
        "hidden": "",
        "sha256": "",
    }
    fd = -1
    try:
        lst = os.lstat(str(path))
        if not stat.S_ISREG(lst.st_mode):
            result["error"] = "Shortcut is not a regular file"
            return result
        if lst.st_size > MAX_DESKTOP_FILE_BYTES:
            result["error"] = "Shortcut file exceeds 64 KB limit"
            return result
        flags = os.O_RDONLY | getattr(os, "O_NONBLOCK", 0) | getattr(os, "O_NOFOLLOW", 0)
        fd = os.open(str(path), flags)
        fst = os.fstat(fd)
        if not stat.S_ISREG(fst.st_mode):
            result["error"] = "Shortcut is not a regular file"
            return result
        if fst.st_size > MAX_DESKTOP_FILE_BYTES:
            result["error"] = "Shortcut file exceeds 64 KB limit"
            return result
        chunks: list[bytes] = []
        total = 0
        while True:
            chunk = os.read(fd, 8192)
            if not chunk:
                break
            total += len(chunk)
            if total > MAX_DESKTOP_FILE_BYTES:
                result["error"] = "Shortcut file exceeds 64 KB limit"
                return result
            chunks.append(chunk)
        raw = b"".join(chunks)
        digest = hashlib.sha256(raw).hexdigest()
        try:
            text = raw.decode("utf-8")
        except UnicodeDecodeError:
            result["error"] = "Shortcut file is not valid UTF-8"
            return result
        if _has_forbidden_control_chars(text):
            result["error"] = "Shortcut contains forbidden control characters"
            return result

        display_name = ""
        icon_name = ""
        exec_lines: list[str] = []
        once: dict[str, str] = {}
        in_entry = False
        # Split strictly on '\n' only so GLib and our parser see identical lines.
        for raw_line in text.split("\n"):
            line = raw_line.strip(" \t")
            if not line or line.startswith("#"):
                continue
            if line.startswith("[") and line.endswith("]"):
                in_entry = line == "[Desktop Entry]"
                continue
            if not in_entry or "=" not in line:
                continue
            key, value = line.split("=", 1)
            key = key.strip(" \t")
            value = value.strip(" \t")
            if key == "Name" and not display_name:
                display_name = value
            elif key == "Icon" and not icon_name:
                icon_name = value
            elif key == "Exec":
                exec_lines.append(value)
            elif key in ("Type", "URL", "Path", "DBusActivatable"):
                if key in once:
                    result["error"] = f"Refusing shortcut with multiple {key} entries"
                    return result
                once[key] = value

        if len(exec_lines) > 1:
            result["error"] = "Refusing shortcut with multiple Exec entries"
            return result

        result["valid"] = True
        result["error"] = ""
        result["displayName"] = display_name
        result["iconName"] = icon_name
        result["execLine"] = exec_lines[0] if exec_lines else ""
        result["type"] = once.get("Type", "")
        result["url"] = once.get("URL", "")
        result["workDir"] = once.get("Path", "")
        # %c, %k and %i put text into the command that the question cannot show, and a
        # D-Bus shortcut starts something else than its command
        codes = re.findall(r"%(.)", result["execLine"])
        if any(c in "cki" for c in codes):
            result["hidden"] = "Shortcut adds hidden text to its command (%c, %k or %i)"
        elif once.get("DBusActivatable", "").lower() in ("true", "1"):
            result["hidden"] = "Shortcut does not start the command it shows"
        result["sha256"] = digest
        return result
    except OSError as exc:
        result["error"] = str(exc)
        return result
    finally:
        if fd >= 0:
            try:
                os.close(fd)
            except OSError:
                pass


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
        info = _inspect_desktop_shortcut(target)
        if not info["valid"]:
            return {"ok": False, "error": str(info["error"] or "Invalid shortcut file")}
        if info["type"] == "Link":
            if not WEB_ADDRESS.fullmatch(info["url"]):
                return {"ok": False, "error": "Shortcut does not lead to a web address"}
            return _open_with_default_app(info["url"])
        if lst.st_mode & 0o111:
            return _launch_desktop_file(abs_target)
        if info["hidden"]:
            return {"ok": False, "error": str(info["hidden"])}
        if not info["execLine"]:
            return {"ok": False, "error": "Shortcut has no Exec command"}
        return {
            "ok": False,
            "needsTrust": True,
            "path": abs_target,
            "name": target.name,
            "displayName": str(info["displayName"] or target.name),
            "execPreview": str(info["execLine"]),
            "workDir": str(info["workDir"]),
            "sha256": str(info["sha256"]),
            "error": "Shortcut is not marked executable",
        }

    if not as_text and stat.S_ISREG(lst.st_mode) and not app_choices(abs_target)["apps"]:
        return {"ok": False, "needsApp": True, "path": abs_target, "error": "No application opens this type of file"}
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

    info = _inspect_desktop_shortcut(target)
    if not info["valid"]:
        return {"ok": False, "error": str(info["error"] or "Invalid shortcut file")}
    if info["hidden"]:
        return {"ok": False, "error": str(info["hidden"])}
    if info["execLine"] != expected_exec or info["sha256"] != expected_sha256:
        return {"ok": False, "error": "Shortcut changed after prompt; launch cancelled"}

    fd = -1
    try:
        flags = os.O_RDONLY | getattr(os, "O_NONBLOCK", 0) | getattr(os, "O_NOFOLLOW", 0)
        fd = os.open(abs_target, flags)
        fst = os.fstat(fd)
        if not stat.S_ISREG(fst.st_mode) or fst.st_size > MAX_DESKTOP_FILE_BYTES:
            return {"ok": False, "error": "Target is not a regular shortcut file"}
        raw = os.read(fd, MAX_DESKTOP_FILE_BYTES + 1)
        if len(raw) > MAX_DESKTOP_FILE_BYTES or hashlib.sha256(raw).hexdigest() != expected_sha256:
            return {"ok": False, "error": "Shortcut changed after prompt; launch cancelled"}
        os.fchmod(fd, stat.S_IMODE(fst.st_mode) | 0o100)
    except OSError as exc:
        return {"ok": False, "error": str(exc)}
    finally:
        if fd >= 0:
            try:
                os.close(fd)
            except OSError:
                pass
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


def _application_dirs() -> list[Path]:
    dirs = os.environ.get("XDG_DATA_DIRS", "").strip() or "/usr/local/share:/usr/share"
    return [Path(d) / "applications" for d in [hooks.xdg("DATA"), *dirs.split(":")] if d]


def _app_file(app_id: str) -> Path | None:
    if not APP_ID.fullmatch(app_id):
        return None
    return next((d / app_id for d in _application_dirs() if (d / app_id).is_file()), None)


def _app_entry(app_id: str) -> dict[str, str] | None:
    path = _app_file(app_id)
    if path is None:
        return None
    keys: dict[str, str] = {}
    try:
        for line in path.read_text(encoding="utf-8", errors="replace").split("\n"):
            if line.startswith("["):
                if keys:
                    break
                continue
            key, sep, value = line.partition("=")
            if sep:
                keys.setdefault(key.strip(), value.strip())
    except OSError:
        return None
    if keys.get("Type") != "Application" or keys.get("Hidden") == "true" or not keys.get("Exec"):
        return None
    lang = (os.environ.get("LC_ALL") or os.environ.get("LC_MESSAGES") or os.environ.get("LANG") or "").split(".")[0]
    name = keys.get(f"Name[{lang}]") or keys.get(f"Name[{lang.split('_')[0]}]") or keys.get("Name", app_id)
    return {"id": app_id, "name": name, "icon": keys.get("Icon", ""), "listed": keys.get("NoDisplay") != "true",
            "files": bool(re.search(r"%[fFuU]", keys["Exec"]))}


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
    """Applications for a file, the default one first, and all others that take files."""
    mime = _mime_of(target)
    mimes = [mime] + (["text/plain"] if mime.startswith("text/") and mime != "text/plain" else [])
    lists = [hooks.xdg("CONFIG") / "mimeapps.list"] + [d / "mimeapps.list" for d in _application_dirs()]
    ids: list[str] = []
    for section in ("Default Applications", "Added Associations"):
        for m in mimes:
            for f in lists:
                ids += _ini_lists(f, section).get(m, [])
    for m in mimes:
        for d in _application_dirs():
            ids += _ini_lists(d / "mimeinfo.cache", "MIME Cache").get(m, [])
    removed = _ini_lists(lists[0], "Removed Associations").get(mime, [])
    apps = [e for e in (_app_entry(i) for i in dict.fromkeys(ids) if i not in removed) if e]
    # The same program often has several entries; one row per name is enough
    seen: set[str] = set()
    apps = [a for a in apps if not (a["name"] in seen or seen.add(a["name"]))]
    known, names = {a["id"] for a in apps}, {a["name"] for a in apps}
    every = {f.name for d in _application_dirs() if d.is_dir() for f in d.glob("*.desktop")}
    others = [e for e in (_app_entry(i) for i in every - known) if e and e["listed"] and e["files"] and e["name"] not in names]
    others.sort(key=lambda e: e["name"].lower())
    return {"ok": True, "path": target, "mime": mime, "apps": apps[:12], "others": others}


def cmd_open_with_list(path: str) -> dict[str, Any]:
    return app_choices(str(_existing_children((path,))[0]))


def cmd_open_with(path: str, app_id: str, always: str = "") -> dict[str, Any]:
    target = str(_existing_children((path,))[0])
    app = _app_file(app_id)
    if app is None or not shutil.which("gio"):
        return {"ok": False, "error": "Application not found"}
    if always == "always":
        subprocess.run(["gio", "mime", _mime_of(target), app_id], **QUIET, timeout=5, check=False)
    _spawn_detached(["gio", "launch", str(app), target])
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
        if res.get("ok") and (cmd.startswith("new-") or cmd in ("link", "paste-links", "compress")):
            for made in res.get("created", [res]):
                _did("trash", made["path"])
        if DONE["steps"] and cmd != "undo":
            _change_undo(lambda log: log.append(DONE))
    except (OSError, KeyError):
        pass  # the action itself is done; only its undo is missing

    print(json.dumps(res, ensure_ascii=False))
    return 0 if res.get("ok") else 1


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
