#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Module lifecycle hooks (apply, undo, check) for `shell-prompt` (zsh)."""

from __future__ import annotations

import contextlib
import json
import os
import pathlib
import re
import shutil
import stat
import subprocess
import sys
import tempfile

BEGIN_MARK = "# >>> muda shell-prompt module (managed; undo removes this block) >>>"
END_MARK = "# <<< muda shell-prompt module <<<"
DEFAULT_MANAGED_FILES = [
    "init.zsh",
    "settings.zsh",
    "prompts/default.zsh",
    "prompts/nothing.zsh",
    "prompts/windows.zsh",
]


def resolve_write_target(path: pathlib.Path) -> pathlib.Path:
    """Follow symlinks so editing a dotfiles-linked file preserves the symlink."""
    if path.is_symlink():
        return path.resolve(strict=False)
    return path


def atomic_write(path: pathlib.Path, content: str, default_mode: int = 0o644) -> None:
    """Atomically write text to path (or symlink target), preserving existing file mode."""
    target = resolve_write_target(path)
    target.parent.mkdir(parents=True, exist_ok=True)
    mode = default_mode
    if target.exists():
        with contextlib.suppress(OSError):
            mode = stat.S_IMODE(target.stat().st_mode)
    fd, tmp = tempfile.mkstemp(prefix=f".{target.name}.", dir=str(target.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(content)
            fh.flush()
            os.fsync(fh.fileno())
        os.chmod(tmp, mode)
        os.replace(tmp, target)
    except Exception:
        with contextlib.suppress(OSError):
            os.unlink(tmp)
        raise


def update_managed_block(
    existing_text: str,
    begin_mark: str,
    end_mark: str,
    allowed_prefixes: tuple[str, ...],
    new_block: str | None,
) -> tuple[bool, str, str]:
    """Safely insert, replace, or remove an exact 3-line managed block.

    Only matches a single block consisting of:
      begin_mark
      <one line starting with an allowed prefix>
      end_mark
    If markers are missing their partner, duplicated, or wrap unexpected lines,
    changes nothing and returns (False, existing_text, reason).
    """
    lines = existing_text.splitlines(keepends=True)
    begins = [i for i, ln in enumerate(lines) if ln.rstrip("\r\n") == begin_mark]
    ends = [i for i, ln in enumerate(lines) if ln.rstrip("\r\n") == end_mark]

    if not begins and not ends:
        if new_block is None:
            return True, existing_text, ""
        sep = "\n" if existing_text and not existing_text.endswith("\n") else ""
        return True, f"{existing_text}{sep}{new_block}", ""

    if len(begins) != 1 or len(ends) != 1:
        return False, existing_text, "malformed or duplicated muda managed block markers"

    bi, ei = begins[0], ends[0]
    if ei != bi + 2:
        return False, existing_text, "managed block markers do not enclose a single managed line"

    mid = lines[bi + 1].rstrip("\r\n")
    if not any(mid.startswith(pref) for pref in allowed_prefixes):
        return False, existing_text, "unexpected line inside muda managed block"

    before = "".join(lines[:bi])
    after = "".join(lines[ei + 1 :])
    if new_block is None:
        return True, f"{before}{after}", ""
    return True, f"{before}{new_block}{after}", ""


def clamp_int(val: object, lo: int, hi: int, default: int) -> int:
    try:
        if isinstance(val, bool):
            return default
        return max(lo, min(hi, int(val)))
    except Exception:
        return default


def zsh_single_quote(raw: object) -> str:
    if not isinstance(raw, str):
        return "''"
    # Strip control chars / newlines so settings.zsh stays single-line data only.
    cleaned = re.sub(r"[\x00-\x1f\x7f]+", "", raw)[:64]
    return "'" + cleaned.replace("'", "'\\''") + "'"


def resolve_dirs(payload: dict) -> tuple[pathlib.Path, pathlib.Path, pathlib.Path]:
    module_dir = pathlib.Path(payload.get("moduleDir") or pathlib.Path(__file__).resolve().parent)
    config_dir = pathlib.Path(
        payload.get("configDir")
        or os.environ.get("MUDA_USER_DIR")
        or (pathlib.Path(os.environ.get("XDG_CONFIG_HOME") or (pathlib.Path.home() / ".config")) / "muda")
    )
    state_dir = pathlib.Path(
        payload.get("stateDir")
        or os.environ.get("MUDA_STATE_DIR")
        or (pathlib.Path(os.environ.get("XDG_STATE_HOME") or (pathlib.Path.home() / ".local" / "state")) / "muda")
    )
    return module_dir, config_dir, state_dir


def resolve_zshrc_path() -> pathlib.Path:
    zdotdir = os.environ.get("ZDOTDIR", "").strip()
    if zdotdir:
        return pathlib.Path(zdotdir) / ".zshrc"
    return pathlib.Path(os.environ.get("HOME") or str(pathlib.Path.home())) / ".zshrc"


def cmd_apply(payload: dict) -> int:
    if not payload.get("consentGranted"):
        print("consent required before modifying ~/.zshrc", file=sys.stderr)
        return 1

    module_dir, config_dir, state_dir = resolve_dirs(payload)
    settings = payload.get("settings") if isinstance(payload.get("settings"), dict) else {}

    zshrc_path = resolve_zshrc_path()
    zshrc_target = resolve_write_target(zshrc_path)

    # Guarded fixed user-config include: zero release paths, zero hardcoded home paths, exit 0 when absent.
    source_line = (
        'if [ -r "${MUDA_USER_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/muda}/zsh/init.zsh" ]; then '
        'source "${MUDA_USER_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/muda}/zsh/init.zsh"; fi'
    )
    block = f"{BEGIN_MARK}\n{source_line}\n{END_MARK}\n"
    existing_text = zshrc_target.read_text(encoding="utf-8") if zshrc_target.is_file() else ""
    ok_block, new_text, block_err = update_managed_block(
        existing_text, BEGIN_MARK, END_MARK, ("if [ -r ", "[ -r "), block
    )
    if not ok_block:
        print(f"refusing to modify {zshrc_path}: {block_err}", file=sys.stderr)
        return 1

    state_file = state_dir / "shell-prompt-state.json"
    prev_state = {}
    if state_file.is_file():
        with contextlib.suppress(Exception):
            parsed = json.loads(state_file.read_text(encoding="utf-8"))
            if isinstance(parsed, dict):
                prev_state = parsed

    prev_managed = prev_state.get("managedFiles")
    managed_files: set[str] = set(prev_managed) if isinstance(prev_managed, list) else set()

    # Materialize self-contained zsh files under configDir/zsh/ (never references release dir).
    zsh_dst = config_dir / "zsh"
    prompts_dst = zsh_dst / "prompts"
    prompts_dst.mkdir(parents=True, exist_ok=True)

    atomic_write(zsh_dst / "init.zsh", (module_dir / "zsh" / "init.zsh").read_text(encoding="utf-8"))
    managed_files.add("init.zsh")
    for pf in sorted((module_dir / "zsh" / "prompts").glob("*.zsh")):
        atomic_write(prompts_dst / pf.name, pf.read_text(encoding="utf-8"))
        managed_files.add(f"prompts/{pf.name}")

    ascii_opt = 1 if settings.get("asciiPrompt", False) is True else 0
    dur_min = clamp_int(settings.get("durationThreshold"), 0, 60, 2)
    p10k = 0 if settings.get("powerlevel10k", True) is False else 1
    show_git = 1 if settings.get("showGitBranch", True) is not False else 0
    hist_size = clamp_int(settings.get("historySize"), 1000, 200000, 50000)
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
    atomic_write(zsh_dst / "settings.zsh", settings_zsh)
    managed_files.add("settings.zsh")

    existed_before = (
        bool(prev_state.get("existedBefore"))
        if "existedBefore" in prev_state
        else (zshrc_path.exists() or zshrc_path.is_symlink())
    )
    backup_path = str(prev_state.get("backupPath", ""))
    if existed_before and not backup_path and zshrc_target.is_file():
        bdir = state_dir / "backups"
        bdir.mkdir(parents=True, exist_ok=True)
        bfile = bdir / "zshrc.bak"
        shutil.copy2(zshrc_target, bfile)
        backup_path = str(bfile)

    atomic_write(zshrc_path, new_text)
    atomic_write(
        state_file,
        json.dumps(
            {
                "format": 1,
                "zshrcPath": str(zshrc_path),
                "existedBefore": existed_before,
                "backupPath": backup_path,
                "managedFiles": sorted(managed_files),
            },
            indent=2,
            sort_keys=True,
        ) + "\n",
    )
    return 0


def cmd_undo(payload: dict) -> int:
    _, config_dir, state_dir = resolve_dirs(payload)

    state_file = state_dir / "shell-prompt-state.json"
    state = {}
    if state_file.is_file():
        with contextlib.suppress(Exception):
            parsed = json.loads(state_file.read_text(encoding="utf-8"))
            if isinstance(parsed, dict):
                state = parsed

    zshrc_path = pathlib.Path(state.get("zshrcPath") or str(resolve_zshrc_path()))
    zshrc_target = resolve_write_target(zshrc_path)
    existed_before = bool(state.get("existedBefore", True))

    if zshrc_target.is_file():
        text = zshrc_target.read_text(encoding="utf-8")
        ok_block, cleaned, block_err = update_managed_block(
            text, BEGIN_MARK, END_MARK, ("if [ -r ", "[ -r "), None
        )
        if not ok_block:
            print(f"refusing to modify {zshrc_path} during undo: {block_err}", file=sys.stderr)
            return 1
        if not existed_before and not zshrc_path.is_symlink() and cleaned.strip() == "":
            with contextlib.suppress(OSError):
                zshrc_path.unlink()
        elif cleaned != text:
            atomic_write(zshrc_path, cleaned)

    # Remove ONLY files muda recorded writing under configDir/zsh/ (preserve user.zsh & user prompts).
    zsh_dst = config_dir / "zsh"
    root_resolved = zsh_dst.resolve(strict=False)
    raw_managed = state.get("managedFiles")
    managed_list = raw_managed if isinstance(raw_managed, list) else DEFAULT_MANAGED_FILES

    for rel in managed_list:
        if not isinstance(rel, str) or not rel or rel.startswith("/") or ".." in pathlib.PurePosixPath(rel).parts:
            continue
        p = zsh_dst / rel
        try:
            (root_resolved / rel).parent.resolve(strict=False).relative_to(root_resolved)
        except ValueError:
            continue
        if p.exists() or p.is_symlink():
            with contextlib.suppress(OSError):
                p.unlink()

    # Remove subdirectories only if completely empty (never rmtree user files).
    with contextlib.suppress(OSError):
        (zsh_dst / "prompts").rmdir()
    with contextlib.suppress(OSError):
        zsh_dst.rmdir()

    backup_path = str(state.get("backupPath", ""))
    if backup_path:
        bp = pathlib.Path(backup_path)
        with contextlib.suppress(OSError):
            bp.unlink()
        with contextlib.suppress(OSError):
            bp.parent.rmdir()

    with contextlib.suppress(OSError):
        state_file.unlink()
    return 0


def cmd_check(payload: dict) -> int:
    _, config_dir, _ = resolve_dirs(payload)

    zsh_bin = shutil.which("zsh")
    if not zsh_bin:
        print("zsh binary not found on PATH", file=sys.stderr)
        return 1

    zsh_dir = config_dir / "zsh"
    required = [
        zsh_dir / "init.zsh",
        zsh_dir / "settings.zsh",
        zsh_dir / "prompts" / "default.zsh",
        zsh_dir / "prompts" / "nothing.zsh",
        zsh_dir / "prompts" / "windows.zsh",
    ]
    for f in required:
        if not f.is_file():
            print(f"missing managed zsh file: {f}", file=sys.stderr)
            return 1
        proc = subprocess.run([zsh_bin, "-n", str(f)], capture_output=True, text=True)
        if proc.returncode != 0:
            msg = (proc.stderr or proc.stdout or f"zsh syntax error in {f.name}").strip().splitlines()
            print(msg[0] if msg else f"zsh syntax error in {f.name}", file=sys.stderr)
            return 1
    return 0


def main(argv: list[str]) -> int:
    if len(argv) < 2:
        print("usage: hook.py <apply|undo|check>", file=sys.stderr)
        return 2
    action = argv[1]
    raw = sys.stdin.read()
    payload = json.loads(raw) if raw.strip() else {}
    if not isinstance(payload, dict):
        payload = {}
    if action == "apply":
        return cmd_apply(payload)
    if action == "undo":
        return cmd_undo(payload)
    if action == "check":
        return cmd_check(payload)
    print(f"unknown action: {action}", file=sys.stderr)
    return 2


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
