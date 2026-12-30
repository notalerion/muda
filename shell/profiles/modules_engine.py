#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Standalone module discovery, validation, lifecycle, and doctor engine (docs/MODULES.md).

Used by both shell/profiles/ModuleManager.qml and `muda doctor` so they never disagree,
and `muda doctor` runs without the shell.
"""

from __future__ import annotations

import argparse
import contextlib
import fcntl
import json
import os
import pathlib
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time
from typing import Any

NAME_RE = re.compile(r"^[a-zA-Z0-9_-]+$")
SETTING_KEY_RE = re.compile(r"^[a-zA-Z0-9_-]+(?:\.[a-zA-Z0-9_-]+)*$")
KNOWN_MANIFEST_KEYS = {
    "format",
    "name",
    "description",
    "provides",
    "needs",
    "userFiles",
    "settings",
    "hooks",
    "independent",
}
KNOWN_HOOK_KEYS = {"apply", "undo", "check"}
KNOWN_SETTING_KEYS = {
    "key",
    "type",
    "default",
    "label",
    "description",
    "min",
    "max",
    "step",
    "unit",
    "choices",
    "profileOverride",
}
ALLOWED_SETTING_TYPES = {"bool", "int", "real", "choice", "string"}


def repo_root() -> pathlib.Path:
    env_root = os.environ.get("MUDA_REPO_ROOT", "").strip()
    if env_root:
        return pathlib.Path(env_root)
    return pathlib.Path(__file__).resolve().parent.parent.parent


def shipped_modules_dir() -> pathlib.Path:
    env = os.environ.get("MUDA_MODULES_ROOT", "").strip()
    if env:
        return pathlib.Path(env)
    return repo_root() / "modules"


def user_config_dir() -> pathlib.Path:
    user_dir = os.environ.get("MUDA_USER_DIR", "").strip()
    if user_dir:
        return pathlib.Path(user_dir)
    xdg = os.environ.get("XDG_CONFIG_HOME", "").strip()
    if xdg:
        return pathlib.Path(xdg) / "muda"
    return pathlib.Path.home() / ".config" / "muda"


def user_modules_dir() -> pathlib.Path:
    return user_config_dir() / "modules"


def state_dir() -> pathlib.Path:
    env = os.environ.get("MUDA_STATE_DIR", "").strip()
    if env:
        return pathlib.Path(env)
    xdg = os.environ.get("XDG_STATE_HOME", "").strip()
    if xdg:
        return pathlib.Path(xdg) / "muda"
    return pathlib.Path.home() / ".local" / "state" / "muda"


def plugins_dir() -> pathlib.Path:
    env = os.environ.get("MUDA_PLUGINS_DIR", "").strip()
    if env:
        return pathlib.Path(env)
    return repo_root() / "build" / "plugins"


def hook_timeout() -> float:
    raw = os.environ.get("MUDA_MODULE_HOOK_TIMEOUT", "").strip()
    if raw:
        try:
            v = float(raw)
            if v > 0:
                return v
        except ValueError:
            pass
    return 10.0


def state_file_path() -> pathlib.Path:
    return user_config_dir() / "modules.json"


def atomic_write_text(path: pathlib.Path, content: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix=f".{path.name}.", dir=str(path.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(content)
            fh.flush()
            os.fsync(fh.fileno())
        os.replace(tmp_name, path)
    except Exception:
        with contextlib.suppress(OSError):
            os.unlink(tmp_name)
        raise


@contextlib.contextmanager
def engine_lock():
    sdir = state_dir()
    sdir.mkdir(parents=True, exist_ok=True)
    lock_path = sdir / "modules.lock"
    with open(lock_path, "a+", encoding="utf-8") as fh:
        fcntl.flock(fh.fileno(), fcntl.LOCK_EX)
        try:
            yield
        finally:
            fcntl.flock(fh.fileno(), fcntl.LOCK_UN)


def quarantine_state_file(path: pathlib.Path, reason: str) -> str:
    """Move a damaged or unsupported-format modules.json aside so user data is never overwritten."""
    stamp = time.strftime("%Y%m%d-%H%M%S")
    candidate = path.with_name(f"{path.name}.damaged.{stamp}")
    idx = 1
    while candidate.exists():
        candidate = path.with_name(f"{path.name}.damaged.{stamp}.{idx}")
        idx += 1
    os.replace(path, candidate)
    msg = f"{reason}; moved original file aside to {candidate}"
    print(f"[modules] WARNING: {msg}", file=sys.stderr)
    return msg


def load_state(quarantine: bool = False) -> tuple[dict[str, Any], list[str]]:
    """Load modules.json. Point 4: never silently overwrite damaged or newer-format state."""
    path = state_file_path()
    default_state: dict[str, Any] = {"format": 1, "enabled": {}, "disabled": {}, "settings": {}}
    warnings: list[str] = []
    if not path.exists() and not path.is_symlink():
        return default_state, warnings

    problem = ""
    raw: Any = None
    try:
        raw = json.loads(path.read_text(encoding="utf-8"))
    except Exception as exc:
        problem = f"modules.json is damaged ({exc})"

    if not problem:
        if not isinstance(raw, dict):
            problem = "modules.json root must be a JSON object"
        else:
            fmt = raw.get("format")
            if not isinstance(fmt, int) or isinstance(fmt, bool):
                problem = "modules.json missing valid integer 'format'"
            elif fmt != 1:
                problem = f"modules.json has unsupported format {fmt} (supported: 1)"
            elif (
                not isinstance(raw.get("enabled", {}), dict)
                or not isinstance(raw.get("disabled", {}), dict)
                or not isinstance(raw.get("settings", {}), dict)
            ):
                problem = "modules.json 'enabled', 'disabled', and 'settings' must be objects"

    if problem:
        if quarantine:
            warnings.append(quarantine_state_file(path, problem))
        else:
            warnings.append(f"{problem}; refusing to discard until moved aside")
        return default_state, warnings

    return {
        "format": 1,
        "enabled": raw.get("enabled", {}),
        "disabled": raw.get("disabled", {}),
        "settings": raw.get("settings", {}),
    }, warnings


def save_state(state: dict[str, Any]) -> None:
    out = {
        "format": 1,
        "enabled": state.get("enabled", {}),
        "disabled": state.get("disabled", {}),
        "settings": state.get("settings", {}),
    }
    atomic_write_text(state_file_path(), json.dumps(out, indent=2, sort_keys=True) + "\n")


def is_number(val: Any) -> bool:
    return isinstance(val, (int, float)) and not isinstance(val, bool)


def validate_setting_value(desc: dict[str, Any], value: Any) -> tuple[bool, Any]:
    stype = desc["type"]
    if stype == "bool":
        if isinstance(value, bool):
            return True, value
        return False, desc["default"]
    if stype == "int":
        if isinstance(value, int) and not isinstance(value, bool):
            lo = desc.get("min")
            hi = desc.get("max")
            if (lo is None or value >= lo) and (hi is None or value <= hi):
                return True, value
        return False, desc["default"]
    if stype == "real":
        if is_number(value):
            fval = float(value)
            lo = desc.get("min")
            hi = desc.get("max")
            if (lo is None or fval >= float(lo)) and (hi is None or fval <= float(hi)):
                return True, fval
        return False, desc["default"]
    if stype == "choice":
        allowed = [c["value"] for c in desc.get("choices", [])]
        if any(value == a and type(value) is type(a) for a in allowed):
            return True, value
        return False, desc["default"]
    if stype == "string":
        if isinstance(value, str):
            return True, value
        return False, desc["default"]
    return False, desc["default"]


def resolve_safe_hook(mod_dir: pathlib.Path, rel: Any) -> tuple[pathlib.Path | None, str]:
    if not isinstance(rel, str) or not rel.strip():
        return None, "hook path must be a non-empty string"
    if rel.startswith("/") or ".." in pathlib.PurePosixPath(rel).parts:
        return None, f"unsafe hook path '{rel}'"
    root_resolved = mod_dir.resolve()
    target = (root_resolved / rel).resolve()
    try:
        target.relative_to(root_resolved)
    except ValueError:
        return None, f"hook path '{rel}' escapes module folder"
    if not target.is_file():
        return None, f"hook '{rel}' not found"
    return target, ""


def _validate_manifest_inner(folder: pathlib.Path, source: str, base: dict[str, Any]) -> dict[str, Any]:
    folder_name = folder.name
    notices: list[str] = base["notices"]

    if not NAME_RE.match(folder_name):
        base["broken"] = True
        base["error"] = f"invalid folder name '{folder_name}'"
        return base

    manifest_path = folder / "module.json"
    if not manifest_path.is_file():
        base["broken"] = True
        base["error"] = "missing module.json"
        return base

    try:
        data = json.loads(manifest_path.read_text(encoding="utf-8"))
    except Exception as exc:
        base["broken"] = True
        base["error"] = f"invalid module.json: {exc}"
        return base

    if not isinstance(data, dict):
        base["broken"] = True
        base["error"] = "module.json root must be an object"
        return base

    # Point 1 (LTS): unknown keys are ignored with a notice, never broken.
    for key in sorted(data.keys()):
        if not isinstance(key, str) or key not in KNOWN_MANIFEST_KEYS:
            notices.append(f"unknown manifest key: {key}")

    fmt = data.get("format")
    if not isinstance(fmt, int) or isinstance(fmt, bool):
        base["broken"] = True
        base["error"] = "missing or invalid integer 'format'"
        return base
    if fmt < 1 or fmt > 1:
        base["broken"] = True
        base["error"] = f"unsupported manifest format {fmt} (supported: 1)"
        return base

    name = data.get("name")
    if not isinstance(name, str) or name != folder_name:
        base["broken"] = True
        base["error"] = f"manifest 'name' must match folder name '{folder_name}'"
        return base

    desc = data.get("description")
    if not isinstance(desc, str) or not desc.strip():
        base["broken"] = True
        base["error"] = "missing or empty 'description'"
        return base
    base["description"] = desc.strip()

    provides = data.get("provides")
    if not isinstance(provides, str) or not NAME_RE.match(provides):
        base["broken"] = True
        base["error"] = "missing or invalid 'provides' role"
        return base
    base["provides"] = provides

    hooks = data.get("hooks")
    if not isinstance(hooks, dict):
        base["broken"] = True
        base["error"] = "missing or invalid 'hooks' object"
        return base
    clean_hooks: dict[str, str] = {}
    for hk, hv in hooks.items():
        if not isinstance(hk, str) or hk not in KNOWN_HOOK_KEYS:
            notices.append(f"unknown hook key: {hk}")
            continue
        if hv is None or hv == "":
            continue
        resolved, err = resolve_safe_hook(folder, hv)
        if err or resolved is None:
            base["broken"] = True
            base["error"] = f"hooks.{hk}: {err}"
            return base
        clean_hooks[hk] = str(resolved)
    base["hooks"] = clean_hooks
    base["independent"] = data.get("independent") is True

    needs = data.get("needs", [])
    if not isinstance(needs, list) or not all(isinstance(n, str) and n.strip() for n in needs):
        base["broken"] = True
        base["error"] = "'needs' must be a list of non-empty strings"
        return base
    base["needs"] = [n.strip() for n in needs]

    user_files = data.get("userFiles", [])
    if not isinstance(user_files, list):
        base["broken"] = True
        base["error"] = "'userFiles' must be a list"
        return base
    clean_ufiles: list[dict[str, str]] = []
    for idx, uf in enumerate(user_files):
        if not isinstance(uf, dict) or not isinstance(uf.get("path"), str) or not uf["path"].strip():
            base["broken"] = True
            base["error"] = f"userFiles[{idx}] must have non-empty string 'path'"
            return base
        reason = uf.get("reason", "")
        if not isinstance(reason, str):
            base["broken"] = True
            base["error"] = f"userFiles[{idx}].reason must be a string"
            return base
        clean_ufiles.append({"path": uf["path"].strip(), "reason": reason.strip()})
    base["userFiles"] = clean_ufiles

    settings = data.get("settings", [])
    if not isinstance(settings, list):
        base["broken"] = True
        base["error"] = "'settings' must be a list"
        return base
    clean_settings: list[dict[str, Any]] = []
    seen_keys: set[str] = set()
    for idx, item in enumerate(settings):
        if not isinstance(item, dict):
            base["broken"] = True
            base["error"] = f"settings[{idx}] must be an object"
            return base
        skey = item.get("key")
        stype = item.get("type")
        slabel = item.get("label")
        if not isinstance(skey, str) or not SETTING_KEY_RE.match(skey):
            base["broken"] = True
            base["error"] = f"settings[{idx}].key invalid"
            return base
        if skey in seen_keys:
            base["broken"] = True
            base["error"] = f"duplicate setting key '{skey}'"
            return base
        seen_keys.add(skey)
        if not isinstance(stype, str) or stype not in ALLOWED_SETTING_TYPES:
            base["broken"] = True
            base["error"] = f"settings[{idx}].type must be one of {sorted(ALLOWED_SETTING_TYPES)}"
            return base
        if not isinstance(slabel, str) or not slabel.strip():
            base["broken"] = True
            base["error"] = f"settings[{idx}].label required"
            return base
        if "default" not in item:
            base["broken"] = True
            base["error"] = f"settings[{idx}].default required"
            return base

        for k in sorted(item.keys()):
            if not isinstance(k, str) or k not in KNOWN_SETTING_KEYS:
                notices.append(f"unknown setting key: {skey}.{k}")

        desc_item: dict[str, Any] = {
            "key": skey,
            "type": stype,
            "default": item["default"],
            "label": slabel.strip(),
            "description": str(item.get("description", "") or ""),
            "profileOverride": bool(item.get("profileOverride", False)),
        }
        for num_field in ("min", "max", "step"):
            if num_field in item and item[num_field] is not None:
                if not is_number(item[num_field]):
                    base["broken"] = True
                    base["error"] = f"settings[{idx}].{num_field} must be numeric"
                    return base
                desc_item[num_field] = item[num_field]
        if "unit" in item and item["unit"] is not None:
            if not isinstance(item["unit"], str):
                base["broken"] = True
                base["error"] = f"settings[{idx}].unit must be a string"
                return base
            desc_item["unit"] = item["unit"]

        if stype == "choice":
            choices = item.get("choices")
            if not isinstance(choices, list) or len(choices) == 0:
                base["broken"] = True
                base["error"] = f"settings[{idx}].choices required for choice type"
                return base
            clean_choices = []
            for ci, c in enumerate(choices):
                if not isinstance(c, dict) or "value" not in c or not isinstance(c.get("label"), str):
                    base["broken"] = True
                    base["error"] = f"settings[{idx}].choices[{ci}] must have value and string label"
                    return base
                clean_choices.append({"value": c["value"], "label": c["label"]})
            desc_item["choices"] = clean_choices

        ok_def, _ = validate_setting_value(desc_item, item["default"])
        if not ok_def:
            base["broken"] = True
            base["error"] = f"settings[{idx}].default does not match type/range/choices"
            return base

        clean_settings.append(desc_item)

    base["settings"] = clean_settings
    return base


def validate_manifest(folder: pathlib.Path, source: str) -> dict[str, Any]:
    """Point 5: any error in one manifest marks ONLY that module broken, never crashes discovery."""
    base: dict[str, Any] = {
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
        return _validate_manifest_inner(folder, source, base)
    except Exception as exc:
        base["broken"] = True
        base["error"] = f"manifest error: {exc}"
        return base


def discover_all() -> tuple[dict[str, dict[str, Any]], dict[str, dict[str, dict[str, Any]]]]:
    """Returns (active_by_name, all_sources_by_name). User wins over shipped."""
    by_source: dict[str, dict[str, dict[str, Any]]] = {}
    for source, base_dir in (("shipped", shipped_modules_dir()), ("user", user_modules_dir())):
        if not base_dir.is_dir():
            continue
        for entry in sorted(base_dir.iterdir(), key=lambda p: p.name):
            if not entry.is_dir() or entry.name.startswith("."):
                continue
            if not (entry / "module.json").exists():
                continue
            parsed = validate_manifest(entry, source)
            by_source.setdefault(entry.name, {})[source] = parsed

    active: dict[str, dict[str, Any]] = {}
    for name, sources in sorted(by_source.items()):
        active[name] = sources["user"] if "user" in sources else sources["shipped"]
    return active, by_source


def check_needs(mod: dict[str, Any]) -> list[str]:
    missing: list[str] = []
    mod_dir = pathlib.Path(mod["dir"])
    pdir = plugins_dir()
    for need in mod.get("needs", []):
        if need.startswith("plugin:"):
            so_name = need[len("plugin:") :].strip()
            if not so_name or "/" in so_name or ".." in so_name:
                missing.append(need)
            elif not (pdir / so_name).is_file():
                missing.append(need)
        elif need.startswith("./"):
            rel = need[2:]
            target = (mod_dir / rel).resolve()
            try:
                target.relative_to(mod_dir.resolve())
                if not target.exists():
                    missing.append(need)
            except ValueError:
                missing.append(need)
        else:
            if shutil.which(need) is None:
                missing.append(need)
    return missing


def unconsented_user_files(mod: dict[str, Any], en_rec: dict[str, Any] | None) -> list[dict[str, str]]:
    """Point 1: consent is bound to the exact userFiles paths previously agreed to for this source."""
    ufiles = mod.get("userFiles", [])
    if not ufiles:
        return []
    if not isinstance(en_rec, dict) or en_rec.get("source") != mod["source"]:
        return list(ufiles)
    raw_paths = en_rec.get("consentedPaths")
    agreed = {p for p in raw_paths if isinstance(p, str)} if isinstance(raw_paths, list) else set()
    return [uf for uf in ufiles if uf["path"] not in agreed]


def resolve_settings(
    mod: dict[str, Any],
    state: dict[str, Any],
    profile: str = "",
) -> tuple[dict[str, Any], dict[str, dict[str, Any]], dict[str, Any]]:
    """Returns (global_values, profile_overrides, effective_values_for_profile).
    Stale/invalid stored values fall back to default silently.
    """
    stored_mod = state.get("settings", {}).get(mod["name"], {})
    if not isinstance(stored_mod, dict):
        stored_mod = {}
    stored_vals = stored_mod.get("values", {})
    if not isinstance(stored_vals, dict):
        stored_vals = {}
    stored_profs = stored_mod.get("profileOverrides", {})
    if not isinstance(stored_profs, dict):
        stored_profs = {}

    global_vals: dict[str, Any] = {}
    clean_profs: dict[str, dict[str, Any]] = {}
    effective: dict[str, Any] = {}

    for desc in mod.get("settings", []):
        key = desc["key"]
        if key in stored_vals:
            _, val = validate_setting_value(desc, stored_vals[key])
        else:
            val = desc["default"]
        global_vals[key] = val
        effective[key] = val

        if desc.get("profileOverride"):
            for pname, pdict in stored_profs.items():
                if not isinstance(pdict, dict) or key not in pdict:
                    continue
                ok, pval = validate_setting_value(desc, pdict[key])
                if ok:
                    clean_profs.setdefault(pname, {})[key] = pval
                    if pname == profile:
                        effective[key] = pval

    return global_vals, clean_profs, effective


def _kill_process_group(proc: subprocess.Popen[bytes]) -> None:
    """Point 2: kill the hook's entire process group so no timed-out child keeps writing."""
    pgid = proc.pid
    with contextlib.suppress(ProcessLookupError, PermissionError, OSError):
        os.killpg(pgid, signal.SIGTERM)
    deadline = time.monotonic() + 0.25
    while time.monotonic() < deadline:
        proc.poll()
        try:
            os.killpg(pgid, 0)
        except ProcessLookupError:
            return
        except PermissionError:
            break
        time.sleep(0.02)
    with contextlib.suppress(ProcessLookupError, PermissionError, OSError):
        os.killpg(pgid, signal.SIGKILL)
    proc.poll()


def run_hook(
    mod: dict[str, Any],
    hook_name: str,
    effective_settings: dict[str, Any],
    profile: str = "",
    mode: str = "dark",
    tokens: dict[str, Any] | None = None,
    consented_paths: list[str] | None = None,
) -> tuple[bool, str]:
    hook_path = mod.get("hooks", {}).get(hook_name)
    if not hook_path:
        return True, ""
    hp = pathlib.Path(hook_path)
    if not hp.is_file():
        return False, f"hook {hook_name} disappeared: {hook_path}"

    paths_list = sorted({p for p in (consented_paths or []) if isinstance(p, str)})
    payload = {
        "module": mod["name"],
        "provides": mod["provides"],
        "profile": profile,
        "mode": mode or "dark",
        "tokens": tokens if isinstance(tokens, dict) else {},
        "settings": effective_settings,
        "moduleDir": mod["dir"],
        "stateDir": str(state_dir()),
        "configDir": str(user_config_dir()),
        "pluginsDir": str(plugins_dir()),
        "consentGranted": len(paths_list) > 0,
        "consentedPaths": paths_list,
    }

    cmd = [str(hp)] if os.access(hp, os.X_OK) else (["python3", str(hp)] if hp.suffix == ".py" else ["bash", str(hp)])
    timeout = hook_timeout()

    # Points 2 & 7: use file-backed stdin/stdout/stderr (not pipes) and start_new_session=True.
    # - A hook that spawns a background program and exits 0 completes immediately (no pipe EOF hang).
    # - A hook that exceeds timeout has its entire process group SIGTERM/SIGKILL'd before returning.
    with (
        tempfile.TemporaryFile(mode="w+b") as in_fh,
        tempfile.TemporaryFile(mode="w+b") as out_fh,
        tempfile.TemporaryFile(mode="w+b") as err_fh,
    ):
        in_fh.write(json.dumps(payload).encode("utf-8"))
        in_fh.flush()
        in_fh.seek(0)

        try:
            proc = subprocess.Popen(
                cmd,
                stdin=in_fh,
                stdout=out_fh,
                stderr=err_fh,
                cwd=mod["dir"],
                start_new_session=True,
            )
        except Exception as exc:
            return False, f"{hook_name} hook failed to start: {exc}"

        try:
            rc = proc.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            _kill_process_group(proc)
            with contextlib.suppress(Exception):
                proc.wait(timeout=1.0)
            return False, f"{hook_name} hook timed out after {timeout:g}s"

        if rc == 0:
            return True, ""

        err_fh.seek(0)
        out_fh.seek(0)
        err_text = err_fh.read(65536).decode("utf-8", errors="replace").strip()
        out_text = out_fh.read(65536).decode("utf-8", errors="replace").strip()
        lines = (err_text or out_text).splitlines()
        reason = lines[0].strip() if lines else f"{hook_name} exited with code {rc}"
        return False, reason


def build_module_list(
    state: dict[str, Any],
    state_warnings: list[str],
    profile: str = "",
    mode: str = "dark",
    tokens: dict[str, Any] | None = None,
    run_checks: bool = False,
) -> tuple[list[dict[str, Any]], list[str]]:
    active, _ = discover_all()
    enabled_map = state.get("enabled", {})
    out: list[dict[str, Any]] = []
    orphan_notices: list[str] = list(state_warnings)

    for ename in sorted(enabled_map.keys()):
        if ename not in active:
            orphan_notices.append(f"enabled module '{ename}' folder was deleted (inactive)")

    for name, mod in active.items():
        en_rec = enabled_map.get(name) if isinstance(enabled_map.get(name), dict) else None
        applied_source = str(en_rec.get("source", "")) if en_rec else ""
        consented_paths = (
            list(en_rec.get("consentedPaths", []))
            if (en_rec and isinstance(en_rec.get("consentedPaths"), list))
            else []
        )
        global_vals, prof_overrides, effective = resolve_settings(mod, state, profile)

        entry: dict[str, Any] = {
            "name": name,
            "description": mod["description"],
            "provides": mod["provides"],
            "source": mod["source"],
            "appliedSource": applied_source,
            "state": "off",
            "reason": "",
            "notices": list(mod["notices"]),
            "enabled": False,
            "sourceChanged": False,
            "needsConsent": False,
            "missingNeeds": [],
            "userFiles": mod["userFiles"],
            "settings": mod["settings"],
            "values": global_vals,
            "profileOverrides": prof_overrides,
        }

        if mod["broken"]:
            entry["state"] = "broken"
            entry["reason"] = mod["error"]
            out.append(entry)
            continue

        missing = check_needs(mod)
        entry["missingNeeds"] = missing

        # Source binding: if enabled under a different source, stay off until explicitly enabled.
        if en_rec and applied_source and applied_source != mod["source"]:
            entry["state"] = "off"
            entry["enabled"] = False
            entry["sourceChanged"] = True
            entry["reason"] = (
                f"{mod['source']} module shadows enabled {applied_source} module; enable explicitly"
            )
            out.append(entry)
            continue

        # Point 1: if an enabled module added new userFiles paths, stay off until consented.
        if en_rec:
            unconsented = unconsented_user_files(mod, en_rec)
            if unconsented:
                entry["state"] = "off"
                entry["enabled"] = False
                entry["needsConsent"] = True
                entry["reason"] = "consent required for userFiles: " + ", ".join(u["path"] for u in unconsented)
                out.append(entry)
                continue

        if missing:
            entry["state"] = "off"
            entry["enabled"] = False
            entry["reason"] = "missing: " + ", ".join(missing)
            out.append(entry)
            continue

        if en_rec:
            if run_checks and "check" in mod["hooks"]:
                ok, reason = run_hook(mod, "check", effective, profile, mode, tokens, consented_paths)
                if not ok:
                    entry["state"] = "broken"
                    entry["enabled"] = True
                    entry["reason"] = reason
                    out.append(entry)
                    continue
            entry["state"] = "on"
            entry["enabled"] = True
            entry["reason"] = ""
        else:
            entry["state"] = "off"
            entry["enabled"] = False
            entry["reason"] = "disabled"

        out.append(entry)

    return out, orphan_notices


def cmd_enable(
    name: str,
    consent: bool,
    profile: str,
    mode: str,
    tokens: dict[str, Any],
) -> dict[str, Any]:
    with engine_lock():
        state, state_warnings = load_state(quarantine=True)
        active, by_source = discover_all()
        if name not in active:
            return {"ok": False, "error": f"module '{name}' not found", "warnings": state_warnings}

        mod = active[name]
        if mod["broken"]:
            return {"ok": False, "error": f"module '{name}' is broken: {mod['error']}", "warnings": state_warnings}

        missing = check_needs(mod)
        if missing:
            return {
                "ok": False,
                "error": "missing: " + ", ".join(missing),
                "missingNeeds": missing,
                "warnings": state_warnings,
            }

        en_map = state["enabled"]
        existing_self = en_map.get(name) if isinstance(en_map.get(name), dict) else None
        unconsented = unconsented_user_files(mod, existing_self)
        if unconsented and not consent:
            return {
                "ok": False,
                "needsConsent": True,
                "module": name,
                "userFiles": unconsented,
                "error": "explicit consent required before modifying external user files",
                "warnings": state_warnings,
            }

        # Find any active peer providing the same role (or previous source of self if source changed).
        role = mod["provides"]
        displaced_name = ""
        displaced_rec: dict[str, Any] | None = None
        displaced_mod: dict[str, Any] | None = None

        if existing_self and existing_self.get("source") != mod["source"]:
            displaced_name = name
            displaced_rec = existing_self
            displaced_mod = by_source.get(name, {}).get(str(existing_self.get("source", "")))
        else:
            for other_name, rec in list(en_map.items()):
                if other_name == name or not isinstance(rec, dict):
                    continue
                other_src = str(rec.get("source", ""))
                other_mod = by_source.get(other_name, {}).get(other_src)
                other_role = other_mod["provides"] if other_mod else str(rec.get("provides", ""))
                if other_role == role:
                    displaced_name = other_name
                    displaced_rec = rec
                    displaced_mod = other_mod
                    break

        displaced_eff: dict[str, Any] = {}
        displaced_paths = (
            list(displaced_rec.get("consentedPaths", []))
            if (displaced_rec and isinstance(displaced_rec.get("consentedPaths"), list))
            else []
        )
        if displaced_name:
            if displaced_mod and displaced_mod["broken"]:
                return {
                    "ok": False,
                    "error": f"failed to undo '{displaced_name}': manifest is broken ({displaced_mod['error']})",
                    "warnings": state_warnings,
                }
            if displaced_mod:
                _, _, displaced_eff = resolve_settings(displaced_mod, state, profile)
                ok_undo, undo_err = run_hook(
                    displaced_mod,
                    "undo",
                    displaced_eff,
                    profile,
                    mode,
                    tokens,
                    displaced_paths,
                )
                if not ok_undo:
                    return {
                        "ok": False,
                        "error": f"failed to undo '{displaced_name}': {undo_err}",
                        "warnings": state_warnings,
                    }

        _, _, mod_eff = resolve_settings(mod, state, profile)
        agreed_paths = sorted({uf["path"] for uf in mod["userFiles"]})
        ok_apply, apply_err = run_hook(mod, "apply", mod_eff, profile, mode, tokens, agreed_paths)
        if not ok_apply:
            run_hook(mod, "undo", mod_eff, profile, mode, tokens, agreed_paths)
            if displaced_name and displaced_mod and not displaced_mod["broken"]:
                run_hook(
                    displaced_mod,
                    "apply",
                    displaced_eff,
                    profile,
                    mode,
                    tokens,
                    displaced_paths,
                )
            return {"ok": False, "error": apply_err, "warnings": state_warnings}

        if displaced_name and displaced_name != name:
            en_map.pop(displaced_name, None)
            state["disabled"][displaced_name] = True

        state["disabled"].pop(name, None)
        en_map[name] = {
            "source": mod["source"],
            "provides": role,
            "consentGranted": len(agreed_paths) > 0,
            "consentedPaths": agreed_paths,
        }
        save_state(state)
        return {
            "ok": True,
            "module": name,
            "source": mod["source"],
            "displaced": displaced_name,
            "warnings": state_warnings,
        }


def cmd_disable(name: str, profile: str, mode: str, tokens: dict[str, Any]) -> dict[str, Any]:
    with engine_lock():
        state, state_warnings = load_state(quarantine=True)
        _, by_source = discover_all()
        en_map = state["enabled"]
        rec = en_map.get(name) if isinstance(en_map.get(name), dict) else None
        if not rec:
            return {"ok": True, "module": name, "wasEnabled": False, "warnings": state_warnings}

        applied_source = str(rec.get("source", ""))
        applied_mod = by_source.get(name, {}).get(applied_source)

        # Point 3: if the applied module's manifest is broken, keep the record and return the error.
        if applied_mod and applied_mod["broken"]:
            return {
                "ok": False,
                "error": f"cannot disable '{name}': manifest is broken ({applied_mod['error']})",
                "warnings": state_warnings,
            }

        if applied_mod:
            _, _, eff = resolve_settings(applied_mod, state, profile)
            consented_paths = (
                list(rec.get("consentedPaths", [])) if isinstance(rec.get("consentedPaths"), list) else []
            )
            ok_undo, undo_err = run_hook(
                applied_mod,
                "undo",
                eff,
                profile,
                mode,
                tokens,
                consented_paths,
            )
            if not ok_undo:
                return {
                    "ok": False,
                    "error": f"failed to undo '{name}': {undo_err}",
                    "warnings": state_warnings,
                }

        en_map.pop(name, None)
        state["disabled"][name] = True
        save_state(state)
        return {"ok": True, "module": name, "wasEnabled": True, "warnings": state_warnings}


def cmd_set_setting(
    name: str,
    key: str,
    value: Any,
    profile: str,
    mode: str,
    tokens: dict[str, Any],
    profile_override: str,
) -> dict[str, Any]:
    with engine_lock():
        state, state_warnings = load_state(quarantine=True)
        active, _ = discover_all()
        if name not in active:
            return {"ok": False, "error": f"module '{name}' not found", "warnings": state_warnings}
        mod = active[name]
        if mod["broken"]:
            return {"ok": False, "error": f"module '{name}' is broken: {mod['error']}", "warnings": state_warnings}

        desc = next((s for s in mod["settings"] if s["key"] == key), None)
        if not desc:
            return {"ok": False, "error": f"unknown setting '{key}' on module '{name}'", "warnings": state_warnings}

        ok_val, clean_val = validate_setting_value(desc, value)
        if not ok_val:
            return {"ok": False, "error": f"invalid value for setting '{key}'", "warnings": state_warnings}

        smod = state["settings"].setdefault(name, {"values": {}, "profileOverrides": {}})
        if not isinstance(smod.get("values"), dict):
            smod["values"] = {}
        if not isinstance(smod.get("profileOverrides"), dict):
            smod["profileOverrides"] = {}

        if profile_override:
            if not desc.get("profileOverride"):
                return {
                    "ok": False,
                    "error": f"setting '{key}' does not allow profile overrides",
                    "warnings": state_warnings,
                }
            smod["profileOverrides"].setdefault(profile_override, {})[key] = clean_val
        else:
            smod["values"][key] = clean_val

        save_state(state)

        rec = state["enabled"].get(name) if isinstance(state["enabled"].get(name), dict) else None
        if rec and rec.get("source") == mod["source"] and not check_needs(mod):
            unconsented = unconsented_user_files(mod, rec)
            if unconsented:
                return {
                    "ok": False,
                    "needsConsent": True,
                    "module": name,
                    "userFiles": unconsented,
                    "error": "consent required for new userFiles before applying setting",
                    "warnings": state_warnings,
                }
            _, _, eff = resolve_settings(mod, state, profile)
            consented_paths = (
                list(rec.get("consentedPaths", [])) if isinstance(rec.get("consentedPaths"), list) else []
            )
            ok_apply, apply_err = run_hook(mod, "apply", eff, profile, mode, tokens, consented_paths)
            if not ok_apply:
                return {"ok": False, "error": apply_err, "warnings": state_warnings}

        return {"ok": True, "module": name, "key": key, "value": clean_val, "warnings": state_warnings}


def cmd_reapply(
    profile: str,
    mode: str,
    tokens: dict[str, Any],
    is_startup: bool = False,
) -> dict[str, Any]:
    with engine_lock():
        state, state_warnings = load_state(quarantine=True)
        active, _ = discover_all()
        en_map = state["enabled"]
        results: list[dict[str, Any]] = []
        pruned: list[str] = []
        beside: list[tuple[dict[str, Any], tuple[Any, ...]]] = []
        in_turn: list[tuple[dict[str, Any], tuple[Any, ...]]] = []

        if profile:
            atomic_write_text(user_config_dir() / "active-profile", f"{profile}\n")

        for name in sorted(list(en_map.keys())):
            rec = en_map.get(name)
            if not isinstance(rec, dict):
                en_map.pop(name, None)
                continue
            mod = active.get(name)
            if not mod:
                if is_startup:
                    en_map.pop(name, None)
                    pruned.append(name)
                results.append({"module": name, "ok": True, "skipped": "folder deleted"})
                continue
            if mod["broken"]:
                results.append({"module": name, "ok": False, "error": mod["error"]})
                continue
            if rec.get("source") != mod["source"]:
                results.append({"module": name, "ok": True, "skipped": "source changed"})
                continue
            # Safe loading (bin/muda): first without the user's own modules, then without any
            safe = os.environ.get("MUDA_SAFE", "")
            if safe in ("2", "3") or (safe == "1" and mod["source"] == "user"):
                results.append({"module": name, "ok": True, "skipped": "safe mode"})
                continue
            # Point 1: never auto-run apply if manifest added new unconsented userFiles.
            unconsented = unconsented_user_files(mod, rec)
            if unconsented:
                results.append({
                    "module": name,
                    "ok": False,
                    "needsConsent": True,
                    "userFiles": unconsented,
                    "error": "consent required for new userFiles: " + ", ".join(u["path"] for u in unconsented),
                })
                continue
            missing = check_needs(mod)
            if missing:
                results.append({"module": name, "ok": True, "skipped": "missing: " + ", ".join(missing)})
                continue
            _, _, eff = resolve_settings(mod, state, profile)
            consented_paths = (
                list(rec.get("consentedPaths", [])) if isinstance(rec.get("consentedPaths"), list) else []
            )
            # `independent` hooks run beside the others, which wait for each other as always
            result = {"module": name}
            results.append(result)
            (beside if mod["independent"] else in_turn).append((result, (mod, "apply", eff, profile, mode, tokens, consented_paths)))

        def work(jobs: list[tuple[dict[str, Any], tuple[Any, ...]]]) -> None:
            for result, job in jobs:
                try:
                    ok, err = run_hook(*job)
                except Exception as exc:
                    ok, err = False, f"apply hook failed: {exc}"
                result |= {"ok": ok, "error": err}

        threads = [threading.Thread(target=work, args=([job],)) for job in beside]
        for thread in threads:
            thread.start()
        work(in_turn)
        for thread in threads:
            thread.join()

        if pruned:
            save_state(state)

        return {
            "ok": all(r["ok"] for r in results),
            "results": results,
            "pruned": pruned,
            "warnings": state_warnings,
        }


def parse_tokens(raw: str) -> dict[str, Any]:
    if not raw:
        return {}
    try:
        parsed = json.loads(raw)
        return parsed if isinstance(parsed, dict) else {}
    except Exception:
        return {}


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(prog="muda-modules")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_list = sub.add_parser("list")
    p_list.add_argument("--profile", default="")
    p_list.add_argument("--mode", default="dark")
    p_list.add_argument("--tokens-json", default="")
    p_list.add_argument("--check", action="store_true")
    p_list.add_argument("--json", action="store_true", dest="as_json")

    p_doc = sub.add_parser("doctor")
    p_doc.add_argument("--profile", default="")
    p_doc.add_argument("--mode", default="dark")
    p_doc.add_argument("--json", action="store_true", dest="as_json")

    p_en = sub.add_parser("enable")
    p_en.add_argument("name")
    p_en.add_argument("--consent", action="store_true")
    p_en.add_argument("--profile", default="")
    p_en.add_argument("--mode", default="dark")
    p_en.add_argument("--tokens-json", default="")
    p_en.add_argument("--json", action="store_true", dest="as_json")

    p_dis = sub.add_parser("disable")
    p_dis.add_argument("name")
    p_dis.add_argument("--profile", default="")
    p_dis.add_argument("--mode", default="dark")
    p_dis.add_argument("--tokens-json", default="")
    p_dis.add_argument("--json", action="store_true", dest="as_json")

    p_set = sub.add_parser("set-setting")
    p_set.add_argument("name")
    p_set.add_argument("key")
    p_set.add_argument("value_json")
    p_set.add_argument("--profile", default="")
    p_set.add_argument("--mode", default="dark")
    p_set.add_argument("--tokens-json", default="")
    p_set.add_argument("--profile-override", default="")
    p_set.add_argument("--json", action="store_true", dest="as_json")

    p_re = sub.add_parser("reapply")
    p_re.add_argument("--profile", default="")
    p_re.add_argument("--mode", default="dark")
    p_re.add_argument("--tokens-json", default="")
    p_re.add_argument("--json", action="store_true", dest="as_json")

    p_st = sub.add_parser("startup")
    p_st.add_argument("--profile", default="")
    p_st.add_argument("--mode", default="dark")
    p_st.add_argument("--tokens-json", default="")
    p_st.add_argument("--json", action="store_true", dest="as_json")

    args = parser.parse_args(argv)

    if args.cmd == "list":
        state, state_warnings = load_state(quarantine=False)
        mods, orphans = build_module_list(
            state,
            state_warnings,
            profile=args.profile,
            mode=args.mode,
            tokens=parse_tokens(args.tokens_json),
            run_checks=args.check,
        )
        if args.as_json:
            print(json.dumps({"modules": mods, "notices": orphans}))
        else:
            for m in mods:
                why = f" — {m['reason']}" if m["reason"] else ""
                print(f"{m['name']} ({m['source']}, {m['provides']}): {m['state']}{why}")
            for note in orphans:
                print(f"notice: {note}")
        return 0

    if args.cmd == "doctor":
        state, state_warnings = load_state(quarantine=False)
        mods, orphans = build_module_list(
            state,
            state_warnings,
            profile=args.profile,
            mode=args.mode,
            run_checks=True,
        )
        if args.as_json:
            print(json.dumps({"modules": mods, "notices": orphans}))
        else:
            for m in mods:
                why = f" — {m['reason']}" if m["reason"] else ""
                print(f"{m['name']} ({m['source']}): {m['state']}{why}")
                for note in m["notices"]:
                    print(f"  notice: {note}")
            for note in orphans:
                print(f"notice: {note}")
        return 0

    if args.cmd == "enable":
        res = cmd_enable(args.name, args.consent, args.profile, args.mode, parse_tokens(args.tokens_json))
        print(json.dumps(res))
        return 0 if res.get("ok") else 1

    if args.cmd == "disable":
        res = cmd_disable(args.name, args.profile, args.mode, parse_tokens(args.tokens_json))
        print(json.dumps(res))
        return 0 if res.get("ok") else 1

    if args.cmd == "set-setting":
        try:
            parsed_val = json.loads(args.value_json)
        except Exception:
            parsed_val = args.value_json
        res = cmd_set_setting(
            args.name,
            args.key,
            parsed_val,
            args.profile,
            args.mode,
            parse_tokens(args.tokens_json),
            args.profile_override,
        )
        print(json.dumps(res))
        return 0 if res.get("ok") else 1

    if args.cmd == "reapply":
        res = cmd_reapply(args.profile, args.mode, parse_tokens(args.tokens_json), is_startup=False)
        print(json.dumps(res))
        return 0 if res.get("ok") else 1

    if args.cmd == "startup":
        res = cmd_reapply(args.profile, args.mode, parse_tokens(args.tokens_json), is_startup=True)
        print(json.dumps(res))
        return 0 if res.get("ok") else 1

    return 2


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
