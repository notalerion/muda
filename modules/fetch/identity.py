#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# What the system is called in a style, from the same lines fastfetch shows (configs/STYLE.json and the
# user's own ~/.config/muda/fetch/settings.json), and the graphics cards there really are. Prints JSON.
#   identity.py STYLE [PARENT]
import json
import os
import re
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
# Windows names its versions, the kernel line only has the build
VERSIONS = {"22621": "22H2", "22631": "23H2", "26100": "24H2", "26200": "25H2"}


def lines(style):
    try:
        modules = json.loads((HERE / "configs" / f"{style}.json").read_text())["modules"]
    except (OSError, ValueError, KeyError):
        return None
    out = {m["id"]: m["format"] for m in modules if isinstance(m, dict) and m.get("type") == "custom" and "id" in m}
    try:
        own = json.loads((Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "muda/fetch/settings.json").read_text())["lines"]
        out.update({k: v["text"] for k, v in own.items() if k in out and isinstance(v, dict) and isinstance(v.get("text"), str) and v["text"]})
    except (OSError, ValueError, KeyError, AttributeError):
        pass
    return {k: re.sub(r"\x1b\[[0-9;]*m", "", v) for k, v in out.items()}


def graphics():
    try:
        text = subprocess.run(["lspci", "-mm"], capture_output=True, text=True, env={**os.environ, "LC_ALL": "C"}).stdout
    except OSError:
        return []
    out = []
    for line in text.splitlines():
        parts = re.findall(r'"([^"]*)"', line)
        if len(parts) < 3 or not re.match(r"VGA|3D|Display", parts[0]):
            continue
        maker = next((m for m in ("NVIDIA", "AMD", "Intel") if m.lower() in parts[1].lower()), parts[1])
        # The name people know is in the last brackets: GA106 [GeForce RTX 3060]
        name = (re.findall(r"\[([^\]]+)\]", parts[2]) or [parts[2]])[-1]
        out.append(name if name.lower().startswith(maker.lower()) else f"{maker} {name}")
    return out


def main(args):
    said = next((found for name in [*args, "default"] if re.fullmatch(r"[\w-]+", name) and (found := lines(name))), {})
    kernel = said.get("kernel", "")
    build = re.fullmatch(r"10\.0\.((\d+)(?:\.\d+)?)", kernel)
    print(json.dumps({
        "edition": said.get("os", "Muda"), "kernel": kernel,
        "build": build[1] if build else "", "version": VERSIONS.get(build[2], "") if build else "",
        "graphics": graphics()}))


main(sys.argv[1:])
