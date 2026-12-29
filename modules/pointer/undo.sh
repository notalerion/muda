#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Undo hook for the pointer module. Safe to run even if plugin is not loaded.
set -euo pipefail

python3 -c '
import json, os, pathlib, subprocess, sys

payload = json.loads(sys.stdin.read() or "{}")
config_dir = pathlib.Path(payload.get("configDir") or (pathlib.Path.home() / ".config" / "muda"))
out_file = config_dir / "pointer.json"
if out_file.exists():
    out_file.unlink()

if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", ""):
    lua = "pcall(hl.config, { plugin = { dynamic_cursors = { mode = \"none\", shake = { enabled = false } } } })"
    subprocess.run(["hyprctl", "eval", lua], check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
'
