# SPDX-License-Identifier: GPL-3.0-or-later
# From: https://github.com/kovidgoyal/kitty (kitty/window.py, handle_cmd_end), with our words, without what a person leaves by hand
"""One notice when a long command has ended in a window nobody looks at. kitty loads this as a global watcher.

It speaks only while `notify_on_cmd_finish` is the line of settings.conf, whose action does nothing by itself;
with a line of the user kitty tells it in its own way.
"""
import json
import os
import re
import shlex
from glob import escape, glob

from kitty.fast_data_types import get_options
from kitty.notifications import OnlyWhen

OURS = ("true", "muda-command-end")
LONGEST = 60
BEFORE_THE_PROGRAM = {"sudo", "doas", "env", "time", "command", "exec", "nohup", "nice", "ionice", "kitten"}
LEFT_BY_HAND = {
    "vi", "vim", "nvim", "nano", "micro", "emacs", "hx", "helix", "kak", "less", "more", "most", "man", "bat",
    "ssh", "mosh", "telnet", "su", "tmux", "screen", "zellij", "top", "htop", "btop", "watch", "fg",
}
LEFT_BY_HAND_WHEN_ALONE = {"sh", "bash", "zsh", "fish", "dash", "nu", "pwsh", "python", "python3", "node", "lua", "irb", "ghci"}
WORDS = {"terminal": "Terminal", "done": "Finished after %1", "failed": "Failed after %1 (code %2)"}
VALUE = r"""(?:"(?:\\.|[^"\\])*"|\$'(?:\\.|[^'\\])*'|'[^']*'|\$\([^)]*\)|`[^`]*`|\\.|[^\s;&|"'\\])*"""
VALUES_BEFORE_A_PROGRAM = re.compile(
    rf"(^\s*|[;&|({{\n]\s*|\b(?:{'|'.join(sorted(BEFORE_THE_PROGRAM))}|export|typeset|declare|local)\s+(?:-\S+\s+)*)(?:[A-Za-z_]\w*\+?={VALUE}\s*)+", re.S)

began_at = {}


def words():
    try:
        with open(os.path.join(os.environ["XDG_RUNTIME_DIR"], "muda-terminal-words.json"), encoding="utf-8") as file:
            return {**WORDS, **json.load(file)}
    except (KeyError, OSError, ValueError, TypeError):
        return WORDS


def last_command(line):
    """The words of what ran last: `cd x && sudo -E vim y` is vim y"""
    try:
        lexer = shlex.shlex(line, posix=True, punctuation_chars=True)
        lexer.whitespace_split = True
        parts = list(lexer)
    except ValueError:
        parts = line.split()
    cuts = [i for i, part in enumerate(parts[:-1]) if part and set(part) <= set("|&;")]
    parts = parts[cuts[-1] + 1:] if cuts else parts
    while parts and (parts[0] in BEFORE_THE_PROGRAM or parts[0].startswith("-") or "=" in parts[0]):
        parts = parts[1:]
    return parts


def has_an_entry(program):
    """A program of the menu is opened and closed by a person"""
    folders = [os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share"),
               *(os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":")]
    return any(os.path.exists(f"{folder}/applications/{program}.desktop") or glob(f"{escape(folder)}/applications/*.{escape(program)}.desktop")
               for folder in folders)


def left_by_hand(line):
    parts = last_command(line)
    if not parts:
        return True
    program = os.path.basename(parts[0])
    return program in LEFT_BY_HAND or (program in LEFT_BY_HAND_WHEN_ALONE and len(parts) == 1) or has_an_entry(program)


def span(seconds):
    minutes = round(seconds / 60)
    if seconds < 120:
        return f"{round(seconds)} s"
    return f"{minutes} min" if minutes < 60 else f"{minutes // 60} h {minutes % 60} min"


def beginning(line):
    text = " ".join(VALUES_BEFORE_A_PROGRAM.sub(r"\1", line).split())
    return text if len(text) <= LONGEST else text[:LONGEST - 1].rstrip() + "…"


def kept_out_of_history(line):
    return line[:1].isspace()


def tell(boss, window, line, code, seconds):
    say = words()
    notices = boss.notification_manager
    notice = notices.create_notification_cmd()
    notice.title = say["terminal"] if kept_out_of_history(line) else beginning(line) or say["terminal"]
    notice.body = say["failed" if code else "done"].replace("%1", span(seconds)).replace("%2", str(code))
    notice.only_when = OnlyWhen(get_options().notify_on_cmd_finish.when)
    if window.last_cmd_end_notification is not None:
        notices.close_notification(window.last_cmd_end_notification[0])
        window.last_cmd_end_notification = None
    shown = notices.notify_with_command(notice, window.id)
    if shown is not None:
        window.last_cmd_end_notification = shown, notice.only_when


def on_cmd_startstop(boss, window, data):
    if data["is_start"]:
        began_at[window.id] = data["time"]
        return
    began = began_at.pop(window.id, None)
    wish = get_options().notify_on_cmd_finish
    if began is None or tuple(wish.cmdline) != OURS or data["time"] - began < wish.duration:
        return
    if data["cmdline"] and not left_by_hand(data["cmdline"]):
        tell(boss, window, data["cmdline"], data["exit_status"], data["time"] - began)


def on_close(boss, window, data):
    began_at.pop(window.id, None)
