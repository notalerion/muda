# SPDX-License-Identifier: GPL-3.0-or-later
# New: configparser loses comments, order and line ends; KDE's groups in groups ([General][Sub]) it does not know
"""INI files of KDE, GTK and Kvantum as {section: {key: value}}, and changes in them that leave every other byte."""
from __future__ import annotations

import re
from typing import Any

SECTION = re.compile(r"\s*\[(.+)\]\s*$")
PAIR = re.compile(r"(\s*)([^#;=\s][^=]*?)(\s*=\s*)(.*)$")

Keys = dict[tuple[str, str], Any]


def flat(sections: dict[str, dict[str, Any]]) -> Keys:
    return {(section, key): value for section, keys in sections.items() for key, value in keys.items()}


def nested(keys: Keys) -> dict[str, dict[str, Any]]:
    out: dict[str, dict[str, Any]] = {}
    for (section, key), value in keys.items():
        out.setdefault(section, {})[key] = value
    return out


def groups_of(text: str) -> list[tuple[str | None, list[str]]]:
    """The lines with their ends, those before the first section under None"""
    groups: list[tuple[str | None, list[str]]] = [(None, [])]
    for line in re.findall(r"[^\n]*\n|[^\n]+", text):
        if header := SECTION.match(line):
            groups.append((header[1], [line]))
        else:
            groups[-1][1].append(line)
    return groups


def read(text: str) -> dict[str, dict[str, str]]:
    sections: dict[str, dict[str, str]] = {}
    for name, lines in groups_of(text):
        if name is not None:
            keys = sections.setdefault(name, {})
            keys.update((pair[2], pair[4]) for line in lines[1:] if (pair := PAIR.match(line.rstrip("\r\n"))))
    return sections


def patched(text: str, changes: Keys) -> str:
    """None takes a key away, and its section when nothing else is in it"""
    eol = "\r\n" if "\r\n" in text else "\n"
    open_end = text != "" and not text.endswith("\n")
    left = dict(changes)
    emptied = {section for (section, _), value in changes.items() if value is None}

    def fresh(section: str) -> list[str]:
        mine = [key for key in left if key[0] == section]
        return [f"{key[1]}={value}{eol}" for key in mine if (value := left.pop(key)) is not None]

    out: list[str] = []
    gone = False
    for name, lines in groups_of(text + eol * open_end):
        if name is None:
            out += lines
            continue
        body: list[str] = []
        for line in lines[1:]:
            content = line.rstrip("\r\n")
            pair = PAIR.match(content)
            key = (name, pair[2]) if pair else None
            if key not in left:
                body.append(line)
            elif left[key] is not None:
                body.append(f"{pair[1]}{pair[2]}{pair[3]}{left.pop(key)}{line[len(content):]}")
        end = len(body)
        while end and not body[end - 1].strip():
            end -= 1
        body[end:end] = fresh(name)
        gone = name in emptied and not "".join(body).strip()
        if not gone:
            out += [lines[0], *body]
    if gone and out and not out[-1].strip():
        out.pop()
    for section in dict.fromkeys(section for (section, _), value in left.items() if value is not None):
        out += [*([eol] if out else []), f"[{section}]{eol}", *fresh(section)]
    result = "".join(out)
    return result.removesuffix(eol) if open_end else result
