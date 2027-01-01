# SPDX-License-Identifier: GPL-3.0-or-later
"""Shake the pointer to find it: the plugin dynamic-cursors, loaded into the running Hyprland with the settings of the module; at the next start plugins/dynamic-cursors/load.lua reads them"""
import json
import os
import subprocess
from pathlib import Path

import hooks

USUAL = {"threshold": 4.0, "base": 4.0, "speed": 4.0, "limit": 8.0, "timeout": 600}


def plugin_of(asked: dict) -> Path:
    return Path(asked.get("pluginsDir") or "") / "dynamic-cursors.so"


def told(lua: str) -> None:
    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        subprocess.run(["hyprctl", "eval", lua], check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def check(asked: dict) -> None:
    plugin = plugin_of(asked)
    stamp = plugin.with_suffix(".built-for")
    for file in (plugin, stamp):
        if not file.is_file():
            raise ValueError(f"missing {file}")
    commit, size = (*hooks.read(stamp).split(), "", "")[:2]
    if size != str(plugin.stat().st_size):
        raise ValueError("dynamic-cursors.so is not the file that was built")
    running = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", "")
    if running and running.split("_", 1)[0] != commit:
        raise ValueError("dynamic-cursors.so was built for another Hyprland version")


def apply(asked: dict) -> None:
    check(asked)
    given = hooks.settings_of(asked)
    shake = {"enabled": True, **{name: type(usual)(given.get(name, usual)) for name, usual in USUAL.items()}}
    hooks.write_json(hooks.config_dir(asked) / "pointer.json", shake)
    words = ", ".join(f"{name} = {json.dumps(value)}" for name, value in shake.items())
    told(f"pcall(hl.plugin.load, {json.dumps(str(plugin_of(asked)))}); "
         f'pcall(hl.config, {{ plugin = {{ dynamic_cursors = {{ mode = "none", ignore_warps = false, shake = {{ {words} }}, '
         'hyprcursor = { nearest = 0, resolution = 256, fallback = "left_ptr" } } } })')


def undo(asked: dict) -> None:
    (hooks.config_dir(asked) / "pointer.json").unlink(missing_ok=True)
    told('pcall(hl.config, { plugin = { dynamic_cursors = { mode = "none", shake = { enabled = false } } } })')


if __name__ == "__main__":
    hooks.run("pointer", apply=apply, undo=undo, check=check)
