#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Module hooks (apply, undo, check) for the terminals beside kitty.

The palette of a style is the kitty theme in modules/terminal/kitty/themes: the only place
where terminal colours are written down. From it each program gets a file of its own in
USER/terminals/. The program's own config gets one marked line that reads that file, only
for installed programs and only for the files the user agreed to; undo takes the line away.
`default` empties our files, so the programs look as the user left them.
"""
import contextlib
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
MARK = "muda terminals module (managed line; undo removes it)"
XDG = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")


def read(path):
    try:
        return path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return ""


def write(path, text):
    """Whole or not at all; a link stays a link"""
    path = path.resolve()
    path.parent.mkdir(parents=True, exist_ok=True)
    handle, name = tempfile.mkstemp(dir=path.parent, prefix=".muda-")
    try:
        with os.fdopen(handle, "w", encoding="utf-8") as out:
            out.write(text)
        os.chmod(name, path.stat().st_mode & 0o777 if path.exists() else 0o644)
        os.replace(name, path)
    except BaseException:
        with contextlib.suppress(OSError):
            os.unlink(name)
        raise


def output(*command):
    try:
        return subprocess.run(command, capture_output=True, text=True, timeout=5).stdout
    except (OSError, subprocess.SubprocessError):
        return ""


def palette(style, mode):
    folder = HERE.parent / "terminal/kitty/themes"
    for name in ([f"{style}-light"] if mode == "light" else []) + [style]:
        text = read(folder / f"{name}.conf")
        if text:
            found = dict(re.findall(r"^(\w+)\s+(#[0-9a-fA-F]{6})\s*$", text, re.M))
            return found if len([k for k in found if re.fullmatch(r"color\d+", k)]) == 16 else None
    return None


def looks(style):
    """What the style's profile file says under "terminal"; what is not there is as in modules/terminal"""
    own = json.loads(read(HERE.parents[1] / "themes/profiles" / f"{style}.json") or "{}").get("terminal", {})
    names = [*own.get("font", []), "JetBrainsMono Nerd Font"]
    font = next((n for n in names if output("fc-list", f":family={n}", "family").strip()), "monospace")
    return {"font": font, "pad": own.get("padding", 10), "opacity": own.get("opacity", 0.88)}


def foot(c, look):
    bare = {k: v[1:] for k, v in c.items()}
    # Since 1.26 the part is called colors-dark, and "colors" shows a warning
    version = re.search(r"(\d+)\.(\d+)", output("foot", "--version"))
    part = "colors-dark" if version and tuple(map(int, version.groups())) >= (1, 26) else "colors"
    return "\n".join([
        f"font={look['font']}:size=12", f"pad={look['pad']}x{look['pad']}",
        f"[{part}]", f"alpha={look['opacity']}", f"foreground={bare['foreground']}", f"background={bare['background']}",
        f"selection-foreground={bare['selection_foreground']}", f"selection-background={bare['selection_background']}",
        *(f"regular{i}={bare[f'color{i}']}" for i in range(8)), *(f"bright{i}={bare[f'color{i + 8}']}" for i in range(8)),
        "[cursor]", "style=beam"]) + "\n"


NAMES = ("black", "red", "green", "yellow", "blue", "magenta", "cyan", "white")


def alacritty(c, look):
    return "\n".join([
        "[font]", "size = 12.0", f"normal = {{ family = {json.dumps(look['font'])} }}",
        "[window]", f"padding = {{ x = {look['pad']}, y = {look['pad']} }}", f"opacity = {look['opacity']}",
        "[cursor]", 'style = { shape = "Beam" }',
        "[colors.primary]", f'foreground = "{c["foreground"]}"', f'background = "{c["background"]}"',
        "[colors.cursor]", f'cursor = "{c["cursor"]}"', f'text = "{c["cursor_text_color"]}"',
        "[colors.selection]", f'text = "{c["selection_foreground"]}"', f'background = "{c["selection_background"]}"',
        "[colors.normal]", *(f'{n} = "{c[f"color{i}"]}"' for i, n in enumerate(NAMES)),
        "[colors.bright]", *(f'{n} = "{c[f"color{i + 8}"]}"' for i, n in enumerate(NAMES))]) + "\n"


def wezterm(c, look):
    def colours(first):
        return "{ " + ", ".join(json.dumps(c[f"color{i}"]) for i in range(first, first + 8)) + " }"

    def tab(kind):
        return f'{{ bg_color = "{c[kind + "_tab_background"]}", fg_color = "{c[kind + "_tab_foreground"]}" }}'

    # What the user set stays: only empty places are filled
    return f'''local ours = {{
  font_size = 12.0,
  window_background_opacity = {look["opacity"]},
  window_padding = {{ left = {look["pad"]}, right = {look["pad"]}, top = {look["pad"]}, bottom = {look["pad"]} }},
  default_cursor_style = "SteadyBar",
  window_frame = {{ active_titlebar_bg = "{c["tab_bar_background"]}", inactive_titlebar_bg = "{c["tab_bar_background"]}" }},
  colors = {{
    foreground = "{c["foreground"]}", background = "{c["background"]}",
    cursor_bg = "{c["cursor"]}", cursor_border = "{c["cursor"]}", cursor_fg = "{c["cursor_text_color"]}",
    selection_fg = "{c["selection_foreground"]}", selection_bg = "{c["selection_background"]}",
    ansi = {colours(0)},
    brights = {colours(8)},
    tab_bar = {{ background = "{c["tab_bar_background"]}", active_tab = {tab("active")}, inactive_tab = {tab("inactive")}, new_tab = {tab("inactive")} }},
  }},
}}
return function(config)
  local ok, wezterm = pcall(require, "wezterm")
  if ok then ours.font = wezterm.font({json.dumps(look["font"])}) end
  if config.color_scheme then ours.colors = nil end
  for key, value in pairs(ours) do
    if config[key] == nil then config[key] = value end
  end
  return config
end
'''


def ghostty(c, look):
    return "\n".join([
        f"font-family = {look['font']}", "font-size = 12", f"window-padding-x = {look['pad']}", f"window-padding-y = {look['pad']}",
        f"background-opacity = {look['opacity']}", "cursor-style = bar",
        f"background = {c['background']}", f"foreground = {c['foreground']}",
        f"cursor-color = {c['cursor']}", f"cursor-text = {c['cursor_text_color']}",
        f"selection-foreground = {c['selection_foreground']}", f"selection-background = {c['selection_background']}",
        *(f"palette = {i}={c[f'color{i}']}" for i in range(16))]) + "\n"



def own_line(line):
    """For formats without a comment behind a value: the mark is a line of its own above"""
    return lambda text, target: f"# {MARK}\n{line.format(target)}\n{text}"


def alacritty_line(text, target):
    if re.search(r"^\s*(general\s*\.\s*)?import\s*=", text, re.M):
        raise ValueError(f"alacritty.toml has an import list of its own; add {target} to it")
    table = re.search(r"^\s*\[\s*general\s*\][^\n]*\n?", text, re.M)
    if table:
        before = text[:table.end()] if text[:table.end()].endswith("\n") else text[:table.end()] + "\n"
        return f"{before}import = [{json.dumps(target)}] # {MARK}\n{text[table.end():]}"
    return f"general.import = [{json.dumps(target)}] # {MARK}\n{text}"


def wezterm_line(text, target):
    call = f"dofile({json.dumps(target)})"
    if not text.strip():
        return f"return {call}({{}}) -- {MARK}\n"
    last = re.search(r"^return[ \t]+([A-Za-z_]\w*)[ \t]*;?\s*\Z", text, re.M)
    if not last:
        raise ValueError("wezterm.lua does not end with `return config`; use there: " + call + "(config)")
    return f"{text[:last.start()]}{call}({last[1]}) -- {MARK}\n{text[last.start():]}"


def in_use(*paths):
    """The file the program reads now: a new one further ahead would hide it"""
    return next((p for p in paths if p.exists()), paths[0])


# command: (our file, the user's file, its path in module.json, content, how the line gets in, content for `default`)
PROGRAMS = {
    "foot": ("foot.ini", lambda: XDG / "foot/foot.ini", "~/.config/foot/foot.ini", foot, own_line("include={}"), ""),
    "alacritty": ("alacritty.toml", lambda: in_use(XDG / "alacritty/alacritty.toml", XDG / "alacritty.toml", Path.home() / ".alacritty.toml"), "~/.config/alacritty/alacritty.toml", alacritty, alacritty_line, ""),
    "wezterm": ("wezterm.lua", lambda: in_use(XDG / "wezterm/wezterm.lua", Path.home() / ".wezterm.lua"), "~/.config/wezterm/wezterm.lua", wezterm, wezterm_line, "return function(config) return config end\n"),
    "ghostty": ("ghostty", lambda: XDG / "ghostty/config", "~/.config/ghostty/config", ghostty, own_line("theme = {}"), ""),
}


def without(text):
    lines, out = text.splitlines(keepends=True), []
    skip = False
    for line in lines:
        if skip:
            skip = False
            continue
        if line.rstrip("\r\n") == f"# {MARK}":
            skip = True
        elif not line.rstrip("\r\n").endswith(MARK):
            out.append(line)
    return "".join(out)


def reload_ghostty():
    """Ghostty reads its config again on SIGUSR2; one that does not catch it is left alone"""
    for entry in Path("/proc").glob("[0-9]*"):
        try:
            if entry.stat().st_uid != os.getuid() or read(entry / "comm").strip() not in ("ghostty", ".ghostty-wrapped"):
                continue
            environment = (entry / "environ").read_bytes().split(b"\0")
            if f"XDG_RUNTIME_DIR={os.environ.get('XDG_RUNTIME_DIR', '')}".encode() not in environment \
                    or f"WAYLAND_DISPLAY={os.environ.get('WAYLAND_DISPLAY', '')}".encode() not in environment:
                continue
            caught = int(re.search(r"^SigCgt:\s*(\w+)", read(entry / "status"), re.M)[1], 16)
            if caught >> (signal.SIGUSR2 - 1) & 1:
                os.kill(int(entry.name), signal.SIGUSR2)
        except (OSError, TypeError, UnicodeDecodeError):
            continue


def apply(payload, folder, state):
    style, mode = str(payload.get("profile") or "default"), str(payload.get("mode") or "dark")
    if not re.fullmatch(r"[A-Za-z0-9_-]+", style):
        raise ValueError("not a style")
    colours = None if style == "default" else palette(style, mode)
    look = looks(style)
    agreed = payload.get("consentedPaths") or []
    problems = []
    for command, (ours, theirs, consent, content, line, empty) in PROGRAMS.items():
        if consent not in agreed or not shutil.which(command):
            continue
        target, user = folder / ours, theirs()
        text = read(user)
        if MARK not in text:
            try:
                changed = line(text, str(target))
            except ValueError as error:
                problems.append(f"{command}: {error}")
                continue
            if command not in state:
                state[command] = {"file": str(user), "existed": user.exists()}
                write(folder / "state.json", json.dumps(state, indent=2) + "\n")
        else:
            changed = text
        # First our file: a line that points at nothing is an error in some of them
        write(target, content(colours, look) if colours else empty)
        if changed != text:
            write(user, changed)
        elif command == "alacritty":
            os.utime(user)
    reload_ghostty()
    if problems:
        print("; ".join(problems), file=sys.stderr)


def undo(folder, state):
    for command, facts in state.items():
        user = Path(facts["file"])
        text = read(user)
        clean = without(text)
        if not facts["existed"] and not clean.strip() and not user.is_symlink():
            user.unlink(missing_ok=True)
            if user.parent.is_dir() and not any(user.parent.iterdir()):
                with contextlib.suppress(OSError):
                    user.parent.rmdir()
        elif clean != text:
            write(user, clean)
    for name in [p[0] for p in PROGRAMS.values()] + ["state.json"]:
        (folder / name).unlink(missing_ok=True)
    if folder.is_dir() and not any(folder.iterdir()):
        with contextlib.suppress(OSError):
            folder.rmdir()


def main(action):
    payload = json.loads(sys.stdin.read() or "{}")
    folder = Path(payload.get("configDir") or os.environ.get("MUDA_USER_DIR") or XDG / "muda") / "terminals"
    state = json.loads(read(folder / "state.json") or "{}")
    if action == "apply":
        apply(payload, folder, state)
    elif action == "undo":
        undo(folder, state)
    elif action == "check":
        if not palette("default", "dark"):
            raise ValueError("no colours: modules/terminal is missing")
    else:
        raise ValueError("apply, undo or check")


if __name__ == "__main__":
    try:
        main(sys.argv[1] if len(sys.argv) > 1 else "")
    except (ValueError, OSError, KeyError) as error:
        raise SystemExit(f"terminals: {error}")
