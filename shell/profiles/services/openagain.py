#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Which programs are open and where, and opening them again (service openAgain). One line of JSON.

  openagain.py look              { ok, windows }: what is open now
  openagain.py keep FILE         the same, kept in FILE (only the user can read it)
  openagain.py leave FILE        { ok, commands }: the same kept in FILE unless it is "", and what still
                                 runs in the terminals, by the address of their window
  openagain.py open [--take]     windows from stdin: starts the programs and tells Hyprland where
                                 each window belongs (hypr/hyprland/reopen.lua). --take: windows
                                 that are open already are moved instead of started

A window: { class, title, app, command, folder, group, screen, desktop, x, y, w, h, floating, full }.
Places are inside the screen; `desktop` is its number there, never an id of Hyprland. Terminals come
back in their folder, without what ran in them. Programs open their own files and tabs again.
"""
import configparser
import json
import os
import pathlib
import re
import shlex
import subprocess
import sys

sys.path.insert(0, os.environ.get("MUDA_MODULES_ROOT") or str(pathlib.Path(__file__).resolve().parents[3] / "modules"))
import hooks  # noqa: E402

BLOCK = 10000
# One start brings all their windows back
OWN_SESSION = re.compile(r"firefox|librewolf|zen|chrom|brave|vivaldi|opera|edge|code|codium|zed|steam|discord|slack|telegram|spotify", re.I)
TERMINALS = re.compile(r"^(kitty|foot|alacritty|konsole|org\.kde\.konsole|wezterm|org\.wezfurlong\.wezterm|ghostty|com\.mitchellh\.ghostty|xterm)", re.I)
# Ours, and helpers that belong to another window
SKIP = re.compile(r"^(org\.quickshell|muda-(?!notepad|calculator)|polkit|xdg-desktop-portal|gcr-prompter|)$|^org\.quickshell|^muda-task")
SHELLS = re.compile(r"^-?(sh|bash|zsh|fish|dash|ksh|nu|xonsh|elvish)$")
SECRET = re.compile(r"pass(word|wd|phrase)?|token|secret|api[-_]?key", re.I)


def hypr(*args):
    done = subprocess.run(["hyprctl", *args], capture_output=True, text=True, timeout=5)
    return done.stdout


def ask(what):
    return json.loads(hypr("-j", what))


def applications():
    """{ name in lower case: (id, Exec, path) } by file name, StartupWMClass and program"""
    found = {}
    data = [os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share"),
            *(os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":")]
    for root in data:
        for path in sorted(pathlib.Path(root, "applications").glob("**/*.desktop")):
            parser = configparser.ConfigParser(interpolation=None, strict=False, delimiters=("=",))
            try:
                parser.read(path, encoding="utf-8")
                entry = parser["Desktop Entry"]
                words = shlex.split(entry.get("Exec", ""))
            except (configparser.Error, KeyError, ValueError, OSError, UnicodeDecodeError):
                continue
            if not words:
                continue
            app = str(path.relative_to(pathlib.Path(root, "applications"))).replace("/", "-")[:-8]
            for name in (app, entry.get("StartupWMClass", ""), app.split(".")[-1]):
                if name:
                    found.setdefault(name.lower(), app)
    return found


def proc(pid, what):
    try:
        return os.readlink(f"/proc/{pid}/{what}") if what in ("cwd", "exe") else pathlib.Path(f"/proc/{pid}/{what}").read_bytes()
    except OSError:
        return "" if what in ("cwd", "exe") else b""


def folder_of(pid):
    """Where the shell of a terminal is: its youngest child that is a shell"""
    here = proc(pid, "cwd")
    for task in pathlib.Path(f"/proc/{pid}/task").glob("*/children"):
        try:
            for child in task.read_text().split():
                here = proc(child, "cwd") or here
        except OSError:
            pass
    return here


def command_of(pid, app):
    words = [w.decode(errors="replace") for w in proc(pid, "cmdline").split(b"\0") if w]
    if not app:
        return [] if any(SECRET.search(w) for w in words) else words
    # A program with an entry is started by it; only the files it was given are kept
    here = proc(pid, "cwd")
    files = [os.path.join(here, w) for w in words[1:] if not w.startswith("-") and os.path.isfile(os.path.join(here, w))]
    return [f for f in files if not re.search(r"\.(asar|js|py|jar|so)$", f)]


def numbers():
    """{ workspace id: its number on its screen }, the rule of list() in hypr/hyprland/desktops.lua"""
    out, by = {}, {}
    for space in ask("workspaces"):
        if space.get("id", 0) > 0:
            by.setdefault(space["monitor"], []).append(space["id"])
    for ids in by.values():
        for i, one in enumerate(sorted(ids)):
            out[one] = i + 1
    return out


def look():
    screens = {m["id"]: m for m in ask("monitors")}
    number, apps, windows = numbers(), applications(), []
    for win in sorted(ask("clients"), key=lambda w: -w.get("focusHistoryID", 0)):
        kind = win.get("initialClass") or win.get("class") or ""
        if not win.get("mapped", True) or SKIP.search(kind):
            continue
        screen = screens.get(win.get("monitor"), {})
        app = apps.get(kind.lower(), "")
        pid = win.get("pid", 0)
        command = [] if TERMINALS.match(kind) else command_of(pid, app)
        if not app and not command and not TERMINALS.match(kind):
            continue
        scale = screen.get("scale") or 1
        turned = screen.get("transform", 0) % 2
        size = (screen.get("height", 0), screen.get("width", 0)) if turned else (screen.get("width", 0), screen.get("height", 0))
        windows.append({
            "class": kind, "title": win.get("title", "")[:200], "app": app, "command": command,
            "folder": folder_of(pid) if TERMINALS.match(kind) else "", "group": pid,
            "screen": screen.get("description") or screen.get("name", ""), "output": screen.get("name", ""),
            "screenW": round(size[0] / scale), "screenH": round(size[1] / scale),
            "desktop": number.get(win.get("workspace", {}).get("id"), 1),
            "x": win["at"][0] - screen.get("x", 0), "y": win["at"][1] - screen.get("y", 0), "w": win["size"][0], "h": win["size"][1],
            "floating": bool(win.get("floating")), "full": int(win.get("fullscreen") or 0),
            "aside": str(win.get("workspace", {}).get("name", "")).startswith("special:"),
        })
    return windows


def keep(path):
    windows = look()
    hooks.write(pathlib.Path(path), json.dumps({"version": 1, "windows": windows}, ensure_ascii=False), private=True)
    return windows


def processes():
    table = {}
    for path in pathlib.Path("/proc").glob("[0-9]*/stat"):
        try:
            head, _, rest = path.read_text(errors="replace").rpartition(")")
            owner = path.parent.stat().st_uid
        except OSError:
            continue
        ppid, group, _, tty, front = rest.split()[1:6]
        table[int(path.parent.name)] = {"name": head.partition("(")[2], "ppid": int(ppid), "group": int(group), "tty": int(tty), "front": int(front), "owner": owner}
    return table


def command_in(pid, table):
    """What runs in front in a terminal, "" for a shell that waits; of tmux what runs in its panes"""
    for child in (p for p in table.values() if p["ppid"] == pid and p["tty"]):
        front = [(n, p) for n, p in table.items() if p["tty"] == child["tty"] and p["group"] == child["front"] and not SHELLS.match(p["name"])]
        if any(p["name"].startswith("tmux: client") for _, p in front):
            servers = [n for n, p in table.items() if p["name"].startswith("tmux: server") and p["owner"] == os.getuid()]
            panes = {n: p for n, p in table.items() if not p["name"].startswith("tmux: client")}
            found = next(filter(None, (command_in(n, panes) for n in servers)), "")
        else:
            found = words_of(*front[0]) if front else ""
        if found:
            return found
    return ""


def words_of(pid, process):
    said = " ".join(w.decode(errors="replace") for w in proc(pid, "cmdline").split(b"\0") if w)
    return process["name"] if not said or SECRET.search(said) else said[:120]


def commands():
    terminals = [w for w in ask("clients") if TERMINALS.match(w.get("initialClass") or w.get("class") or "")]
    table = processes() if terminals else {}
    running = {pid: command_in(pid, table) for pid in {w.get("pid", 0) for w in terminals}}
    return {w["address"].removeprefix("0x"): running[w.get("pid", 0)] for w in terminals if running[w.get("pid", 0)]}


def leave(path):
    running = commands()
    if path:
        try:
            keep(path)
        except (OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
            print(error, file=sys.stderr)
    return {"ok": True, "commands": running}


def start(win):
    runner = pathlib.Path(__file__).resolve().parents[2] / "assets/run-app.sh"
    if win["app"]:
        command = ["gio", "launch", entry_path(win["app"]), *win["command"]] if entry_path(win["app"]) else []
    else:
        command = list(win["command"])
    if not command:
        return False
    folder = win["folder"] if win.get("folder") and os.path.isdir(win["folder"]) else os.path.expanduser("~")
    if TERMINALS.match(win["class"]) and win["app"]:
        words = exec_words(win["app"])  # gio starts in its own folder
        command = words or command
    subprocess.Popen([*([str(runner)] if runner.exists() else []), *command], cwd=folder, start_new_session=True,
                     stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return True


def entry_path(app):
    data = [os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share"),
            *(os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":")]
    for root in data:
        base = pathlib.Path(root, "applications")
        for path in (base / f"{app}.desktop", base / f"{app.replace('-', '/', 1)}.desktop"):
            if path.is_file():
                return str(path)
    return ""


def exec_words(app):
    text = pathlib.Path(entry_path(app)).read_text(errors="replace") if entry_path(app) else ""
    line = re.search(r"^Exec=(.+)$", text, re.M)
    return [w for w in shlex.split(line[1]) if not re.fullmatch(r"%[a-zA-Z]", w)] if line else []


def open_again(windows, take):
    windows = [w for w in windows if isinstance(w, dict) and w.get("class")][:60]
    here = [w.get("initialClass") or w.get("class") for w in ask("clients")] if take else []
    # Places first: a fast program must not be quicker than its place
    path = pathlib.Path(os.environ["XDG_RUNTIME_DIR"]) / "muda-places.json"
    with open(os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w") as file:
        json.dump({"take": take, "windows": windows}, file, ensure_ascii=False)
    hypr("eval", f'require("hyprland.reopen").expect({json.dumps(str(path))})')
    started, groups, failed = 0, set(), []
    for win in windows:
        if win["class"] in here:
            here.remove(win["class"])
            continue
        if win.get("group") in groups and OWN_SESSION.search(win["class"]):
            continue
        groups.add(win.get("group"))
        if start(win):
            started += 1
        else:
            failed.append(win["class"])
    return {"ok": True, "started": started, "failed": failed}


def main(args):
    if args[:1] == ["look"]:
        return {"ok": True, "windows": look()}
    if args[:1] == ["keep"] and len(args) == 2:
        return {"ok": True, "count": len(keep(args[1]))}
    if args[:1] == ["leave"] and len(args) == 2:
        return leave(args[1])
    if args[:1] == ["open"]:
        return open_again(json.loads(sys.stdin.readline() or "[]"), "--take" in args)
    sys.exit(__doc__)


if __name__ == "__main__":
    try:
        print(json.dumps(main(sys.argv[1:]), ensure_ascii=False))
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
        print(json.dumps({"ok": False, "error": str(error)}))
