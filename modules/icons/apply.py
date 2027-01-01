#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""The hook of this module (docs/MODULES.md): `apply.py apply|undo|check`, what is asked as JSON on stdin.
`apply.py draw` is started by apply and outlives it: a hook has 10 s, the first set of icons takes longer.

A style with recipes gets its themes in $XDG_DATA_HOME/muda/icons, links to them where programs look for icons, and
`current` for the one in use. One without them wears those of the style it extends; without any the links go. Pictures of the user are only read.
"""
from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any

sys.path[:0] = [str(Path(__file__).resolve().parent), str(Path(__file__).resolve().parent.parent)]
import build as B  # noqa: E402
import hooks  # noqa: E402
import recipes  # noqa: E402
import watch  # noqa: E402

READY_MADE = Path(__file__).resolve().parents[2] / "build" / "icons"


def lock(asked: dict[str, Any]) -> Path:
    return hooks.state_dir(asked) / "icons" / "icons.lock"


def _take_links(icons: Path) -> None:
    exported = [hooks.xdg("DATA") / "icons" / theme for style in recipes.styles() for theme in B.themes(style).values()]
    for link in (icons / "current", *exported):
        if link.is_symlink():
            link.unlink()


def _put_links(icons: Path, style: str, shade: str) -> None:
    where_programs_look = hooks.xdg("DATA") / "icons"
    for theme in B.themes(style).values():
        link = where_programs_look / theme
        if link.is_symlink() or not link.exists():
            hooks.link(str(icons / theme), link)
    hooks.link(B.themes(style)[shade], icons / "current")


def _stand(folder: Path, style: str) -> bool:
    return all((folder / theme / "index.theme").is_file() for theme in B.themes(style).values())


def _made(icons: Path, choice: B.Choice, own: dict[str, Path]) -> bool:
    have = {"style": "nothing"} | (hooks.read_json(icons / B.MADE_WITH) or {})
    return have == B.made_with(choice, own) and _stand(icons, choice.style)


def _make(icons: Path, choice: B.Choice, own: dict[str, Path]) -> None:
    """The themes as they were chosen: those of the release, or new ones"""
    (icons / B.MADE_WITH).unlink(missing_ok=True)
    if choice == B.Choice(choice.style) and not own and _stand(READY_MADE, choice.style):
        for theme in B.themes(choice.style).values():
            shutil.rmtree(icons / theme, ignore_errors=True)
            shutil.copytree(READY_MADE / theme, icons / theme, symlinks=True)
    else:
        B.build(icons, choice, own)
    hooks.write_json(icons / B.MADE_WITH, B.made_with(choice, own))


def _wanted(asked: dict[str, Any]) -> tuple[B.Choice, dict[str, Path]] | None:
    style = hooks.first_with(hooks.styles_of(asked), recipes.styles().__contains__)
    return (B.Choice.of(style, hooks.settings_of(asked)), B.own_pictures(style, hooks.config_dir(asked))) if style else None


def _last_asked(asked: dict[str, Any]) -> Path:
    return lock(asked).with_name("asked.json")


def _in_background(script: str, *words: str, asked: dict[str, Any] | None = None) -> None:
    process = subprocess.Popen(
        [sys.executable, script, *words], stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True,
    )
    process.stdin.write(json.dumps(asked or {}).encode())
    process.stdin.close()


def _draw_installed_programs(again: bool) -> None:
    """Up to half a minute the first time, so nobody waits for it"""
    _in_background(B.__file__, "sync-installed", "--only-if-active", *(["--again"] if again else []))


def apply(asked: dict[str, Any]) -> None:
    icons, wanted = B.icons_folder(), _wanted(asked)
    with hooks.locked(lock(asked)):
        hooks.write_json(_last_asked(asked), asked)
        if not wanted:
            _take_links(icons)
            print(json.dumps({"active": False}))
            return
        style, made = wanted[0].style, _made(icons, *wanted)
        shade = "light" if asked.get("mode") == "light" else "dark"
        if not _stand(icons, style):
            B.lay_out(icons, style)
        _put_links(icons, style, shade)
    if not made:
        _in_background(__file__, "draw", asked=asked)
    elif hooks.settings_of(asked).get("autoConvert", True):
        _draw_installed_programs(again=False)
    print(json.dumps({"active": True, "theme": B.themes(style)[shade], "themes": "reused" if made else "being drawn"}))


def draw(started_by: dict[str, Any]) -> None:
    """What was asked last, not what this one was started for: the style may have changed twice meanwhile"""
    os.nice(10)
    with hooks.locked(lock(started_by).with_name("drawing.lock")):
        asked = hooks.read_json(_last_asked(started_by)) or {}
        icons, wanted = B.icons_folder(), _wanted(asked)
        if not wanted or _made(icons, *wanted):
            return
        _make(icons, *wanted)
    if hooks.settings_of(asked).get("autoConvert", True):
        _draw_installed_programs(again=True)
    the_shell_looks_again_when_this_changes = hooks.state_dir(asked) / "theme-state.json"
    if the_shell_looks_again_when_this_changes.exists():
        os.utime(the_shell_looks_again_when_this_changes)


def undo(asked: dict[str, Any]) -> None:
    with hooks.locked(lock(asked)):
        _take_links(B.icons_folder())
        watch.disable(hooks.xdg("CONFIG"))
        state_until_0_0_6 = lock(asked).with_name("icons-state.json")
        state_until_0_0_6.unlink(missing_ok=True)


def check(asked: dict[str, Any]) -> None:
    if not shutil.which("rsvg-convert"):
        raise ValueError("missing required tool: rsvg-convert")


if __name__ == "__main__":
    hooks.run("icons", apply=apply, draw=draw, undo=undo, check=check)
