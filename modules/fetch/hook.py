#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Module lifecycle hooks (apply, undo, check) for `fetch` (fastfetch)."""

from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import hooks  # noqa: E402

STATE_FILENAME = "fetch-state.json"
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


def one_line(text: object) -> str:
    return re.sub(r"[\r\n\0]", "", text).strip() if isinstance(text, str) else ""


def cmd_apply(payload: dict) -> None:
    module_dir = Path(payload.get("moduleDir") or Path(__file__).resolve().parent)
    settings = hooks.settings_of(payload)
    state_file = hooks.state_dir(payload) / STATE_FILENAME
    managed_files = set((hooks.read_json(state_file) or {}).get("managedFiles") or [])
    fetch_dst = hooks.config_dir(payload) / "fetch"

    # Copies, so that deleting the module folder never breaks `fastfetch`
    sources = [module_dir / "run.sh", module_dir / "windows-logo.txt", *(module_dir / "configs").glob("*.json"), *(module_dir / "logos").glob("*")]
    for source in filter(Path.is_file, sources):
        name = str(source.relative_to(module_dir))
        hooks.write(fetch_dst / name, source.read_bytes(), executable=name == "run.sh")
        managed_files.add(name)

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
        text = one_line(settings.get(line_texts.get(mod_id)))
        if text:
            entry["text"] = text
        if entry:
            lines_out[mod_id] = entry

    out_settings = {
        "runOnOpen": settings.get("runOnOpen", True) is not False,
        "showUserHost": settings.get("showUserHost", False) is True,
        "customLogo": one_line(settings.get("customLogo")),
        "lines": lines_out,
    }
    hooks.write_json(fetch_dst / "settings.json", out_settings)
    managed_files.add("settings.json")
    hooks.write_json(state_file, {"format": 1, "managedFiles": sorted(managed_files)})


def cmd_undo(payload: dict) -> None:
    state_file = hooks.state_dir(payload) / STATE_FILENAME
    listed = (hooks.read_json(state_file) or {}).get("managedFiles")
    hooks.take_away(hooks.config_dir(payload) / "fetch", listed if isinstance(listed, list) else DEFAULT_MANAGED_FILES)
    cache = hooks.xdg("CACHE") / "muda" / "fetch"
    hooks.take_away(cache, [f.name for ending in ("*.json", "*.stamp") for f in cache.glob(ending)])
    state_file.unlink(missing_ok=True)


def cmd_check(payload: dict) -> None:
    if not shutil.which("fastfetch"):
        raise ValueError("fastfetch binary not found on PATH")
    fetch_dir = hooks.config_dir(payload) / "fetch"
    runner = fetch_dir / "run.sh"
    if not runner.is_file():
        raise ValueError(f"missing managed fetch runner: {runner}")
    for config in {fetch_dir / "configs" / "default.json", *(fetch_dir / "configs").glob("*.json")}:
        json.loads(config.read_text(encoding="utf-8"))
    tried = subprocess.run(["bash", str(runner), "--pipe", "true"], env={**os.environ, "MUDA_PROFILE": "default"}, capture_output=True, text=True)
    if tried.returncode != 0:
        raise ValueError(((tried.stderr or tried.stdout).strip() or "fastfetch check failed").splitlines()[0])


if __name__ == "__main__":
    hooks.run("fetch", apply=cmd_apply, undo=cmd_undo, check=cmd_check)
