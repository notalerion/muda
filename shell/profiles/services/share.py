#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# From: https://github.com/hyprwm/xdg-desktop-portal-hyprland/blob/v1.5.0/src/shared/ScreencopyShared.cpp, what it tells a picker and expects
#   share.py [--allow-token]   the portal asks what a program may see: our shell shows the choice, else Hyprland's own picker does
#   share.py register          at the sign-in: for this session the portal asks us, unless the user has an xdph.conf
import json
import os
import re
import socket
import subprocess
import sys

UNIT = "xdg-desktop-portal-hyprland.service"
SHELL_ANSWERS_WITHIN = 3
SHELL_LIVES_WITHIN = 60
THEIR_CONFIG = "MUDA_CONFIG_HOME"


def windows_of(text):
    for entry in filter(None, text.split("[HA>]")):
        ident, rest = entry.split("[HC>]", 1)
        app, rest = rest.split("[HT>]", 1)
        title, address = rest.rsplit("[HE>]", 1)
        yield {"id": int(ident), "app": app, "title": title, "address": format(int(address), "x")}


def screens_of(raw):
    while raw:
        length, raw = raw.split(b":", 1)
        name, raw = raw[: int(length)], raw[int(length) + 1 :]
        place, raw = raw.split(b";", 1)
        _, _, width, height = map(int, place.split(b":"))
        yield {"name": name.decode(), "width": width, "height": height}


def question(arguments):
    return {
        "windows": list(windows_of(os.environ.get("XDPH_WINDOW_SHARING_LIST", ""))),
        "screens": list(screens_of(os.environb.get(b"XDPH_OUTPUT_SHARING_LIST", b""))),
        "remember": "--allow-token" in arguments,
    }


def area_on(screen, area):
    left, top = max(0, int(area["x"])), max(0, int(area["y"]))
    width = min(int(area["width"]), screen["width"] - left)
    height = min(int(area["height"]), screen["height"] - top)
    return (left, top, width, height) if width > 0 and height > 0 else None


def selection(asked, answer):
    """The line for the portal; None when it is not one of the things that were asked about."""
    kind, chosen = answer.get("kind"), None
    if kind == "window" and answer.get("id") in [w["id"] for w in asked["windows"]]:
        chosen = f"window:{answer['id']}"
    screen = next((s for s in asked["screens"] if s["name"] == answer.get("screen")), None)
    if kind == "screen" and screen:
        chosen = f"screen:{screen['name']}"
    if kind == "region" and screen and (area := area_on(screen, answer["area"])):
        chosen = f"region:{screen['name']}@{','.join(map(str, area))}"
    return chosen and f"[SELECTION]{'r' if answer.get('remember') is True else ''}/{chosen}"


def ask_shell(asked):
    """What the person chose, {} for nothing; an error when there is no shell that can ask."""
    place = f"{os.environ['XDG_RUNTIME_DIR']}/muda-share-{os.environ['HYPRLAND_INSTANCE_SIGNATURE']}.sock"
    with socket.socket(socket.AF_UNIX) as shell:
        shell.settimeout(SHELL_ANSWERS_WITHIN)
        shell.connect(place)
        shell.sendall(json.dumps(asked).encode() + b"\n")
        for line in shell.makefile("r", encoding="utf-8"):
            shell.settimeout(SHELL_LIVES_WITHIN)
            said = json.loads(line)
            if "answer" in said:
                return said["answer"] or {}
    raise ConnectionError("the shell ended")


def own_picker(arguments):
    theirs = os.environ.pop(THEIR_CONFIG, None)
    if theirs is not None:
        os.environ.pop("XDG_CONFIG_HOME", None)
    if theirs:
        os.environ["XDG_CONFIG_HOME"] = theirs
    os.execvp("hyprland-share-picker", ["hyprland-share-picker", *arguments])


def pick(arguments):
    try:
        asked = question(arguments)
        line = selection(asked, ask_shell(asked))
    except (OSError, ValueError, KeyError, TypeError, AttributeError) as error:
        print(f"share.py: {error!r}, Hyprland's own picker comes", file=sys.stderr)
        own_picker(arguments)
    if line:
        print(line)


def quoted(text):
    return '"' + re.sub(r'(["\\])', r"\\\1", text).replace("%", "%%") + '"'


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(f"{path}.new", "w", encoding="utf-8") as file:
        file.write(text)
    os.replace(f"{path}.new", path)


def systemctl(*words):
    subprocess.run(["systemctl", "--user", *words], check=False, stderr=subprocess.DEVNULL)


def register():
    runtime, me = os.environ.get("XDG_RUNTIME_DIR", ""), os.path.realpath(__file__)
    if not runtime.startswith("/") or not os.access(me, os.X_OK):
        return
    config = os.environ.get("XDG_CONFIG_HOME", "")
    drop_in = f"{runtime}/systemd/user/{UNIT}.d/muda-share.conf"
    known = os.path.exists(drop_in)
    if os.path.lexists(f"{config or os.path.expanduser('~/.config')}/hypr/xdph.conf"):
        if known:
            os.remove(drop_in)
            systemctl("daemon-reload")
        return
    write(f"{runtime}/muda-portal/hypr/xdph.conf", f"screencopy {{\n    custom_picker_binary = {me}\n}}\n")
    write(drop_in, f"[Service]\nEnvironment={quoted(f'XDG_CONFIG_HOME={runtime}/muda-portal')} {quoted(f'{THEIR_CONFIG}={config}')}\n")
    systemctl("daemon-reload")
    if not known:
        systemctl("try-restart", UNIT)


if __name__ == "__main__":
    register() if sys.argv[1:] == ["register"] else pick(sys.argv[1:])
