#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Apply hook for the pointer (shake to find) module. Idempotent; safe to run twice.
set -euo pipefail

python3 -c '
import json, os, pathlib, subprocess, sys

payload = json.loads(sys.stdin.read() or "{}")
cfg = payload.get("settings") or {}
config_dir = pathlib.Path(payload.get("configDir") or (pathlib.Path.home() / ".config" / "muda"))
plugins_dir = pathlib.Path(payload.get("pluginsDir") or "")
so_path = plugins_dir / "dynamic-cursors.so"
built_for = plugins_dir / "dynamic-cursors.built-for"

if not so_path.is_file():
    print(f"missing plugin: {so_path}", file=sys.stderr)
    sys.exit(1)

if not built_for.is_file():
    print(f"missing plugin build stamp: {built_for}", file=sys.stderr)
    sys.exit(1)

lines = built_for.read_text(encoding="utf-8").splitlines()
if len(lines) < 2:
    print("malformed dynamic-cursors.built-for", file=sys.stderr)
    sys.exit(1)

stamp_commit = lines[0].strip()
try:
    stamp_size = int(lines[1].strip())
except ValueError:
    print("malformed size in dynamic-cursors.built-for", file=sys.stderr)
    sys.exit(1)

if so_path.stat().st_size != stamp_size:
    print("dynamic-cursors.so size mismatch with dynamic-cursors.built-for", file=sys.stderr)
    sys.exit(1)

sig = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", "")
if sig:
    running_commit = sig.split("_", 1)[0]
    if not running_commit or running_commit != stamp_commit:
        print("dynamic-cursors.so was built for another Hyprland version", file=sys.stderr)
        sys.exit(1)

threshold = float(cfg.get("threshold", 4.0))
base = float(cfg.get("base", 4.0))
speed = float(cfg.get("speed", 4.0))
limit = float(cfg.get("limit", 8.0))
timeout_ms = int(cfg.get("timeout", 600))

config_dir.mkdir(parents=True, exist_ok=True)
out_file = config_dir / "pointer.json"
out_file.write_text(
    json.dumps(
        {
            "enabled": True,
            "threshold": threshold,
            "base": base,
            "speed": speed,
            "limit": limit,
            "timeout": timeout_ms,
        },
        indent=2,
        sort_keys=True,
    ) + "\n",
    encoding="utf-8",
)

if sig:
    so_lua = json.dumps(str(so_path))
    lua = (
        f"pcall(hl.plugin.load, {so_lua}); "
        "pcall(hl.config, { plugin = { dynamic_cursors = { mode = \"none\", ignore_warps = false, shake = { "
        f"enabled = true, threshold = {threshold}, base = {base}, speed = {speed}, "
        f"limit = {limit}, timeout = {timeout_ms} "
        "}, hyprcursor = { nearest = 0, resolution = 256, fallback = \"left_ptr\" } } } })"
    )
    subprocess.run(["hyprctl", "eval", lua], check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
'
