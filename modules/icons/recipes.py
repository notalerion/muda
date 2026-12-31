# SPDX-License-Identifier: GPL-3.0-or-later
# From: modules/icons/algo.py and the ten files it had one of for each look and shade
"""What a style does to icons: recipes/STYLE.json. A style without that file leaves them as they are."""
from __future__ import annotations

import functools
import json
from pathlib import Path
from typing import Any

FOLDER = Path(__file__).resolve().parent / "recipes"

ANOTHER_ONE_DRAWS_ALL_ICONS_AGAIN = "muda-icons-filter-v4"


def styles() -> list[str]:
    return [path.stem for path in FOLDER.glob("*.json")]


@functools.cache
def _style(name: str) -> dict[str, Any]:
    return json.loads((FOLDER / f"{name}.json").read_text(encoding="utf-8"))


def shades(style: str) -> dict[str, dict[str, Any]]:
    return _style(style)["shades"]


def recipe(style: str, kind: str, shade: str) -> dict[str, Any]:
    return _style(style)["kinds"][kind] | shades(style)[shade]
