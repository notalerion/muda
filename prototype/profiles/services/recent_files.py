#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Files opened last, for the Start menu: reads the desktop's own list, writes nothing.

    recent_files.py [COUNT]     prints JSON, newest first: [{"path", "name", "mime", "time", "apps"}] (time: ms;
apps: names and programs that opened it)

Left out: files that are gone, hidden ones, and what lies in /tmp.
"""
import json
import os
import sys
import xml.etree.ElementTree as ET
from datetime import datetime
from pathlib import Path
from urllib.parse import unquote, urlsplit

APP = "{http://www.freedesktop.org/standards/desktop-bookmarks}application"
MIME = "{http://www.freedesktop.org/standards/shared-mime-info}mime-type"


def app_names(mark: ET.Element) -> list[str]:
    names = set()
    for app in mark.iter(APP):
        program = app.get("exec", "").strip("'").split(" ")[0]
        names |= {app.get("name", "").lower(), os.path.basename(program).lower()}
    return sorted(names - {""})


def recent(count: int) -> list[dict]:
    data = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
    try:
        marks = ET.parse(data / "recently-used.xbel").getroot().findall("bookmark")
    except (OSError, ET.ParseError):
        return []
    # The times are ISO 8601 in UTC, so the text sorts as the time does
    marks.sort(key=lambda m: max(m.get("visited", ""), m.get("modified", "")), reverse=True)
    out = []
    for mark in marks:
        url = urlsplit(mark.get("href", ""))
        path = unquote(url.path)
        if url.scheme != "file" or path.startswith("/tmp/") or "/." in path or not os.path.isfile(path):
            continue
        try:
            when = datetime.fromisoformat(max(mark.get("visited", ""), mark.get("modified", "")))
        except ValueError:
            continue
        mime = mark.find(f".//{MIME}")
        out.append({"path": path, "name": Path(path).stem, "time": int(when.timestamp() * 1000),
                    "mime": mime.get("type", "") if mime is not None else "",
                    "apps": app_names(mark)})
        if len(out) >= count:
            break
    return out


if __name__ == "__main__":
    print(json.dumps(recent(int(sys.argv[1]) if len(sys.argv) > 1 else 6)))
