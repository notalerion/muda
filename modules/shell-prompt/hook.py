#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Module lifecycle hooks (apply, undo, check) for `shell-prompt` (zsh)."""

from __future__ import annotations

import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import hooks  # noqa: E402

BLOCK = hooks.Block("shell-prompt", ("if [ -r ", "[ -r "))
# Fixed and guarded: no path of a release, nothing happens when the file is gone
SOURCE_LINE = (
    'if [ -r "${MUDA_USER_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/muda}/zsh/init.zsh" ]; then '
    'source "${MUDA_USER_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/muda}/zsh/init.zsh"; fi'
)
STATE_FILENAME = "shell-prompt-state.json"
DEFAULT_MANAGED_FILES = [
    "init.zsh",
    "settings.zsh",
    "prompts/default.zsh",
    "prompts/nothing.zsh",
    "prompts/windows.zsh",
]


def zsh_single_quote(raw: object) -> str:
    if not isinstance(raw, str):
        return "''"
    # Strip control chars / newlines so settings.zsh stays single-line data only.
    cleaned = re.sub(r"[\x00-\x1f\x7f]+", "", raw)[:64]
    return "'" + cleaned.replace("'", "'\\''") + "'"


def resolve_zshrc_path() -> Path:
    return Path(os.environ.get("ZDOTDIR", "").strip() or os.environ.get("HOME") or Path.home()) / ".zshrc"


def cmd_apply(payload: dict) -> None:
    if not payload.get("consentGranted"):
        raise ValueError("consent required before modifying ~/.zshrc")
    source = Path(payload.get("moduleDir") or Path(__file__).resolve().parent) / "zsh"
    settings = hooks.settings_of(payload)
    zshrc_path = resolve_zshrc_path()
    new_text = BLOCK.text(zshrc_path, SOURCE_LINE)
    state_file = hooks.state_dir(payload) / STATE_FILENAME
    before = hooks.read_json(state_file) or {}
    managed_files = set(before.get("managedFiles") or [])

    zsh_dst = hooks.config_dir(payload) / "zsh"
    for part in (source / "init.zsh", *(source / "prompts").glob("*.zsh")):
        name = str(part.relative_to(source))
        hooks.write((zsh_dst / name).resolve(), part.read_bytes())
        managed_files.add(name)

    ascii_opt = 1 if settings.get("asciiPrompt", False) is True else 0
    dur_min = hooks.clamp(settings.get("durationThreshold"), 0, 60, 2)
    p10k = 0 if settings.get("powerlevel10k", True) is False else 1
    show_git = 1 if settings.get("showGitBranch", True) is not False else 0
    hist_size = hooks.clamp(settings.get("historySize"), 1000, 200000, 50000)
    win_user_q = zsh_single_quote(settings.get("windowsPromptUser", ""))

    settings_zsh = "\n".join([
        "# Managed by muda shell-prompt module (data only; user.zsh loads last).",
        f"typeset -gi _MUDA_OPT_ASCII={ascii_opt}",
        f"typeset -gi _MUDA_OPT_DURATION_MIN={dur_min}",
        f"typeset -gi _MUDA_OPT_SHOW_GIT={show_git}",
        f"typeset -gi _MUDA_OPT_P10K={p10k}",
        f"typeset -gi _MUDA_OPT_HISTSIZE={hist_size}",
        f"typeset -g _MUDA_OPT_WIN_USER={win_user_q}",
    ]) + "\n"
    hooks.write((zsh_dst / "settings.zsh").resolve(), settings_zsh)
    managed_files.add("settings.zsh")

    kept = BLOCK.put(zshrc_path, new_text, before, state_file.parent / "backups" / "zshrc.bak")
    hooks.write_json(state_file, {"format": 1, "zshrcPath": str(zshrc_path), **kept, "managedFiles": sorted(managed_files)})


def cmd_undo(payload: dict) -> None:
    state_file = hooks.state_dir(payload) / STATE_FILENAME
    state = hooks.read_json(state_file) or {}
    BLOCK.take(Path(state.get("zshrcPath") or resolve_zshrc_path()), state)
    listed = state.get("managedFiles")
    hooks.take_away(hooks.config_dir(payload) / "zsh", listed if isinstance(listed, list) else DEFAULT_MANAGED_FILES)
    BLOCK.forget_copy(state)
    state_file.unlink(missing_ok=True)


def cmd_check(payload: dict) -> None:
    zsh_bin = shutil.which("zsh")
    if not zsh_bin:
        raise ValueError("zsh binary not found on PATH")
    for name in DEFAULT_MANAGED_FILES:
        path = hooks.config_dir(payload) / "zsh" / name
        if not path.is_file():
            raise ValueError(f"missing managed zsh file: {path}")
        tried = subprocess.run([zsh_bin, "-n", str(path)], capture_output=True, text=True)
        if tried.returncode != 0:
            raise ValueError(((tried.stderr or tried.stdout).strip() or f"zsh syntax error in {name}").splitlines()[0])


if __name__ == "__main__":
    hooks.run("shell-prompt", apply=cmd_apply, undo=cmd_undo, check=cmd_check)
