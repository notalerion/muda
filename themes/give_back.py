# SPDX-License-Identifier: GPL-3.0-or-later
# New: chezmoi and stow own whole files; here single keys are ours and the rest of the file is the user's
"""What Muda sets in files and settings of the user, and the way back.

theme-backup.json has for each key what was there (`old`) and what we wrote (`ours`). It is written before anything is
touched, with the value of before and the new one as ours, and once more after it, with the new one alone: a kill at any
moment loses nothing. A value that is not ours is the choice of the user: it stays, or becomes the new `old` when we set the
key. To want nothing gives everything back.
"""
from __future__ import annotations

import contextlib
import json
import operator
import os
import shutil
import subprocess
import sys
from collections.abc import Callable, Iterable, Sequence
from pathlib import Path
from typing import Any, NamedTuple

sys.path.append(str(Path(__file__).resolve().parent.parent / "modules"))
import hooks  # noqa: E402
import ini  # noqa: E402

BACKUP = "theme-backup.json"
ABSENT = {"__muda_absent__": True}
WHOLE = "whole file"

Records = dict[Any, dict[str, Any]]
Runner = Callable[[Sequence[str]], tuple[int, str]]


def run(argv: Sequence[str]) -> tuple[int, str]:
    try:
        done = subprocess.run(argv, capture_output=True, text=True, timeout=3, check=False)
        return done.returncode, (done.stdout if done.returncode == 0 else done.stderr or done.stdout).strip()
    except (OSError, subprocess.SubprocessError) as error:
        return 127, str(error)


def settle(records: Records, wanted: dict, now: dict, same: Callable[[Any, Any], bool] = operator.eq) -> tuple[Records, Records, dict]:
    """The records for the time of writing, those for afterwards, and what is to be written"""
    kept = {key: record for key, record in records.items() if any(same(now[key], each) for each in record["ours"])}
    pending, final = dict(kept), {}
    for key, new in wanted.items():
        old, ours = (kept[key]["old"], kept[key]["ours"]) if key in kept else (now[key], [])
        pending[key] = {"old": old, "ours": ours if new in ours else [*ours, new]}
        final[key] = {"old": old, "ours": [new]}
    return pending, final, {**{key: record["old"] for key, record in kept.items()}, **wanted}


class Ini:
    wanted = staticmethod(ini.flat)

    @staticmethod
    def records(entry: dict[str, Any]) -> Records:
        return ini.flat(entry["keys"])

    @staticmethod
    def entry(records: Records) -> dict[str, Any]:
        return {"keys": ini.nested(records)}

    @staticmethod
    def now(text: str | None, keys: Iterable[tuple[str, str]]) -> dict:
        there = ini.read(text or "")
        return {(section, key): there.get(section, {}).get(key) for section, key in keys}

    @staticmethod
    def patched(text: str | None, changes: dict) -> str:
        return ini.patched(text or "", changes)


class Json:
    """Keys are paths with dots"""

    wanted = staticmethod(dict)

    @staticmethod
    def records(entry: dict[str, Any]) -> Records:
        return entry["keys"]

    @staticmethod
    def entry(records: Records) -> dict[str, Any]:
        return {"keys": records}

    @staticmethod
    def load(text: str | None) -> dict[str, Any]:
        with contextlib.suppress(ValueError):
            data = json.loads("{}" if text is None else text)
            if isinstance(data, dict):
                return data
        raise ValueError("existing file is not a valid JSON object")

    @staticmethod
    def now(text: str | None, keys: Iterable[str]) -> dict:
        def value(at: Any, path: str) -> Any:
            for part in path.split("."):
                if not isinstance(at, dict) or part not in at:
                    return ABSENT
                at = at[part]
            return at

        data = Json.load(text)
        return {key: value(data, key) for key in keys}

    @staticmethod
    def put(at: dict[str, Any], path: list[str], value: Any) -> None:
        head, *rest = path
        if rest:
            below = at[head] if isinstance(at.get(head), dict) else {}
            Json.put(below, rest, value)
            if below or value != ABSENT:
                at[head] = below
            else:
                at.pop(head, None)
        elif value == ABSENT:
            at.pop(head, None)
        else:
            at[head] = value

    @staticmethod
    def patched(text: str | None, changes: dict) -> str:
        data = Json.load(text)
        for key, value in changes.items():
            Json.put(data, key.split("."), value)
        return text if text is not None and data == Json.load(text) else json.dumps(data, indent=2, ensure_ascii=False) + "\n"


class Whole:
    """A file that is ours from the first letter to the last, or not at all"""

    @staticmethod
    def wanted(content: str | None) -> dict:
        return {WHOLE: content} if content else {}

    @staticmethod
    def records(entry: dict[str, Any]) -> Records:
        return {WHOLE: {"old": entry["old_content"], "ours": entry["ours_content"]}}

    @staticmethod
    def entry(records: Records) -> dict[str, Any]:
        record = records[WHOLE]
        return {"existed": record["old"] is not None, "old_content": record["old"], "ours_content": record["ours"]}

    @staticmethod
    def now(text: str | None, keys: Iterable[str]) -> dict:
        return dict.fromkeys(keys, text)

    @staticmethod
    def patched(text: str | None, changes: dict) -> str | None:
        return changes[WHOLE]


KINDS = {"ini": Ini, "json": Json, "css": Whole}


class Step(NamedTuple):
    path: Path
    content: str | None
    folder_is_ours: bool


def plan_file(kind: Any, folder: Path, name: str, entry: dict[str, Any] | None, target: Any) -> tuple[dict | None, dict | None, Step | None]:
    hooks.refuse_links(folder, name)
    path = folder / name
    text = hooks.read(path) if path.is_file() else None
    records, wanted = kind.records(entry) if entry else {}, kind.wanted(target or {})
    pending, final, changes = settle(records, wanted, kind.now(text, {**records, **wanted}))
    first = entry or {"existed": text is not None, "parent_existed": path.parent.exists()}
    content = kind.patched(text, changes) if changes else text
    if not first["existed"] and (content or "").strip() in ("", "{}"):
        content = None
    step = Step(path, content, not first["parent_existed"]) if content is None or content != text else None
    return *({**first, **kind.entry(each)} if each else None for each in (pending, final)), step


def write_files(steps: Iterable[Step]) -> None:
    emptied = set()
    for path, content, folder_is_ours in steps:
        if content is not None:
            hooks.write(path, content)
            continue
        path.unlink(missing_ok=True)
        if folder_is_ours:
            emptied.add(path.parent)
    for folder in sorted(emptied, key=lambda each: len(each.parts), reverse=True):
        with contextlib.suppress(OSError):
            folder.rmdir()


def bare(value: Any) -> str:
    """As gsettings takes it: it answers with quotes"""
    return str(value).strip().strip("'\"")


def alike(one: Any, other: Any) -> bool:
    return bare(one) == bare(other)


def settings_now(keys: Iterable[str], run: Runner) -> dict[str, str]:
    """`schema:key` as gsettings has it, asked once for each schema; a key it does not know is missing"""
    known: dict[str, str] = {}
    for schema in dict.fromkeys(key.split(":")[0] for key in keys):
        lines = [line.split(" ", 2) for line in run(["gsettings", "list-recursively", schema])[1].splitlines()]
        known.update((f"{line[0]}:{line[1]}", line[2]) for line in lines if len(line) == 3)
    for key in keys:
        if key not in known:
            code, value = run(["gsettings", "get", *key.split(":")])
            if code == 0 and value:
                known[key] = value
    return {key: known[key] for key in keys if key in known}


def load(path: Path, folder: Path) -> dict[str, Any]:
    if not path.exists():
        return {"version": 2, "config_dir": str(folder), **{bucket: {} for bucket in (*KINDS, "gsettings")}}
    backup = hooks.read_json(path)
    if backup is None or backup.get("version") != 2 or not all(isinstance(backup.get(bucket), dict) for bucket in (*KINDS, "gsettings")):
        raise ValueError(f"corrupt or unsupported backup file {path}; refusing to overwrite")
    if backup.get("config_dir", str(folder)) != str(folder):
        raise ValueError(f"backup in {path} belongs to {backup['config_dir']!r}, not {str(folder)!r}")
    return backup


def save(path: Path, backup: dict[str, Any]) -> None:
    """ASCII only: what was no UTF-8 in a file of the user stays the same byte"""
    hooks.write(path, json.dumps(backup, indent=2, sort_keys=True) + "\n")


def before(folder: Path, state: Path, name: str, usual: dict[tuple[str, str], str]) -> list[str]:
    """What the user has in an ini file under our values, else the usual one"""
    entry, path = load(state / BACKUP, folder)["ini"].get(name), folder / name
    records = Ini.records(entry) if entry else {}
    now = Ini.now(hooks.read(path) if path.is_file() else None, usual)
    theirs = {key: records[key]["old"] if key in records and value in records[key]["ours"] else value for key, value in now.items()}
    return [theirs[key] if isinstance(theirs[key], str) and theirs[key] else fallback for key, fallback in usual.items()]


def set_all(folder: Path, state: Path, files: dict[str, dict[str, Any]], settings: dict[str, str] | None, run: Runner = run) -> tuple[list[str], dict[str, str]]:
    """Files as {"ini" | "json" | "css": {name: what is wanted in it}}, settings as {"schema:key": value} or None: not now.
    Gives warnings and the settings that were set or given back. What cannot be given back now stays in the backup"""
    path, warnings, steps = state / BACKUP, [], []
    backup = load(path, folder)
    pending, final = dict(backup), dict(backup)
    for bucket, kind in KINDS.items():
        entries, targets = backup[bucket], files.get(bucket, {})
        pending[bucket], final[bucket] = {}, {}
        for name in dict.fromkeys([*entries, *targets]):
            try:
                before, after, step = plan_file(kind, folder, name, entries.get(name), targets.get(name))
            except ValueError as why:
                warnings.append(f"skipping {name}: {why}")
                before, after, step = entries.get(name), entries.get(name), None
            pending[bucket].update({name: before} if before else {})
            final[bucket].update({name: after} if after else {})
            steps += [step] if step else []

    changed: dict[str, str] = {}
    now: dict[str, str] = {}
    if settings is not None and os.environ.get("DBUS_SESSION_BUS_ADDRESS") and shutil.which("gsettings"):
        records = backup["gsettings"]
        now = settings_now({**records, **settings}, run)
        warnings += [f"gsettings has no {key}" for key in settings if key not in now]
        lost = {key: record for key, record in records.items() if key not in now}
        before, after, changed = settle(
            {key: record for key, record in records.items() if key in now}, {key: value for key, value in settings.items() if key in now}, now, alike)
        pending["gsettings"], final["gsettings"] = {**lost, **before}, {**lost, **after}

    if any(pending[bucket] for bucket in (*KINDS, "gsettings")):
        save(path, pending)
    write_files(steps)
    for key, value in changed.items():
        if not alike(now[key], value):
            code, answer = run(["gsettings", "set", *key.split(":"), value])
            if code != 0:
                warnings.append(f"gsettings set {key}: {answer}")
    if any(final[bucket] for bucket in (*KINDS, "gsettings")):
        save(path, final)
    else:
        path.unlink(missing_ok=True)
    return warnings, changed
