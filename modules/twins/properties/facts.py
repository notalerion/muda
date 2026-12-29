#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""What the Properties window shows and changes.

  facts.py info PATHS...          one JSON object: names, dates, rights, details
  facts.py size PATHS...          counts, one JSON line now and then, the last one with "done"
  facts.py apps PATH              programs for "Change..."
  facts.py default PATH APP       makes APP the program for files of this kind
  facts.py apply                  changes from standard input: {"items": [{path, dev, ino}], "set": {...}}

Rules: links are never followed, nothing is overwritten, and a change is refused when the file is no
longer the one the window was opened for. Rights are changed on the opened file, not by its name.
"""

from __future__ import annotations

import grp
import importlib.machinery
import importlib.util
import json
import os
import pwd
import re
import shutil
import stat
import subprocess
import sys
import time
from pathlib import Path
from typing import Any

HERE = Path(os.path.realpath(__file__)).parent
MANY = 200  # more files than this are counted, not listed one by one


def _helper() -> Any:
    """tools/desktop-files knows applications, kinds of files and renaming without overwriting."""
    path = str(HERE.parents[2] / "tools" / "desktop-files")
    sys.dont_write_bytecode = True
    loader = importlib.machinery.SourceFileLoader("desktop_files", path)
    module = importlib.util.module_from_spec(importlib.util.spec_from_loader("desktop_files", loader))
    loader.exec_module(module)
    return module


def _run(*argv: str, seconds: float = 4) -> str:
    try:
        return subprocess.run(argv, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                              text=True, errors="replace", timeout=seconds, check=False).stdout
    except (OSError, subprocess.SubprocessError):
        return ""


def _user(uid: int) -> str:
    try:
        return pwd.getpwuid(uid).pw_name
    except KeyError:
        return str(uid)


def _group(gid: int) -> str:
    try:
        return grp.getgrgid(gid).gr_name
    except KeyError:
        return str(gid)


def _mounts() -> dict[str, tuple[str, str]]:
    """Folder: (kind of file system, device)."""
    out = {}
    try:
        for line in Path("/proc/self/mountinfo").read_text().splitlines():
            left, _, right = line.partition(" - ")
            folder = re.sub(r"\\([0-7]{3})", lambda m: chr(int(m[1], 8)), left.split()[4])
            out[folder] = (right.split()[0], right.split()[1])
    except (OSError, IndexError):
        pass
    return out


def _media(path: str) -> dict[str, Any]:
    """Size, length and tags of pictures, music and films, if ffprobe is there."""
    if not shutil.which("ffprobe"):
        return {}
    try:
        data = json.loads(_run("ffprobe", "-v", "quiet", "-protocol_whitelist", "file", "-of", "json",
                               "-show_format", "-show_streams", "file:" + path) or "{}")
    except ValueError:
        return {}
    out: dict[str, Any] = {}
    form = data.get("format", {})
    out["tags"] = {str(k).lower(): str(v)[:300] for k, v in form.get("tags", {}).items()}
    out["seconds"] = float(form.get("duration") or 0)
    out["bits"] = int(form.get("bit_rate") or 0)
    for s in data.get("streams", []):
        if s.get("codec_type") == "video" and "width" not in out:
            out["width"], out["height"] = s.get("width"), s.get("height")
            top, _, low = str(s.get("avg_frame_rate", "0/1")).partition("/")
            out["frames"] = round(int(top or 0) / int(low or 1), 2) if low and int(low) else 0
        elif s.get("codec_type") == "audio" and "rate" not in out:
            out["rate"], out["channels"] = int(s.get("sample_rate") or 0), int(s.get("channels") or 0)
    return out


def _older(path: str, mounts: dict[str, tuple[str, str]]) -> list[dict[str, Any]]:
    """The same file in the snapshots of snapper, as far as the user may read them."""
    root = max((m for m in mounts if path == m or path.startswith(m.rstrip("/") + "/")), key=len, default="/")
    out: list[dict[str, Any]] = []
    try:
        numbers = sorted((n for n in os.listdir(os.path.join(root, ".snapshots")) if n.isdigit()), key=int, reverse=True)
    except OSError:
        return out
    seen = set()
    for n in numbers[:MANY]:
        old = os.path.join(root, ".snapshots", n, "snapshot", os.path.relpath(path, root))
        try:
            st = os.lstat(old)
        except OSError:
            continue
        if (st.st_mtime, st.st_size) not in seen:
            seen.add((st.st_mtime, st.st_size))
            out.append({"path": old, "modified": st.st_mtime})
    return out


def _one(path: str) -> dict[str, Any]:
    st = os.lstat(path)
    mode = st.st_mode
    is_link, is_dir = stat.S_ISLNK(mode), stat.S_ISDIR(mode)
    name = os.path.basename(path) or "/"
    return {
        "path": path, "name": name, "folder": os.path.dirname(path), "dev": st.st_dev, "ino": st.st_ino,
        "kind": "folder" if is_dir else "file", "link": os.readlink(path) if is_link else "",
        "ext": "" if is_dir else os.path.splitext(name.lstrip("."))[1][1:].lower(),
        "mode": stat.S_IMODE(mode), "bytes": st.st_size, "modified": st.st_mtime, "accessed": st.st_atime,
        "owner": _user(st.st_uid), "group": _group(st.st_gid), "hidden": name.startswith("."),
        "readonly": not mode & 0o200, "mine": st.st_uid == os.geteuid() or os.geteuid() == 0,
        "movable": os.access(os.path.dirname(path), os.W_OK | os.X_OK) and path != "/",
    }


def info(paths: list[str]) -> dict[str, Any]:
    tools = _helper()
    # app:ID.desktop is an installed program, from Start or the taskbar
    paths = [str(tools._app_file(p[4:]) or "") if p.startswith("app:") else p for p in paths]
    if not all(paths):
        raise ValueError("Application not found")
    items = [_one(p) for p in paths[:MANY]]
    res: dict[str, Any] = {"ok": True, "items": items, "count": len(paths), "paths": paths}
    if len(items) != 1:
        return res
    item = items[0]
    path = item["path"]
    item["created"] = float(_run("stat", "-c", "%W", "--", path).strip() or 0)
    answer = _run("gio", "info", "-n", "-a", "standard::content-type,standard::icon", path)
    mime = re.search(r"content-type: (\S+)", answer)
    item["mime"] = mime[1] if mime else ""
    icons = re.search(r"standard::icon: (.+)", answer)
    item["icons"] = [i.strip() for i in icons[1].split(",")] if icons else []
    mounts = _mounts()
    if item["kind"] == "folder" and path in mounts:
        use = os.statvfs(path)
        device = mounts[path][1]
        item["kind"] = "drive"
        item["drive"] = {
            "system": mounts[path][0], "device": device, "all": use.f_blocks * use.f_frsize,
            "free": use.f_bavail * use.f_frsize, "used": (use.f_blocks - use.f_bfree) * use.f_frsize,
            "label": _run("lsblk", "-no", "LABEL", device).split("\n")[0].strip() if device.startswith("/dev/") else "",
        }
    elif item["ext"] == "desktop" and not item["link"] or item["link"].endswith(".desktop"):
        entry = tools._inspect_desktop_shortcut(Path(os.path.realpath(path)))
        if entry["valid"]:
            item["app"] = {"name": entry["displayName"], "icon": entry["iconName"], "exec": entry["execLine"],
                           "file": os.path.realpath(path)}
    elif item["kind"] == "file" and not item["link"]:
        ids = tools.app_choices(path)
        item["opens"] = ids["apps"][0] if ids["apps"] else None
        if item["mime"].split("/")[0] in ("image", "audio", "video"):
            item["media"] = _media(path)
    item["older"] = _older(path, mounts)
    item["groups"] = sorted({_group(g) for g in {os.getegid(), *os.getgroups()}} | {item["group"]})
    return res


def size(paths: list[str]) -> None:
    total = {"files": 0, "folders": 0, "bytes": 0, "disk": 0}
    told = time.monotonic()
    todo = [(p, None) for p in paths]
    first = set(paths)
    while todo:
        path, dev = todo.pop()
        try:
            st = os.lstat(path)
            if stat.S_ISDIR(st.st_mode):
                # What is mounted inside is another drive
                if dev is not None and st.st_dev != dev:
                    continue
                total["folders"] += path not in first
                total["disk"] += st.st_blocks * 512
                todo += [(os.path.join(path, n), st.st_dev) for n in os.listdir(path)]
            else:
                total["files"] += path not in first
                total["bytes"] += st.st_size
                total["disk"] += st.st_blocks * 512
        except OSError:
            continue
        if time.monotonic() - told > 0.25:
            told = time.monotonic()
            print(json.dumps(total), flush=True)
    print(json.dumps({**total, "done": True}), flush=True)


def _chmod(path: str, change: Any, same: tuple[int, int] | None = None, folders: bool = True) -> None:
    """New rights for the file itself: opened without following a link, compared, then changed."""
    fd = os.open(path, os.O_PATH | os.O_NOFOLLOW | os.O_CLOEXEC)
    try:
        st = os.fstat(fd)
        if same and (st.st_dev, st.st_ino) != same:
            raise ValueError("The file has changed in the meantime")
        if stat.S_ISREG(st.st_mode) or folders and stat.S_ISDIR(st.st_mode):
            old = stat.S_IMODE(st.st_mode)
            if change(old) != old:
                os.chmod(f"/proc/self/fd/{fd}", change(old))
    finally:
        os.close(fd)


def apply() -> dict[str, Any]:
    order = json.loads(sys.stdin.readline())
    new = order["set"]
    items = order["items"]
    made = []
    for item in items:
        path, same = str(item["path"]), (int(item["dev"]), int(item["ino"]))
        st = os.lstat(path)
        if not os.path.isabs(path) or (st.st_dev, st.st_ino) != same:
            raise ValueError("The file has changed in the meantime")
        if "group" in new:
            gid = grp.getgrnam(str(new["group"])).gr_gid
            fd = os.open(path, os.O_PATH | os.O_NOFOLLOW | os.O_CLOEXEC)
            try:
                now = os.fstat(fd)
                if (now.st_dev, now.st_ino) != same:
                    raise ValueError("The file has changed in the meantime")
                os.chown(f"/proc/self/fd/{fd}", -1, gid)
            finally:
                os.close(fd)
        if "mode" in new:
            bits = int(new["mode"]) & 0o777  # special bits stay as they are, in _chmod
            _chmod(path, lambda old: old & 0o7000 | bits, same)
        if "readonly" in new:
            def writable(old: int) -> int:
                return old & ~0o222 if new["readonly"] else old | 0o200
            if stat.S_ISDIR(st.st_mode):
                # As in Windows: for a folder it means the files in it
                for base, folders, files in os.walk(path, followlinks=False):
                    folders[:] = [d for d in folders if not os.path.ismount(os.path.join(base, d))]
                    for f in files:
                        try:
                            _chmod(os.path.join(base, f), writable, folders=False)
                        except OSError:
                            pass
            else:
                _chmod(path, writable, same)
        old = os.path.basename(path)
        name = str(new.get("name", old))
        if "hidden" in new:  # hidden is a dot in front of the name
            name = "." + name.lstrip(".") if new["hidden"] else name.lstrip(".")
        if name != old:
            tools = _helper()
            to = os.path.join(os.path.dirname(path), tools.validate_name(name))
            tools._rename_noreplace(path, to)
            path = to
        made.append(path)
    return {"ok": True, "paths": made}


def main(argv: list[str]) -> int:
    try:
        cmd, args = argv[1], argv[2:]
        if cmd == "size":
            size(args)
            return 0
        if cmd == "info":
            res = info(args)
        elif cmd == "apps":
            res = _helper().app_choices(args[0])
        elif cmd == "default":
            tools = _helper()
            if tools._app_file(args[1]) is None:
                raise ValueError("Application not found")
            done = subprocess.run(["gio", "mime", tools._mime_of(args[0]), args[1]], stdin=subprocess.DEVNULL,
                                  stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=5, check=False)
            res = {"ok": done.returncode == 0}
        elif cmd == "apply":
            res = apply()
        else:
            raise ValueError("Unknown command")
    except Exception as exc:  # the window shows it
        res = {"ok": False, "error": getattr(exc, "strerror", None) or str(exc)}
    print(json.dumps(res))
    return 0 if res["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
