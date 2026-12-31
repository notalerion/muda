#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Module lifecycle hooks (apply, undo, check, reload) for `terminal` (kitty)."""

from __future__ import annotations

import contextlib
import glob
import json
import os
import re
import shutil
import signal
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import hooks  # noqa: E402

BLOCK = hooks.Block("terminal", ("include ",))
STATE_FILENAME = "terminal-state.json"
DEFAULT_MANAGED_FILES = [
    "kitty.conf",
    "current-theme.conf",
    "settings.conf",
    "remote-control.conf",
    "windows_tabs.py",
    "windows_menu.qml",
    "themes/default.conf",
    "themes/nothing.conf",
    "themes/windows.conf",
    "themes/windows-light.conf",
]


DEFAULT_FONT = "JetBrainsMono Nerd Font"


def font_installed(name: str) -> bool:
    try:
        out = subprocess.run(["fc-list", f":family={name}", "family"], capture_output=True, text=True, timeout=5)
        return bool(out.stdout.strip())
    except (OSError, subprocess.SubprocessError):
        return False


def sanitize_font_family(raw: object) -> str:
    default_font = DEFAULT_FONT
    if not isinstance(raw, str):
        return default_font
    # Strip newlines, NULs, quotes, comment and escape chars to prevent kitty.conf directive injection.
    cleaned = re.sub(r'[\r\n\0"#\\]+', "", raw).strip()
    if not cleaned or len(cleaned) > 120:
        return default_font
    return cleaned


def process_catches_sigusr1(pid: int) -> bool:
    """Return True only if /proc/<pid>/status SigCgt shows SIGUSR1 has a handler."""
    sigusr1_bit = 1 << (int(signal.SIGUSR1) - 1)
    try:
        with open(f"/proc/{pid}/status", "r", encoding="utf-8", errors="ignore") as fh:
            for line in fh:
                if line.startswith("SigCgt:"):
                    mask = int(line.split(":", 1)[1].strip(), 16)
                    return (mask & sigusr1_bit) != 0
    except (OSError, ValueError):
        return False
    return False


def restyle_unused_shells() -> None:
    """Terminals without a command yet draw their picture again in the new style (shell-prompt/zsh/init.zsh)."""
    folder = Path(os.environ.get("XDG_RUNTIME_DIR") or "/nonexistent") / "muda-unused-shells"
    for entry in folder.glob("[0-9]*"):
        pid = int(entry.name)
        try:
            same = Path(f"/proc/{pid}/comm").read_text().strip() == "zsh" and os.stat(f"/proc/{pid}").st_uid == os.getuid()
        except OSError:
            same = False
        if not same:
            entry.unlink(missing_ok=True)  # closed without a word
        elif process_catches_sigusr1(pid):
            os.kill(pid, signal.SIGUSR1)


def reload_open_kitty(theme_path: str) -> None:
    runtime_dir = os.environ.get("XDG_RUNTIME_DIR", "").strip()
    wayland_display = os.environ.get("WAYLAND_DISPLAY", "").strip()
    xdg_cfg_env = os.environ.get("XDG_CONFIG_HOME", "").strip()
    home_env = os.environ.get("HOME", "").strip()
    kitty_bin = shutil.which("kitty")

    if runtime_dir and kitty_bin:
        for sock in sorted(glob.glob(os.path.join(runtime_dir, "muda-kitty*"))):
            try:
                st = os.stat(sock)
                if not stat.S_ISSOCK(st.st_mode):
                    continue
            except OSError:
                continue
            with contextlib.suppress(Exception):
                subprocess.run(
                    [kitty_bin, "@", "--to", f"unix:{sock}", "set-colors", "--all", "--configured", theme_path],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    timeout=2,
                    check=False,
                )

    # Session-scoped SIGUSR1 reloads kitty.conf + included theme/settings even with remote control off.
    # Only signal processes whose SigCgt bitmask confirms SIGUSR1 is caught (never kill starting kitty).
    uid = os.getuid()
    for entry in os.listdir("/proc"):
        if not entry.isdigit():
            continue
        pid = int(entry)
        if pid == os.getpid():
            continue
        proc_dir = f"/proc/{pid}"
        try:
            if os.stat(proc_dir).st_uid != uid:
                continue
            with open(f"{proc_dir}/comm", "r", encoding="utf-8", errors="ignore") as f:
                if f.read().strip() != "kitty":
                    continue
            if not process_catches_sigusr1(pid):
                continue
            with open(f"{proc_dir}/environ", "rb") as f:
                raw_env = f.read().split(b"\0")
        except OSError:
            continue
        penv = {}
        for item in raw_env:
            if b"=" in item:
                k, v = item.split(b"=", 1)
                penv[k.decode("utf-8", "ignore")] = v.decode("utf-8", "ignore")
        if runtime_dir and penv.get("XDG_RUNTIME_DIR", "") != runtime_dir:
            continue
        if wayland_display and penv.get("WAYLAND_DISPLAY", "") != wayland_display:
            continue
        if xdg_cfg_env:
            if penv.get("XDG_CONFIG_HOME", "") != xdg_cfg_env:
                continue
        elif home_env and penv.get("HOME", "") != home_env:
            continue
        with contextlib.suppress(OSError):
            os.kill(pid, signal.SIGUSR1)


def kitty_conf() -> Path:
    return hooks.xdg("CONFIG") / "kitty" / "kitty.conf"


def cmd_apply(payload: dict) -> None:
    if not payload.get("consentGranted"):
        raise ValueError("consent required before modifying kitty.conf")
    source = Path(payload.get("moduleDir") or Path(__file__).resolve().parent) / "kitty"
    config_dir = hooks.config_dir(payload)
    profile = str(payload.get("profile") or "").strip()
    if not profile:
        profile = hooks.read(config_dir / "active-profile").strip()
    if not re.fullmatch(r"[a-z0-9_-]+", profile) or not (source / "themes" / f"{profile}.conf").is_file():
        profile = "default"

    mode = str(payload.get("mode") or "dark").strip()
    if mode not in ("dark", "light"):
        mode = "dark"

    settings = hooks.settings_of(payload)
    term_cfg_dir = config_dir / "terminal"
    beside = config_dir.resolve() == (hooks.xdg("CONFIG") / "muda").resolve()
    include_target = "../muda/terminal/kitty.conf" if beside else term_cfg_dir / "kitty.conf"
    kitty_conf_path = kitty_conf()
    new_text = BLOCK.text(kitty_conf_path, f"include {include_target}")

    state_file = hooks.state_dir(payload) / STATE_FILENAME
    before = hooks.read_json(state_file) or {}
    managed_files = set(before.get("managedFiles") or [])

    def lay(name: str, text: str) -> None:
        hooks.write((term_cfg_dir / name).resolve(), text)
        managed_files.add(name)

    # The title row of the windows style. A watcher is loaded by its full name; asleep in other styles.
    for part in (*(source / "themes").glob("*.conf"), source / "windows_tabs.py", source / "windows_menu.qml"):
        lay(str(part.relative_to(source)), part.read_text(encoding="utf-8"))

    # Materialize base kitty.conf under user configDir with purely relative includes (zero release paths).
    base_lines = [
        line for line in (source / "kitty.conf").read_text(encoding="utf-8").splitlines()
        if not line.strip().startswith("include ")
    ]
    managed_includes = [
        "include themes/default.conf",
        "include current-theme.conf",
        "include settings.conf",
        "include remote-control.conf",
        "include user.conf",
    ]
    lay("kitty.conf", "\n".join([*base_lines, f"watcher {term_cfg_dir / 'windows_tabs.py'}", *managed_includes]) + "\n")

    theme_name = f"{profile}.conf"
    if mode == "light" and (source / "themes" / f"{profile}-light.conf").is_file():
        theme_name = f"{profile}-light.conf"
    cur_theme = term_cfg_dir / "current-theme.conf"
    hooks.link(f"themes/{theme_name}", cur_theme)
    managed_files.add("current-theme.conf")

    # Write sanitized settings.conf (overrides base defaults, still overridden by user.conf).
    font_family = sanitize_font_family(settings.get("fontFamily"))
    font_size = hooks.clamp(settings.get("fontSize"), 8.0, 24.0, 12.0)
    bg_opacity = hooks.clamp(settings.get("backgroundOpacity"), 0.5, 1.0, 0.88)
    padding = hooks.clamp(settings.get("padding"), 0, 32, 10)
    cursor_trail = 1 if settings.get("cursorTrail", True) is not False else 0
    scrollback = hooks.clamp(settings.get("scrollbackLines"), 1000, 100000, 20000)
    remote_control = settings.get("remoteControl", False) is True
    live_reload = settings.get("liveReload", True) is not False

    # Windows Terminal: Cascadia, 8 px. Only for what still has the default of module.json
    if profile == "windows":
        if font_family == DEFAULT_FONT:
            font_family = next((f for f in ("Cascadia Mono NF", "Cascadia Mono") if font_installed(f)), font_family)
        padding = 8 if padding == 10 else padding

    lay("settings.conf", "\n".join([
        "# Managed by muda terminal module (changes via Settings / muda CLI; user.conf loads after this).",
        f'font_family family="{font_family}"',
        f"font_size {font_size:g}",
        f"background_opacity {bg_opacity:.2f}",
        f"window_padding_width {padding}",
        f"cursor_trail {cursor_trail}",
        f"scrollback_lines {scrollback}",
    ]) + "\n")

    # Optional socket-only remote control strictly inside $XDG_RUNTIME_DIR (never /tmp).
    if remote_control:
        lay("remote-control.conf", "\n".join([
            "# Managed by muda terminal module (socket-only under $XDG_RUNTIME_DIR, never /tmp).",
            "allow_remote_control socket-only",
            "listen_on unix:${XDG_RUNTIME_DIR}/muda-kitty",
        ]) + "\n")
    else:
        (term_cfg_dir / "remote-control.conf").unlink(missing_ok=True)

    kept = BLOCK.put(kitty_conf_path, new_text, before, state_file.parent / "backups" / "kitty.conf.bak")
    hooks.write_json(state_file, {"format": 1, "kittyConfPath": str(kitty_conf_path), **kept, "managedFiles": sorted(managed_files)})

    if live_reload:
        reload_open_kitty(str(cur_theme))
        restyle_unused_shells()


def cmd_undo(payload: dict) -> None:
    state_file = hooks.state_dir(payload) / STATE_FILENAME
    state = hooks.read_json(state_file) or {}
    kitty_conf_path = Path(state.get("kittyConfPath") or kitty_conf())
    BLOCK.take(kitty_conf_path, state)
    if not state.get("existedBefore", True) and not kitty_conf_path.exists():
        with contextlib.suppress(OSError):
            kitty_conf_path.parent.rmdir()
    listed = state.get("managedFiles")
    hooks.take_away(hooks.config_dir(payload) / "terminal", listed if isinstance(listed, list) else DEFAULT_MANAGED_FILES)
    BLOCK.forget_copy(state)
    state_file.unlink(missing_ok=True)


def cmd_check(payload: dict) -> None:
    kitty_bin = shutil.which("kitty")
    if not kitty_bin:
        raise ValueError("kitty binary not found on PATH")
    managed_conf = hooks.config_dir(payload) / "terminal" / "kitty.conf"
    for path in (managed_conf, managed_conf.with_name("current-theme.conf")):
        if not path.is_file():
            raise ValueError(f"missing managed kitty file: {path}")
    code = (
        "from kitty.config import load_config; "
        f"bad = []; load_config({str(managed_conf)!r}, accumulate_bad_lines=bad); "
        "assert not bad, f'kitty config errors: {bad}'"
    )
    tried = subprocess.run([kitty_bin, "+runpy", code], capture_output=True, text=True)
    if tried.returncode != 0:
        raise ValueError(((tried.stderr or tried.stdout).strip() or "kitty config check failed").splitlines()[-1])


if __name__ == "__main__":
    if sys.argv[1:2] == ["reload"] and len(sys.argv) > 2:
        reload_open_kitty(sys.argv[2])
        restyle_unused_shells()
    else:
        hooks.run("terminal", apply=cmd_apply, undo=cmd_undo, check=cmd_check)
