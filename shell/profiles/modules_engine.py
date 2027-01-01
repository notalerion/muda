#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Modules: found, checked, put on and taken off. The contract is docs/MODULES.md.

For ModuleManager.qml, Settings, bin/muda and `muda doctor`, which runs without the shell. Takes nothing from modules/:
that folder may be another one, or missing.
"""

from __future__ import annotations

import argparse
import contextlib
import fcntl
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time
from collections.abc import Callable, Iterator
from pathlib import Path, PurePosixPath
from typing import Any, NamedTuple

Module = dict[str, Any]
Record = dict[str, Any]
State = dict[str, Any]
Answer = dict[str, Any]

FORMAT = 1
STATE_PARTS = ("enabled", "disabled", "settings")
NAME_RE = re.compile(r"^[a-zA-Z0-9_-]+$")
SETTING_KEY_RE = re.compile(r"^[a-zA-Z0-9_-]+(?:\.[a-zA-Z0-9_-]+)*$")
MANIFEST_KEYS = {"format", "name", "description", "provides", "needs", "userFiles", "settings", "hooks", "independent"}
HOOK_KEYS = {"apply", "undo", "check"}
SETTING_KEYS = {"key", "type", "default", "label", "description", "min", "max", "step", "unit", "choices", "profileOverride"}


class Broken(ValueError):
    """What is wrong with a manifest"""


class Refused(Exception):
    """Why a change is not made; `more` goes into the answer"""

    def __init__(self, error: str, **more: Any) -> None:
        super().__init__(error)
        self.more = more


class Worn(NamedTuple):
    profile: str = ""
    mode: str = "dark"
    tokens: dict[str, Any] | None = None
    extends: str = ""

    @property
    def styles(self) -> list[str]:
        """The worn style, then the one it extends. "default" is Caelestia without a style, so it is none of them"""
        return [name for name in dict.fromkeys((self.profile, self.extends)) if name not in ("", "default")]

    @property
    def fallback(self) -> str:
        return next((name for name in self.styles if name != self.profile), "")


def folder_of(variable: str, usual: Callable[[], Path]) -> Path:
    named = os.environ.get(variable, "").strip()
    return Path(named) if named else usual()


def repo_root() -> Path:
    return folder_of("MUDA_REPO_ROOT", lambda: Path(__file__).resolve().parents[2])


def shipped_modules_dir() -> Path:
    return folder_of("MUDA_MODULES_ROOT", lambda: repo_root() / "modules")


def plugins_dir() -> Path:
    return folder_of("MUDA_PLUGINS_DIR", lambda: repo_root() / "build" / "plugins")


def user_config_dir() -> Path:
    return folder_of("MUDA_USER_DIR", lambda: folder_of("XDG_CONFIG_HOME", lambda: Path.home() / ".config") / "muda")


def user_modules_dir() -> Path:
    return user_config_dir() / "modules"


def state_dir() -> Path:
    return folder_of("MUDA_STATE_DIR", lambda: folder_of("XDG_STATE_HOME", lambda: Path.home() / ".local" / "state") / "muda")


def state_file_path() -> Path:
    return user_config_dir() / "modules.json"


def hook_timeout() -> float:
    with contextlib.suppress(ValueError):
        seconds = float(os.environ.get("MUDA_MODULE_HOOK_TIMEOUT", ""))
        if seconds > 0:
            return seconds
    return 10.0


def write_whole(path: Path, content: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    handle, fresh = tempfile.mkstemp(prefix=f".{path.name}.", dir=path.parent)
    try:
        with os.fdopen(handle, "w", encoding="utf-8") as out:
            out.write(content)
            out.flush()
            os.fsync(out.fileno())
        os.replace(fresh, path)
    except BaseException:
        with contextlib.suppress(OSError):
            os.unlink(fresh)
        raise


@contextlib.contextmanager
def engine_lock() -> Iterator[None]:
    folder = state_dir()
    folder.mkdir(parents=True, exist_ok=True)
    with open(folder / "modules.lock", "a", encoding="utf-8") as handle:
        fcntl.flock(handle, fcntl.LOCK_EX)
        yield


def dict_of(value: Any) -> dict[str, Any]:
    return value if isinstance(value, dict) else {}


def list_of(value: Any) -> list[Any]:
    return value if isinstance(value, list) else []


def is_whole(value: Any) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)


def is_number(value: Any) -> bool:
    return is_whole(value) or isinstance(value, float)


def is_text(value: Any) -> bool:
    return isinstance(value, str) and value.strip() != ""


def state_from(raw: Any) -> State:
    """The content of modules.json in our shape; one that is not ours to read is a ValueError"""
    if not isinstance(raw, dict):
        raise ValueError("modules.json root must be a JSON object")
    if not is_whole(raw.get("format")):
        raise ValueError("modules.json missing valid integer 'format'")
    if raw["format"] != FORMAT:
        raise ValueError(f"modules.json has unsupported format {raw['format']} (supported: {FORMAT})")
    if not all(isinstance(raw.get(part, {}), dict) for part in STATE_PARTS):
        raise ValueError("modules.json 'enabled', 'disabled', and 'settings' must be objects")
    return {
        "format": FORMAT,
        "enabled": {
            name: {**record, "source": str(record.get("source", "")), "consentedPaths": [p for p in list_of(record.get("consentedPaths")) if isinstance(p, str)]}
            for name, record in raw.get("enabled", {}).items()
            if isinstance(record, dict)
        },
        "disabled": raw.get("disabled", {}),
        "settings": {
            name: {
                **stored,
                "values": dict_of(stored.get("values")),
                "profileOverrides": {p: v for p, v in dict_of(stored.get("profileOverrides")).items() if isinstance(v, dict)},
            }
            for name, stored in raw.get("settings", {}).items()
            if isinstance(stored, dict)
        },
    }


def move_aside(path: Path) -> Path:
    stamp = f"{path.name}.damaged.{time.strftime('%Y%m%d-%H%M%S')}"
    aside, count = path.with_name(stamp), 0
    while aside.exists():
        count += 1
        aside = path.with_name(f"{stamp}.{count}")
    os.replace(path, aside)
    return aside


def load_state(quarantine: bool = False) -> tuple[State, list[str]]:
    """The state and its warnings. A damaged or newer file is never written over: `quarantine` moves it aside"""
    path = state_file_path()
    nothing_yet = state_from({"format": FORMAT})
    if not path.exists() and not path.is_symlink():
        return nothing_yet, []
    try:
        raw = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError, RecursionError) as error:
        problem = f"modules.json is damaged ({error})"
    else:
        try:
            return state_from(raw), []
        except ValueError as error:
            problem = str(error)
    if not quarantine:
        return nothing_yet, [f"{problem}; refusing to discard until moved aside"]
    warning = f"{problem}; moved original file aside to {move_aside(path)}"
    print(f"[modules] WARNING: {warning}", file=sys.stderr)
    return nothing_yet, [warning]


def save_state(state: State) -> None:
    write_whole(state_file_path(), json.dumps(state, indent=2, sort_keys=True) + "\n")


def in_range(setting: dict[str, Any], value: float) -> bool:
    lowest, highest = setting.get("min"), setting.get("max")
    return (lowest is None or value >= lowest) and (highest is None or value <= highest)


SETTING_TYPES: dict[str, Callable[[dict[str, Any], Any], bool]] = {
    "bool": lambda setting, value: isinstance(value, bool),
    "int": lambda setting, value: is_whole(value) and in_range(setting, value),
    "real": lambda setting, value: is_number(value) and in_range(setting, value),
    "choice": lambda setting, value: any(value == c["value"] and type(value) is type(c["value"]) for c in setting["choices"]),
    "string": lambda setting, value: isinstance(value, str),
}


def fits(setting: dict[str, Any], value: Any) -> bool:
    return SETTING_TYPES[setting["type"]](setting, value)


def in_type(setting: dict[str, Any], value: Any) -> Any:
    return float(value) if setting["type"] == "real" else value


def must(holds: Any, otherwise: str) -> None:
    if not holds:
        raise Broken(otherwise)


def hook_file(folder: Path, name: str, relative: Any) -> str:
    must(is_text(relative), f"hooks.{name}: hook path must be a non-empty string")
    must(not relative.startswith("/") and ".." not in PurePosixPath(relative).parts, f"hooks.{name}: unsafe hook path '{relative}'")
    root = folder.resolve()
    target = (root / relative).resolve()
    must(target.is_relative_to(root), f"hooks.{name}: hook path '{relative}' escapes module folder")
    must(target.is_file(), f"hooks.{name}: hook '{relative}' not found")
    return str(target)


def user_file_from(at: int, raw: Any) -> dict[str, str]:
    must(isinstance(raw, dict) and is_text(raw.get("path")), f"userFiles[{at}] must have non-empty string 'path'")
    must(isinstance(raw.get("reason", ""), str), f"userFiles[{at}].reason must be a string")
    return {"path": raw["path"].strip(), "reason": raw.get("reason", "").strip()}


def choice_from(where: str, raw: Any) -> dict[str, Any]:
    must(isinstance(raw, dict) and "value" in raw and isinstance(raw.get("label"), str), f"{where} must have value and string label")
    return {"value": raw["value"], "label": raw["label"]}


def setting_from(at: int, raw: Any) -> dict[str, Any]:
    where = f"settings[{at}]"
    must(isinstance(raw, dict), f"{where} must be an object")
    key, kind = raw.get("key"), raw.get("type")
    must(isinstance(key, str) and SETTING_KEY_RE.match(key), f"{where}.key invalid")
    must(isinstance(kind, str) and kind in SETTING_TYPES, f"{where}.type must be one of {sorted(SETTING_TYPES)}")
    must(is_text(raw.get("label")), f"{where}.label required")
    must("default" in raw, f"{where}.default required")
    setting = {
        "key": key,
        "type": kind,
        "default": raw["default"],
        "label": raw["label"].strip(),
        "description": str(raw.get("description") or ""),
        "profileOverride": bool(raw.get("profileOverride", False)),
    }
    for limit in ("min", "max", "step"):
        if raw.get(limit) is not None:
            must(is_number(raw[limit]), f"{where}.{limit} must be numeric")
            setting[limit] = raw[limit]
    if raw.get("unit") is not None:
        must(isinstance(raw["unit"], str), f"{where}.unit must be a string")
        setting["unit"] = raw["unit"]
    if kind == "choice":
        must(list_of(raw.get("choices")), f"{where}.choices required for choice type")
        setting["choices"] = [choice_from(f"{where}.choices[{i}]", c) for i, c in enumerate(raw["choices"])]
    must(fits(setting, raw["default"]), f"{where}.default does not match type/range/choices")
    return setting


def manifest_of(folder: Path) -> dict[str, Any]:
    must(NAME_RE.match(folder.name), f"invalid folder name '{folder.name}'")
    path = folder / "module.json"
    must(path.is_file(), "missing module.json")
    try:
        manifest = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as error:
        raise Broken(f"invalid module.json: {error}") from None
    must(isinstance(manifest, dict), "module.json root must be an object")
    return manifest


def fill_from_manifest(module: Module, folder: Path) -> None:
    manifest = manifest_of(folder)
    module["notices"] += [f"unknown manifest key: {key}" for key in sorted(manifest.keys() - MANIFEST_KEYS)]
    must(is_whole(manifest.get("format")), "missing or invalid integer 'format'")
    must(manifest["format"] == FORMAT, f"unsupported manifest format {manifest['format']} (supported: {FORMAT})")
    must(manifest.get("name") == folder.name, f"manifest 'name' must match folder name '{folder.name}'")
    must(is_text(manifest.get("description")), "missing or empty 'description'")
    module["description"] = manifest["description"].strip()
    provides = manifest.get("provides")
    must(isinstance(provides, str) and NAME_RE.match(provides), "missing or invalid 'provides' role")
    module["provides"] = provides

    hooks = manifest.get("hooks")
    must(isinstance(hooks, dict), "missing or invalid 'hooks' object")
    module["notices"] += [f"unknown hook key: {key}" for key in hooks if key not in HOOK_KEYS]
    module["hooks"] = {name: hook_file(folder, name, path) for name, path in hooks.items() if name in HOOK_KEYS and path not in (None, "")}
    module["independent"] = manifest.get("independent") is True

    needs = manifest.get("needs", [])
    must(isinstance(needs, list) and all(map(is_text, needs)), "'needs' must be a list of non-empty strings")
    module["needs"] = [need.strip() for need in needs]
    user_files = manifest.get("userFiles", [])
    must(isinstance(user_files, list), "'userFiles' must be a list")
    module["userFiles"] = [user_file_from(at, raw) for at, raw in enumerate(user_files)]

    raw_settings = manifest.get("settings", [])
    must(isinstance(raw_settings, list), "'settings' must be a list")
    settings: dict[str, dict[str, Any]] = {}
    for at, raw in enumerate(raw_settings):
        setting = setting_from(at, raw)
        must(setting["key"] not in settings, f"duplicate setting key '{setting['key']}'")
        settings[setting["key"]] = setting
        module["notices"] += [f"unknown setting key: {setting['key']}.{key}" for key in sorted(raw.keys() - SETTING_KEYS)]
    module["settings"] = list(settings.values())


def validate_manifest(folder: Path, source: str) -> Module:
    """Always gives a module; one with an error in its manifest is `broken` and disturbs no other"""
    module: Module = {
        "name": folder.name,
        "source": source,
        "dir": str(folder),
        "description": "",
        "provides": "",
        "needs": [],
        "userFiles": [],
        "settings": [],
        "hooks": {},
        "independent": False,
        "broken": False,
        "error": "",
        "notices": [],
    }
    try:
        fill_from_manifest(module, folder)
    except Broken as error:
        module |= {"broken": True, "error": str(error)}
    except Exception as error:
        module |= {"broken": True, "error": f"manifest error: {error}"}
    return module


def discover_all() -> tuple[dict[str, Module], dict[str, dict[str, Module]]]:
    """The modules by name, the user's before ours, and all of them by name and source"""
    by_source: dict[str, dict[str, Module]] = {}
    for source, folder in (("shipped", shipped_modules_dir()), ("user", user_modules_dir())):
        for entry in sorted(folder.iterdir()) if folder.is_dir() else ():
            if entry.is_dir() and not entry.name.startswith(".") and (entry / "module.json").exists():
                by_source.setdefault(entry.name, {})[source] = validate_manifest(entry, source)
    return {name: sources.get("user") or sources["shipped"] for name, sources in sorted(by_source.items())}, by_source


def is_there(module: Module, need: str) -> bool:
    if need.startswith("plugin:"):
        plugin = need.removeprefix("plugin:").strip()
        return plugin != "" and "/" not in plugin and ".." not in plugin and (plugins_dir() / plugin).is_file()
    if need.startswith("./"):
        folder = Path(module["dir"]).resolve()
        target = (folder / need).resolve()
        return target.is_relative_to(folder) and target.exists()
    return shutil.which(need) is not None


def check_needs(module: Module) -> list[str]:
    return [need for need in module["needs"] if not is_there(module, need)]


def not_agreed(module: Module, record: Record | None) -> list[dict[str, str]]:
    """Files of the user in the manifest that they have not agreed to, for this source"""
    agreed = record["consentedPaths"] if record and record["source"] == module["source"] else []
    return [each for each in module["userFiles"] if each["path"] not in agreed]


def resolve_settings(module: Module, state: State, profile: str = "") -> tuple[dict[str, Any], dict[str, dict[str, Any]], dict[str, Any]]:
    """The values, those of each profile, and what holds in `profile`. A stored value that no longer fits is the default"""
    stored = state["settings"].get(module["name"], {"values": {}, "profileOverrides": {}})
    values = {
        s["key"]: in_type(s, stored["values"][s["key"]]) if s["key"] in stored["values"] and fits(s, stored["values"][s["key"]]) else s["default"]
        for s in module["settings"]
    }
    overrides = {
        name: own
        for name, theirs in stored["profileOverrides"].items()
        if (own := {s["key"]: in_type(s, theirs[s["key"]]) for s in module["settings"] if s["profileOverride"] and s["key"] in theirs and fits(s, theirs[s["key"]])})
    }
    return values, overrides, values | overrides.get(profile, {})


def end_group(process: subprocess.Popen[bytes]) -> None:
    """The hook and all it started, so that nothing goes on writing after its time"""
    with contextlib.suppress(OSError):
        os.killpg(process.pid, signal.SIGTERM)
        end = time.monotonic() + 0.25
        while time.monotonic() < end:
            process.poll()
            os.killpg(process.pid, 0)
            time.sleep(0.02)
    with contextlib.suppress(OSError):
        os.killpg(process.pid, signal.SIGKILL)
    with contextlib.suppress(subprocess.TimeoutExpired):
        process.wait(timeout=1.0)


def hook_command(hook: Path) -> list[str]:
    if os.access(hook, os.X_OK):
        return [str(hook)]
    return ["python3" if hook.suffix == ".py" else "bash", str(hook)]


def run_hook(module: Module, name: str, state: State, worn: Worn, agreed: list[str]) -> str:
    """Runs a hook of the module to its end and gives what went wrong, "" for nothing. It talks through files: a program it leaves running would hold a pipe open"""
    if name not in module["hooks"]:
        return ""
    hook = Path(module["hooks"][name])
    if not hook.is_file():
        return f"hook {name} disappeared: {hook}"
    asked = {
        "module": module["name"],
        "provides": module["provides"],
        "profile": worn.profile,
        "styles": worn.styles,
        "fallback": worn.fallback,
        "mode": worn.mode or "dark",
        "tokens": dict_of(worn.tokens),
        "settings": resolve_settings(module, state, worn.profile)[2],
        "moduleDir": module["dir"],
        "stateDir": str(state_dir()),
        "configDir": str(user_config_dir()),
        "pluginsDir": str(plugins_dir()),
        "consentGranted": bool(agreed),
        "consentedPaths": sorted(set(agreed)),
    }
    with tempfile.TemporaryFile() as stdin, tempfile.TemporaryFile() as stdout, tempfile.TemporaryFile() as stderr:
        stdin.write(json.dumps(asked).encode())
        stdin.seek(0)
        try:
            process = subprocess.Popen(
                [*hook_command(hook), name],
                stdin=stdin,
                stdout=stdout,
                stderr=stderr,
                cwd=module["dir"],
                env={**os.environ, "PYTHONPATH": str(shipped_modules_dir())},
                start_new_session=True,
            )
        except OSError as error:
            return f"{name} hook failed to start: {error}"
        timeout = hook_timeout()
        try:
            code = process.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            end_group(process)
            return f"{name} hook timed out after {timeout:g}s"
        if code == 0:
            return ""
        for said in (stderr, stdout):
            said.seek(0)
            if text := said.read(65536).decode("utf-8", errors="replace").strip():
                return text.splitlines()[0].strip()
        return f"{name} exited with code {code}"


def paths_of(user_files: list[dict[str, str]]) -> str:
    return ", ".join(each["path"] for each in user_files)


def standing(module: Module, record: Record | None, missing: list[str]) -> Answer:
    """Whether a module can be on, and the first reason why not. The one rule for the list, the start and a change of style"""
    if module["broken"]:
        return {"state": "broken", "reason": module["error"]}
    if record and record["source"] != module["source"]:
        return {"sourceChanged": True, "reason": f"{module['source']} module shadows enabled {record['source']} module; enable explicitly"}
    if record and (files := not_agreed(module, record)):
        return {"needsConsent": True, "reason": f"consent required for userFiles: {paths_of(files)}"}
    if missing:
        return {"reason": f"missing: {', '.join(missing)}"}
    return {"state": "on", "enabled": True} if record else {"reason": "disabled"}


def build_module_list(
    state: State,
    state_warnings: list[str],
    worn: Worn = Worn(),
    run_checks: bool = False,
) -> tuple[list[dict[str, Any]], list[str]]:
    active, _ = discover_all()

    def entry(name: str, module: Module) -> dict[str, Any]:
        record = state["enabled"].get(name)
        missing = [] if module["broken"] else check_needs(module)
        values, overrides, _ = resolve_settings(module, state, worn.profile)
        stands = standing(module, record, missing)
        if run_checks and stands.get("enabled") and (wrong := run_hook(module, "check", state, worn, record["consentedPaths"])):
            stands |= {"state": "broken", "reason": wrong}
        return {
            "name": name,
            "description": module["description"],
            "provides": module["provides"],
            "source": module["source"],
            "appliedSource": record["source"] if record else "",
            "state": "off",
            "reason": "",
            "notices": module["notices"],
            "enabled": False,
            "sourceChanged": False,
            "needsConsent": False,
            "missingNeeds": missing,
            "userFiles": module["userFiles"],
            "settings": module["settings"],
            "values": values,
            "profileOverrides": overrides,
        } | stands

    gone = [f"enabled module '{name}' folder was deleted (inactive)" for name in sorted(state["enabled"].keys() - active.keys())]
    return [entry(name, module) for name, module in active.items()], state_warnings + gone


def change(make: Callable[[State], Answer]) -> Answer:
    """One change at a time, on the state as it is now"""
    with engine_lock():
        state, warnings = load_state(quarantine=True)
        try:
            answer = {"ok": True} | make(state)
        except Refused as refusal:
            answer = {"ok": False, "error": str(refusal)} | refusal.more
        modules, notices = build_module_list(state, warnings)
        return answer | {"warnings": warnings, "modules": modules, "notices": notices}


def whole_module(active: dict[str, Module], name: str) -> Module:
    if name not in active:
        raise Refused(f"module '{name}' not found")
    if active[name]["broken"]:
        raise Refused(f"module '{name}' is broken: {active[name]['error']}")
    return active[name]


def in_the_way(module: Module, state: State, by_source: dict[str, dict[str, Module]]) -> tuple[str, Module | None]:
    """Who has the role now, "" for nobody: the same module from the other source, or another one. Its folder may be gone"""
    enabled = state["enabled"]

    def applied(name: str) -> Module | None:
        return by_source.get(name, {}).get(enabled[name]["source"])

    name = module["name"]
    if name in enabled and enabled[name]["source"] != module["source"]:
        return name, applied(name)
    for other in enabled:
        there = applied(other)
        if other != name and (there or enabled[other]).get("provides") == module["provides"]:
            return other, there
    return "", None


def cmd_enable(name: str, consent: bool, worn: Worn) -> Answer:
    def make(state: State) -> Answer:
        active, by_source = discover_all()
        module = whole_module(active, name)
        if missing := check_needs(module):
            raise Refused(f"missing: {', '.join(missing)}", missingNeeds=missing)
        asked = not_agreed(module, state["enabled"].get(name))
        if asked and not consent:
            raise Refused("explicit consent required before modifying external user files", needsConsent=True, module=name, userFiles=asked)

        displaced, before = in_the_way(module, state, by_source)
        if before and before["broken"]:
            raise Refused(f"failed to undo '{displaced}': manifest is broken ({before['error']})")
        before_agreed = state["enabled"][displaced]["consentedPaths"] if displaced else []
        if before and (wrong := run_hook(before, "undo", state, worn, before_agreed)):
            raise Refused(f"failed to undo '{displaced}': {wrong}")

        agreed = sorted({each["path"] for each in module["userFiles"]})
        if wrong := run_hook(module, "apply", state, worn, agreed):
            run_hook(module, "undo", state, worn, agreed)
            if before:
                run_hook(before, "apply", state, worn, before_agreed)
            raise Refused(wrong)

        if displaced and displaced != name:
            del state["enabled"][displaced]
            state["disabled"][displaced] = True
        state["disabled"].pop(name, None)
        state["enabled"][name] = {
            "source": module["source"],
            "provides": module["provides"],
            "consentGranted": bool(agreed),
            "consentedPaths": agreed,
        }
        save_state(state)
        return {"module": name, "source": module["source"], "displaced": displaced}

    return change(make)


def cmd_disable(name: str, worn: Worn) -> Answer:
    def make(state: State) -> Answer:
        record = state["enabled"].get(name)
        if not record:
            return {"module": name, "wasEnabled": False}
        applied = discover_all()[1].get(name, {}).get(record["source"])
        if applied and applied["broken"]:
            raise Refused(f"cannot disable '{name}': manifest is broken ({applied['error']})")
        if applied and (wrong := run_hook(applied, "undo", state, worn, record["consentedPaths"])):
            raise Refused(f"failed to undo '{name}': {wrong}")
        del state["enabled"][name]
        state["disabled"][name] = True
        save_state(state)
        return {"module": name, "wasEnabled": True}

    return change(make)


def cmd_set_setting(name: str, key: str, value: Any, worn: Worn, profile_override: str) -> Answer:
    def make(state: State) -> Answer:
        module = whole_module(discover_all()[0], name)
        setting = next((s for s in module["settings"] if s["key"] == key), None)
        if not setting:
            raise Refused(f"unknown setting '{key}' on module '{name}'")
        if not fits(setting, value):
            raise Refused(f"invalid value for setting '{key}'")
        if profile_override and not setting["profileOverride"]:
            raise Refused(f"setting '{key}' does not allow profile overrides")
        clean = in_type(setting, value)
        stored = state["settings"].setdefault(name, {"values": {}, "profileOverrides": {}})
        (stored["profileOverrides"].setdefault(profile_override, {}) if profile_override else stored["values"])[key] = clean
        save_state(state)

        record = state["enabled"].get(name)
        if record and record["source"] == module["source"] and not check_needs(module):
            if files := not_agreed(module, record):
                raise Refused("consent required for new userFiles before applying setting", needsConsent=True, module=name, userFiles=files)
            if wrong := run_hook(module, "apply", state, worn, record["consentedPaths"]):
                raise Refused(wrong)
        return {"module": name, "key": key, "value": clean}

    return change(make)


def waits_in_safe_mode(module: Module) -> bool:
    """bin/muda starts first without the user's own modules, then without any"""
    safe = os.environ.get("MUDA_SAFE", "")
    return safe in ("2", "3") or (safe == "1" and module["source"] == "user")


def held_back(module: Module | None, record: Record) -> Answer | None:
    """What is told about an enabled module that is not put on now, None for one that is"""
    if not module:
        return {"ok": True, "skipped": "folder deleted"}
    stands = standing(module, record, check_needs(module))
    if module["broken"]:
        return {"ok": False, "error": stands["reason"]}
    if "sourceChanged" in stands:
        return {"ok": True, "skipped": "source changed"}
    if waits_in_safe_mode(module):
        return {"ok": True, "skipped": "safe mode"}
    if "needsConsent" in stands:
        return {"ok": False, "needsConsent": True, "userFiles": not_agreed(module, record), "error": stands["reason"]}
    return None if "enabled" in stands else {"ok": True, "skipped": stands["reason"]}


def cmd_reapply(worn: Worn, is_startup: bool = False) -> Answer:
    def make(state: State) -> Answer:
        active, _ = discover_all()
        enabled = state["enabled"]
        if worn.profile:
            write_whole(user_config_dir() / "active-profile", "".join(f"{name}\n" for name in (worn.profile, worn.fallback) if name))

        results = {name: {"module": name} | (held_back(active.get(name), enabled[name]) or {}) for name in sorted(enabled)}

        def put_on(names: list[str]) -> None:
            for name in names:
                try:
                    wrong = run_hook(active[name], "apply", state, worn, enabled[name]["consentedPaths"])
                except Exception as error:
                    wrong = f"apply hook failed: {error}"
                results[name] |= {"ok": wrong == "", "error": wrong}

        going = [name for name, result in results.items() if "ok" not in result]
        beside = [threading.Thread(target=put_on, args=([name],)) for name in going if active[name]["independent"]]
        for thread in beside:
            thread.start()
        put_on([name for name in going if not active[name]["independent"]])
        for thread in beside:
            thread.join()

        pruned = sorted(enabled.keys() - active.keys()) if is_startup else []
        for name in pruned:
            del enabled[name]
        if pruned:
            save_state(state)
        return {"ok": all(result["ok"] for result in results.values()), "results": list(results.values()), "pruned": pruned}

    return change(make)


def json_or(raw: str, usual: Any) -> Any:
    try:
        return json.loads(raw)
    except ValueError:
        return usual


def worn_from(args: argparse.Namespace) -> Worn:
    return Worn(args.profile, args.mode, args.tokens_json, args.fallback)


def print_modules(args: argparse.Namespace) -> None:
    doctor = args.cmd == "doctor"
    modules, notices = build_module_list(*load_state(), worn_from(args), run_checks=doctor or args.check)
    if args.as_json:
        print(json.dumps({"modules": modules, "notices": notices}))
        return
    for module in modules:
        where = module["source"] if doctor else f"{module['source']}, {module['provides']}"
        why = f" — {module['reason']}" if module["reason"] else ""
        print(f"{module['name']} ({where}): {module['state']}{why}")
        for notice in module["notices"] if doctor else ():
            print(f"  notice: {notice}")
    for notice in notices:
        print(f"notice: {notice}")


def main(argv: list[str]) -> int:
    common = argparse.ArgumentParser(add_help=False)
    common.add_argument("--profile", default="")
    common.add_argument("--fallback", default="", help="The style that the profile extends")
    common.add_argument("--mode", default="dark")
    common.add_argument("--tokens-json", default={}, type=lambda raw: dict_of(json_or(raw, {})))
    common.add_argument("--json", action="store_true", dest="as_json")
    parser = argparse.ArgumentParser(prog="muda-modules")
    commands = parser.add_subparsers(dest="cmd", required=True)
    of = {name: commands.add_parser(name, parents=[common]) for name in ("list", "doctor", "enable", "disable", "set-setting", "reapply", "startup")}
    of["list"].add_argument("--check", action="store_true")
    for name in ("enable", "disable", "set-setting"):
        of[name].add_argument("name")
    of["enable"].add_argument("--consent", action="store_true")
    of["set-setting"].add_argument("key")
    of["set-setting"].add_argument("value", type=lambda raw: json_or(raw, raw))
    of["set-setting"].add_argument("--profile-override", default="")
    args = parser.parse_args(argv)

    if args.cmd in ("list", "doctor"):
        print_modules(args)
        return 0
    worn = worn_from(args)
    if args.cmd == "enable":
        answer = cmd_enable(args.name, args.consent, worn)
    elif args.cmd == "disable":
        answer = cmd_disable(args.name, worn)
    elif args.cmd == "set-setting":
        answer = cmd_set_setting(args.name, args.key, args.value, worn, args.profile_override)
    else:
        answer = cmd_reapply(worn, is_startup=args.cmd == "startup")
    shown = answer if args.as_json else {key: value for key, value in answer.items() if key not in ("modules", "notices")}
    print(json.dumps(shown))
    return 0 if answer["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
