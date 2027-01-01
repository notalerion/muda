#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Module lifecycle hooks (apply, undo, check) for `terminal` (kitty)."""

from __future__ import annotations

import contextlib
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
    "command_end.py",
    "paste.py",
    "themes/default.conf",
    "themes/nothing.conf",
    "themes/windows.conf",
    "themes/windows-light.conf",
]


DEFAULT_FONT = "JetBrainsMono Nerd Font"
DEFAULT_PADDING = 10


def sanitize_font_family(raw: object) -> str:
    default_font = DEFAULT_FONT
    if not isinstance(raw, str):
        return default_font
    # Strip newlines, NULs, quotes, comment and escape chars to prevent kitty.conf directive injection.
    cleaned = re.sub(r'[\r\n\0"#\\]+', "", raw).strip()
    if not cleaned or len(cleaned) > 120:
        return default_font
    return cleaned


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
        elif hooks.catches(pid, signal.SIGUSR1):
            os.kill(pid, signal.SIGUSR1)


def kitty_conf() -> Path:
    return hooks.xdg("CONFIG") / "kitty" / "kitty.conf"


def user_chose(option: str, their_conf: str) -> bool:
    """Their lines stand above our block, where kitty would let ours win"""
    return re.search(rf"^\s*{option}\s", their_conf, re.M) is not None


def cmd_apply(payload: dict) -> None:
    if not payload.get("consentGranted"):
        raise ValueError("consent required before modifying kitty.conf")
    source = Path(payload.get("moduleDir") or Path(__file__).resolve().parent) / "kitty"
    config_dir = hooks.config_dir(payload)
    styles = hooks.styles_of(payload if payload.get("profile") else {"styles": hooks.read(config_dir / "active-profile").split()})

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
    for part in (*(source / "themes").glob("*.conf"), source / "windows_tabs.py", source / "windows_menu.qml", source / "command_end.py", source / "paste.py"):
        lay(str(part.relative_to(source)), part.read_text(encoding="utf-8"))

    # Materialize base kitty.conf under user configDir with purely relative includes (zero release paths).
    base_lines = [
        line for line in (source / "kitty.conf").read_text(encoding="utf-8").splitlines()
        if not line.strip().startswith("include ")
    ]
    managed_includes = [
        "include themes/default.conf",
        "include current-theme.conf",
        "include tint.conf",
        "include settings.conf",
        "include remote-control.conf",
        "include user.conf",
    ]
    lay("kitty.conf", "\n".join([*base_lines, f"map ctrl+v kitten {term_cfg_dir / 'paste.py'}", f"watcher {term_cfg_dir / 'windows_tabs.py'}", f"watcher {term_cfg_dir / 'command_end.py'}", *managed_includes]) + "\n")

    theme = hooks.terminal_colours([*styles, "default"], mode, source / "themes")
    if theme is None:
        raise ValueError("missing colours: kitty/themes/default.conf")
    hooks.link(f"themes/{theme.name}", term_cfg_dir / "current-theme.conf")
    managed_files.add("current-theme.conf")

    # Write sanitized settings.conf (overrides base defaults, still overridden by user.conf).
    font_family = sanitize_font_family(settings.get("fontFamily"))
    font_size = hooks.clamp(settings.get("fontSize"), 8.0, 24.0, 12.0)
    bg_opacity = hooks.clamp(settings.get("backgroundOpacity"), 0.5, 1.0, 0.88)
    padding = hooks.clamp(settings.get("padding"), 0, 32, DEFAULT_PADDING)
    cursor_trail = 1 if settings.get("cursorTrail", True) is not False else 0
    scrollback = hooks.clamp(settings.get("scrollbackLines"), 1000, 100000, 20000)
    tells_the_end = settings.get("commandEnd", True) is not False and not user_chose("notify_on_cmd_finish", new_text)
    remote_control = settings.get("remoteControl", False) is True
    live_reload = settings.get("liveReload", True) is not False

    look = hooks.profile_says(styles, "terminal")
    if font_family == DEFAULT_FONT:
        font_family = hooks.installed_font(look.get("font", []), DEFAULT_FONT)
    if padding == DEFAULT_PADDING:
        padding = look.get("padding", DEFAULT_PADDING)

    lay("settings.conf", "\n".join([
        "# Managed by muda terminal module (changes via Settings / muda CLI; user.conf loads after this).",
        f'font_family family="{font_family}"',
        f"font_size {font_size:g}",
        f"background_opacity {bg_opacity:.2f}",
        f"window_padding_width {padding}",
        f"cursor_trail {cursor_trail}",
        f"scrollback_lines {scrollback}",
        *(["notify_on_cmd_finish unfocused 30 command true muda-command-end"] if tells_the_end else []),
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
        hooks.signal_open(("kitty",), signal.SIGUSR1)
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
    hooks.run("terminal", apply=cmd_apply, undo=cmd_undo, check=cmd_check)
