#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Module lifecycle hooks (apply, undo, check) for `fetch` (fastfetch)."""

from __future__ import annotations

import contextlib
import json
import os
import pathlib
import shutil
import stat
import subprocess
import sys
import tempfile

DEFAULT_MANAGED_FILES = [
    "run.sh",
    "windows-logo.txt",
    "settings.json",
    "configs/default.json",
    "configs/nothing.json",
    "configs/windows.json",
    "logos/muda.txt",
    "logos/nothing.txt",
]


def atomic_write_bytes(path: pathlib.Path, content: bytes, executable: bool = False) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    mode = 0o755 if executable else 0o644
    if path.exists() and not executable:
        with contextlib.suppress(OSError):
            mode = stat.S_IMODE(path.stat().st_mode)
    fd, tmp = tempfile.mkstemp(prefix=f".{path.name}.", dir=str(path.parent))
    try:
        with os.fdopen(fd, "wb") as fh:
            fh.write(content)
            fh.flush()
            os.fsync(fh.fileno())
        os.chmod(tmp, mode)
        os.replace(tmp, path)
    except Exception:
        with contextlib.suppress(OSError):
            os.unlink(tmp)
        raise


def resolve_dirs(payload: dict) -> tuple[pathlib.Path, pathlib.Path, pathlib.Path]:
    module_dir = pathlib.Path(payload.get("moduleDir") or pathlib.Path(__file__).resolve().parent)
    config_dir = pathlib.Path(
        payload.get("configDir")
        or os.environ.get("MUDA_USER_DIR")
        or (pathlib.Path(os.environ.get("XDG_CONFIG_HOME") or (pathlib.Path.home() / ".config")) / "muda")
    )
    state_dir = pathlib.Path(
        payload.get("stateDir")
        or os.environ.get("MUDA_STATE_DIR")
        or (pathlib.Path(os.environ.get("XDG_STATE_HOME") or (pathlib.Path.home() / ".local" / "state")) / "muda")
    )
    return module_dir, config_dir, state_dir


def cmd_apply(payload: dict) -> int:
    module_dir, config_dir, state_dir = resolve_dirs(payload)
    settings = payload.get("settings") if isinstance(payload.get("settings"), dict) else {}

    state_file = state_dir / "fetch-state.json"
    prev_state = {}
    if state_file.is_file():
        with contextlib.suppress(Exception):
            parsed = json.loads(state_file.read_text(encoding="utf-8"))
            if isinstance(parsed, dict):
                prev_state = parsed
    prev_managed = prev_state.get("managedFiles")
    managed_files: set[str] = set(prev_managed) if isinstance(prev_managed, list) else set()

    fetch_dst = config_dir / "fetch"
    configs_dst = fetch_dst / "configs"
    logos_dst = fetch_dst / "logos"
    configs_dst.mkdir(parents=True, exist_ok=True)
    logos_dst.mkdir(parents=True, exist_ok=True)

    # Copy runner, configs, and logos so deleting the module folder never breaks `fastfetch`.
    atomic_write_bytes(fetch_dst / "run.sh", (module_dir / "run.sh").read_bytes(), executable=True)
    managed_files.add("run.sh")
    if (module_dir / "windows-logo.txt").is_file():
        atomic_write_bytes(fetch_dst / "windows-logo.txt", (module_dir / "windows-logo.txt").read_bytes())
        managed_files.add("windows-logo.txt")

    for cf in sorted((module_dir / "configs").glob("*.json")):
        atomic_write_bytes(configs_dst / cf.name, cf.read_bytes())
        managed_files.add(f"configs/{cf.name}")

    for lf in sorted((module_dir / "logos").glob("*")):
        if lf.is_file():
            atomic_write_bytes(logos_dst / lf.name, lf.read_bytes())
            managed_files.add(f"logos/{lf.name}")

    line_toggles = {
        "title": "showTitle",
        "os": "showOs",
        "kernel": "showKernel",
        "uptime": "showUptime",
        "shell": "showShell",
        "terminal": "showTerminal",
        "de": "showDe",
        "wm": "showWm",
        "resolution": "showResolution",
        "cpu": "showCpu",
        "gpu": "showGpu",
        "memory": "showMemory",
        "disk": "showDisk",
        "colors": "showColors",
    }
    line_texts = {
        "title": "titleText",
        "os": "osText",
        "kernel": "kernelText",
        "shell": "shellText",
        "terminal": "terminalText",
        "de": "deText",
        "wm": "wmText",
    }

    lines_out = {}
    for mod_id, toggle_key in line_toggles.items():
        entry = {}
        if settings.get(toggle_key, True) is False:
            entry["enabled"] = False
        text_key = line_texts.get(mod_id)
        if text_key:
            raw_txt = settings.get(text_key, "")
            if isinstance(raw_txt, str):
                clean_txt = raw_txt.replace("\r", "").replace("\n", "").replace("\0", "").strip()
                if clean_txt:
                    entry["text"] = clean_txt
        if entry:
            lines_out[mod_id] = entry

    custom_logo = settings.get("customLogo", "")
    if isinstance(custom_logo, str):
        custom_logo = custom_logo.replace("\r", "").replace("\n", "").replace("\0", "").strip()
    else:
        custom_logo = ""

    out_settings = {
        "runOnOpen": settings.get("runOnOpen", True) is not False,
        "showUserHost": settings.get("showUserHost", False) is True,
        "customLogo": custom_logo,
        "lines": lines_out,
    }
    atomic_write_bytes(
        fetch_dst / "settings.json",
        (json.dumps(out_settings, indent=2, sort_keys=True) + "\n").encode("utf-8"),
    )
    managed_files.add("settings.json")

    atomic_write_bytes(
        state_file,
        (json.dumps({"format": 1, "managedFiles": sorted(managed_files)}, indent=2, sort_keys=True) + "\n").encode("utf-8"),
    )
    return 0


def cmd_undo(payload: dict) -> int:
    _, config_dir, state_dir = resolve_dirs(payload)

    state_file = state_dir / "fetch-state.json"
    state = {}
    if state_file.is_file():
        with contextlib.suppress(Exception):
            parsed = json.loads(state_file.read_text(encoding="utf-8"))
            if isinstance(parsed, dict):
                state = parsed

    # Remove ONLY files muda recorded writing under configDir/fetch/ (never rmtree user configs/logos).
    fetch_dst = config_dir / "fetch"
    root_resolved = fetch_dst.resolve(strict=False)
    raw_managed = state.get("managedFiles")
    managed_list = raw_managed if isinstance(raw_managed, list) else DEFAULT_MANAGED_FILES

    for rel in managed_list:
        if not isinstance(rel, str) or not rel or rel.startswith("/") or ".." in pathlib.PurePosixPath(rel).parts:
            continue
        p = fetch_dst / rel
        try:
            (root_resolved / rel).parent.resolve(strict=False).relative_to(root_resolved)
        except ValueError:
            continue
        if p.exists() or p.is_symlink():
            with contextlib.suppress(OSError):
                p.unlink()

    for sub in ("configs", "logos"):
        with contextlib.suppress(OSError):
            (fetch_dst / sub).rmdir()
    with contextlib.suppress(OSError):
        fetch_dst.rmdir()

    cache_base = pathlib.Path(os.environ.get("XDG_CACHE_HOME") or (pathlib.Path.home() / ".cache"))
    fetch_cache = cache_base / "muda" / "fetch"
    for prof in ("default", "nothing", "windows"):
        for ext in (".json", ".stamp"):
            with contextlib.suppress(OSError):
                (fetch_cache / f"{prof}{ext}").unlink()
    with contextlib.suppress(OSError):
        fetch_cache.rmdir()

    with contextlib.suppress(OSError):
        state_file.unlink()
    return 0


def cmd_check(payload: dict) -> int:
    _, config_dir, _ = resolve_dirs(payload)

    if not shutil.which("fastfetch"):
        print("fastfetch binary not found on PATH", file=sys.stderr)
        return 1

    fetch_dir = config_dir / "fetch"
    runner = fetch_dir / "run.sh"
    if not runner.is_file():
        print(f"missing managed fetch runner: {runner}", file=sys.stderr)
        return 1

    for name in ("default.json", "nothing.json", "windows.json"):
        cf = fetch_dir / "configs" / name
        if not cf.is_file():
            print(f"missing fetch config: {cf}", file=sys.stderr)
            return 1
        try:
            json.loads(cf.read_text(encoding="utf-8"))
        except Exception as exc:
            print(f"invalid fetch config {name}: {exc}", file=sys.stderr)
            return 1

    env = os.environ.copy()
    env["MUDA_PROFILE"] = "windows"
    proc = subprocess.run(["bash", str(runner), "--pipe", "true"], env=env, capture_output=True, text=True)
    if proc.returncode != 0:
        msg = (proc.stderr or proc.stdout or "fastfetch check failed").strip().splitlines()
        print(msg[0] if msg else "fastfetch check failed", file=sys.stderr)
        return 1
    return 0


def main(argv: list[str]) -> int:
    if len(argv) < 2:
        print("usage: hook.py <apply|undo|check>", file=sys.stderr)
        return 2
    action = argv[1]
    raw = sys.stdin.read()
    payload = json.loads(raw) if raw.strip() else {}
    if not isinstance(payload, dict):
        payload = {}
    if action == "apply":
        return cmd_apply(payload)
    if action == "undo":
        return cmd_undo(payload)
    if action == "check":
        return cmd_check(payload)
    print(f"unknown action: {action}", file=sys.stderr)
    return 2


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
