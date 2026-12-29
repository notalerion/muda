#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Module lifecycle hooks (apply, undo, check, reload) for `terminal` (kitty)."""

from __future__ import annotations

import contextlib
import glob
import json
import os
import pathlib
import re
import shutil
import signal
import stat
import subprocess
import sys
import tempfile

BEGIN_MARK = "# >>> muda terminal module (managed; undo removes this block) >>>"
END_MARK = "# <<< muda terminal module <<<"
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
    payload_prefix: str,
    new_block: str | None,
) -> tuple[bool, str, str]:
    """Safely insert, replace, or remove an exact 3-line managed block.

    Only matches a single block consisting of:
      begin_mark
      <one line starting with payload_prefix>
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
    if not mid.startswith(payload_prefix):
        return False, existing_text, "unexpected line inside muda managed block"

    before = "".join(lines[:bi])
    after = "".join(lines[ei + 1 :])
    if new_block is None:
        return True, f"{before}{after}", ""
    return True, f"{before}{new_block}{after}", ""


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


def clamp_float(val: object, lo: float, hi: float, default: float) -> float:
    try:
        if isinstance(val, bool):
            return default
        return max(lo, min(hi, float(val)))
    except Exception:
        return default


def clamp_int(val: object, lo: int, hi: int, default: int) -> int:
    try:
        if isinstance(val, bool):
            return default
        return max(lo, min(hi, int(val)))
    except Exception:
        return default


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
    folder = pathlib.Path(os.environ.get("XDG_RUNTIME_DIR") or "/nonexistent") / "muda-unused-shells"
    for entry in folder.glob("[0-9]*"):
        pid = int(entry.name)
        try:
            same = pathlib.Path(f"/proc/{pid}/comm").read_text().strip() == "zsh" and os.stat(f"/proc/{pid}").st_uid == os.getuid()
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


def cmd_apply(payload: dict) -> int:
    if not payload.get("consentGranted"):
        print("consent required before modifying kitty.conf", file=sys.stderr)
        return 1

    module_dir, config_dir, state_dir = resolve_dirs(payload)
    profile = str(payload.get("profile") or "").strip()
    if not profile:
        ap = config_dir / "active-profile"
        if ap.is_file():
            with contextlib.suppress(OSError):
                profile = ap.read_text(encoding="utf-8").strip()
    if not re.fullmatch(r"[a-z0-9_-]+", profile) or not (module_dir / "kitty" / "themes" / f"{profile}.conf").is_file():
        profile = "default"

    mode = str(payload.get("mode") or "dark").strip()
    if mode not in ("dark", "light"):
        mode = "dark"

    settings = payload.get("settings") if isinstance(payload.get("settings"), dict) else {}

    # Validate user kitty.conf managed markers BEFORE modifying anything so a damaged block aborts cleanly.
    xdg_cfg = pathlib.Path(os.environ.get("XDG_CONFIG_HOME") or (pathlib.Path.home() / ".config"))
    kitty_conf_path = xdg_cfg / "kitty" / "kitty.conf"
    kitty_target = resolve_write_target(kitty_conf_path)

    term_cfg_dir = config_dir / "terminal"
    if config_dir.resolve(strict=False) == (xdg_cfg / "muda").resolve(strict=False):
        include_target = "../muda/terminal/kitty.conf"
    else:
        include_target = str(term_cfg_dir / "kitty.conf")

    block = f"{BEGIN_MARK}\ninclude {include_target}\n{END_MARK}\n"
    existing_text = kitty_target.read_text(encoding="utf-8") if kitty_target.is_file() else ""
    ok_block, new_text, block_err = update_managed_block(
        existing_text, BEGIN_MARK, END_MARK, "include ", block
    )
    if not ok_block:
        print(f"refusing to modify {kitty_conf_path}: {block_err}", file=sys.stderr)
        return 1

    state_file = state_dir / "terminal-state.json"
    prev_state = {}
    if state_file.is_file():
        with contextlib.suppress(Exception):
            parsed = json.loads(state_file.read_text(encoding="utf-8"))
            if isinstance(parsed, dict):
                prev_state = parsed

    prev_managed = prev_state.get("managedFiles")
    managed_files: set[str] = set(prev_managed) if isinstance(prev_managed, list) else set()

    themes_dst = term_cfg_dir / "themes"
    themes_src = module_dir / "kitty" / "themes"
    themes_dst.mkdir(parents=True, exist_ok=True)

    for tf in sorted(themes_src.glob("*.conf")):
        atomic_write(themes_dst / tf.name, tf.read_text(encoding="utf-8"))
        managed_files.add(f"themes/{tf.name}")

    # Materialize base kitty.conf under user configDir with purely relative includes (zero release paths).
    base_conf_src = module_dir / "kitty" / "kitty.conf"
    base_lines = [
        line for line in base_conf_src.read_text(encoding="utf-8").splitlines()
        if not line.strip().startswith("include ")
    ]
    managed_includes = [
        "include themes/default.conf",
        "include current-theme.conf",
        "include settings.conf",
        "include remote-control.conf",
        "include user.conf",
    ]
    atomic_write(term_cfg_dir / "kitty.conf", "\n".join(base_lines + [f"watcher {term_cfg_dir / 'windows_tabs.py'}"] + managed_includes) + "\n")
    managed_files.add("kitty.conf")

    # The title row of the windows style. A watcher is loaded by its full name; asleep in other styles.
    for name in ("windows_tabs.py", "windows_menu.qml"):
        atomic_write(term_cfg_dir / name, (module_dir / "kitty" / name).read_text(encoding="utf-8"))
        managed_files.add(name)

    # Select active theme via relative symlink inside configDir/terminal/.
    theme_name = f"{profile}.conf"
    if mode == "light" and (themes_dst / f"{profile}-light.conf").is_file():
        theme_name = f"{profile}-light.conf"

    cur_theme = term_cfg_dir / "current-theme.conf"
    tmp_link = term_cfg_dir / f".current-theme.{os.getpid()}.tmp"
    with contextlib.suppress(OSError):
        tmp_link.unlink()
    os.symlink(f"themes/{theme_name}", tmp_link)
    os.replace(tmp_link, cur_theme)
    managed_files.add("current-theme.conf")

    # Write sanitized settings.conf (overrides base defaults, still overridden by user.conf).
    font_family = sanitize_font_family(settings.get("fontFamily"))
    font_size = clamp_float(settings.get("fontSize"), 8.0, 24.0, 12.0)
    bg_opacity = clamp_float(settings.get("backgroundOpacity"), 0.5, 1.0, 0.88)
    padding = clamp_int(settings.get("padding"), 0, 32, 10)
    cursor_trail = 1 if settings.get("cursorTrail", True) is not False else 0
    scrollback = clamp_int(settings.get("scrollbackLines"), 1000, 100000, 20000)
    remote_control = settings.get("remoteControl", False) is True
    live_reload = settings.get("liveReload", True) is not False

    # Windows Terminal: Cascadia, 8 px. Only for what still has the default of module.json
    if profile == "windows":
        if font_family == DEFAULT_FONT:
            font_family = next((f for f in ("Cascadia Mono NF", "Cascadia Mono") if font_installed(f)), font_family)
        padding = 8 if padding == 10 else padding

    settings_conf = "\n".join([
        "# Managed by muda terminal module (changes via Settings / muda CLI; user.conf loads after this).",
        f'font_family family="{font_family}"',
        f"font_size {font_size:g}",
        f"background_opacity {bg_opacity:.2f}",
        f"window_padding_width {padding}",
        f"cursor_trail {cursor_trail}",
        f"scrollback_lines {scrollback}",
    ]) + "\n"
    atomic_write(term_cfg_dir / "settings.conf", settings_conf)
    managed_files.add("settings.conf")

    # Optional socket-only remote control strictly inside $XDG_RUNTIME_DIR (never /tmp).
    rc_path = term_cfg_dir / "remote-control.conf"
    if remote_control:
        rc_content = "\n".join([
            "# Managed by muda terminal module (socket-only under $XDG_RUNTIME_DIR, never /tmp).",
            "allow_remote_control socket-only",
            "listen_on unix:${XDG_RUNTIME_DIR}/muda-kitty",
        ]) + "\n"
        atomic_write(rc_path, rc_content)
        managed_files.add("remote-control.conf")
    else:
        with contextlib.suppress(OSError):
            rc_path.unlink()

    existed_before = (
        bool(prev_state.get("existedBefore"))
        if "existedBefore" in prev_state
        else (kitty_conf_path.exists() or kitty_conf_path.is_symlink())
    )
    backup_path = str(prev_state.get("backupPath", ""))
    if existed_before and not backup_path and kitty_target.is_file():
        bdir = state_dir / "backups"
        bdir.mkdir(parents=True, exist_ok=True)
        bfile = bdir / "kitty.conf.bak"
        shutil.copy2(kitty_target, bfile)
        backup_path = str(bfile)

    atomic_write(kitty_conf_path, new_text)
    atomic_write(
        state_file,
        json.dumps(
            {
                "format": 1,
                "kittyConfPath": str(kitty_conf_path),
                "existedBefore": existed_before,
                "backupPath": backup_path,
                "managedFiles": sorted(managed_files),
            },
            indent=2,
            sort_keys=True,
        ) + "\n",
    )

    if live_reload:
        reload_open_kitty(str(cur_theme))
        restyle_unused_shells()
    return 0


def cmd_undo(payload: dict) -> int:
    _, config_dir, state_dir = resolve_dirs(payload)

    state_file = state_dir / "terminal-state.json"
    state = {}
    if state_file.is_file():
        with contextlib.suppress(Exception):
            parsed = json.loads(state_file.read_text(encoding="utf-8"))
            if isinstance(parsed, dict):
                state = parsed

    xdg_cfg = pathlib.Path(os.environ.get("XDG_CONFIG_HOME") or (pathlib.Path.home() / ".config"))
    kitty_conf_path = pathlib.Path(state.get("kittyConfPath") or (xdg_cfg / "kitty" / "kitty.conf"))
    kitty_target = resolve_write_target(kitty_conf_path)
    existed_before = bool(state.get("existedBefore", True))

    if kitty_target.is_file():
        text = kitty_target.read_text(encoding="utf-8")
        ok_block, cleaned, block_err = update_managed_block(
            text, BEGIN_MARK, END_MARK, "include ", None
        )
        if not ok_block:
            print(f"refusing to modify {kitty_conf_path} during undo: {block_err}", file=sys.stderr)
            return 1
        if not existed_before and not kitty_conf_path.is_symlink() and cleaned.strip() == "":
            with contextlib.suppress(OSError):
                kitty_conf_path.unlink()
            with contextlib.suppress(OSError):
                kitty_conf_path.parent.rmdir()
        elif cleaned != text:
            atomic_write(kitty_conf_path, cleaned)

    # Remove ONLY files muda recorded writing under configDir/terminal/ (preserve user.conf & user themes).
    term_cfg_dir = config_dir / "terminal"
    root_resolved = term_cfg_dir.resolve(strict=False)
    raw_managed = state.get("managedFiles")
    managed_list = raw_managed if isinstance(raw_managed, list) else DEFAULT_MANAGED_FILES

    for rel in managed_list:
        if not isinstance(rel, str) or not rel or rel.startswith("/") or ".." in pathlib.PurePosixPath(rel).parts:
            continue
        p = term_cfg_dir / rel
        try:
            # Validate lexical containment without following a symlink target outside term_cfg_dir.
            (root_resolved / rel).parent.resolve(strict=False).relative_to(root_resolved)
        except ValueError:
            continue
        if p.exists() or p.is_symlink():
            with contextlib.suppress(OSError):
                p.unlink()

    # Remove subdirectories only if completely empty (never rmtree user files).
    with contextlib.suppress(OSError):
        (term_cfg_dir / "themes").rmdir()
    with contextlib.suppress(OSError):
        term_cfg_dir.rmdir()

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

    kitty_bin = shutil.which("kitty")
    if not kitty_bin:
        print("kitty binary not found on PATH", file=sys.stderr)
        return 1

    managed_conf = config_dir / "terminal" / "kitty.conf"
    cur_theme = config_dir / "terminal" / "current-theme.conf"
    if not managed_conf.is_file():
        print(f"missing managed kitty config: {managed_conf}", file=sys.stderr)
        return 1
    if not cur_theme.is_file():
        print(f"missing active kitty theme: {cur_theme}", file=sys.stderr)
        return 1

    code = (
        "from kitty.config import load_config; "
        f"bad = []; load_config({str(managed_conf)!r}, accumulate_bad_lines=bad); "
        "assert not bad, f'kitty config errors: {bad}'"
    )
    proc = subprocess.run([kitty_bin, "+runpy", code], capture_output=True, text=True)
    if proc.returncode != 0:
        msg = (proc.stderr or proc.stdout or "kitty config check failed").strip().splitlines()
        print(msg[-1] if msg else "kitty config check failed", file=sys.stderr)
        return 1
    return 0


def main(argv: list[str]) -> int:
    if len(argv) < 2:
        print("usage: hook.py <apply|undo|check|reload>", file=sys.stderr)
        return 2
    action = argv[1]
    if action == "reload":
        if len(argv) < 3:
            return 2
        reload_open_kitty(argv[2])
        restyle_unused_shells()
        return 0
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
