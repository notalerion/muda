#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""The hook of this module (docs/MODULES.md): `apply.py apply|undo|check`, what is asked as JSON on stdin.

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
            hooks.link(os.path.relpath(icons / theme, where_programs_look), link)
    hooks.link(B.themes(style)[shade], icons / "current")


def _stand(folder: Path, style: str) -> bool:
    return all((folder / theme / "index.theme").is_file() for theme in B.themes(style).values())


def _make(icons: Path, choice: B.Choice, own: dict[str, Path]) -> str:
    """The themes as they were chosen: those that are there, those of the release, or new ones"""
    wanted = B.made_with(choice, own)
    have = {"style": "nothing"} | (hooks.read_json(icons / B.MADE_WITH) or {})
    if have == wanted and _stand(icons, choice.style):
        return "reused"
    (icons / B.MADE_WITH).unlink(missing_ok=True)
    ready = choice == B.Choice(choice.style) and not own and _stand(READY_MADE, choice.style)
    if ready:
        for theme in B.themes(choice.style).values():
            shutil.rmtree(icons / theme, ignore_errors=True)
            shutil.copytree(READY_MADE / theme, icons / theme, symlinks=True)
    else:
        B.build(icons, choice, own)
    hooks.write_json(icons / B.MADE_WITH, wanted)
    return "copied" if ready else "built"


def _draw_installed_programs(again: bool) -> None:
    """Up to half a minute the first time, so nobody waits for it"""
    command = [sys.executable, str(Path(B.__file__)), "sync-installed", "--only-if-active", *(["--again"] if again else [])]
    subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)


def apply(asked: dict[str, Any]) -> None:
    icons, settings = B.icons_folder(), hooks.settings_of(asked)
    style = hooks.first_with(hooks.styles_of(asked), recipes.styles().__contains__)
    with hooks.locked(lock(asked)):
        if not style:
            _take_links(icons)
            print(json.dumps({"active": False}))
            return
        shade = "light" if asked.get("mode") == "light" else "dark"
        the_old_ones_until_the_new_ones_stand = (icons / B.themes(style)[shade] / "index.theme").is_file()
        if the_old_ones_until_the_new_ones_stand:
            _put_links(icons, style, shade)
        how = _make(icons, B.Choice.of(style, settings), B.own_pictures(style, hooks.config_dir(asked)))
        _put_links(icons, style, shade)
    if settings.get("autoConvert", True):
        _draw_installed_programs(again=how != "reused")
    print(json.dumps({"active": True, "theme": B.themes(style)[shade], "themes": how}))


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
    hooks.run("icons", apply=apply, undo=undo, check=check)
