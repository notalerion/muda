#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Check hook for the pointer module.
set -euo pipefail

python3 -c '
import json, os, pathlib, sys

payload = json.loads(sys.stdin.read() or "{}")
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
'
