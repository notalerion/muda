#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Answers the questions of the widgets. Standard library only; runs when a widget asks, never by itself.

  widgets.py list SHIPPED USER          every widget found; one of the user wins over a shipped one of the same name
  widgets.py pictures FOLDER COUNT      newest pictures of a folder ("screenshots": where screenshots go)
  widgets.py feed ADDRESS               RSS or Atom
  widgets.py ics PLACE FROM TO          events of a calendar file or address between two days (YYYY-MM-DD)
  widgets.py zones NAMES                "Tokyo, New York": minutes from UTC now
  widgets.py football LEAGUE            matches of the week from openligadb.de
  widgets.py github USER                a year of contributions; "" is whoever is signed in to gh
  widgets.py tune LEVELS                plays that year as a music box
  widgets.py reviews                    pull requests that wait for a review
  widgets.py agents                     sessions of Claude Code: works, waits, rests
  widgets.py show PID PANE              brings the terminal of one to the front
  widgets.py unsaved FOLDER             repositories with changes not committed or not pushed
  widgets.py commits FOLDER DAYS        own commits by day and hour
  widgets.py failed                     broken services

One line of JSON: {"ok": true, ...} or {"ok": false, "error": "words"}.
Only http and https are fetched, at most 5 MB, and XML with a document type is refused.
"""

import sys

import local

# What this computer knows is asked often: it does not wait for the parts that read the web
if __name__ == "__main__" and sys.argv[1:] and sys.argv[1] in local.WAYS:
    local.main(sys.argv[1:])

import json
import os
import re
import urllib.parse
from datetime import date, datetime, timedelta, timezone
from pathlib import Path

LIMIT = 5 * 1024 * 1024
HOME = Path.home()
SIZES = ("small", "medium", "large")


class Problem(Exception):
    pass


# --- Network ---

def web(address):
    if urllib.parse.urlsplit(address).scheme not in ("http", "https"):
        raise Problem("Only web addresses can be read")
    return address


def fetch(address):
    import urllib.request  # here and not above, like html, xml and zoneinfo: `list` runs at every start

    class WebOnly(urllib.request.HTTPRedirectHandler):
        def redirect_request(self, req, fp, code, msg, headers, newurl):
            return super().redirect_request(req, fp, code, msg, headers, web(newurl))

    ask = urllib.request.Request(web(address), headers={"User-Agent": "muda-widgets/1"})
    try:
        with urllib.request.build_opener(WebOnly).open(ask, timeout=12) as answer:
            data = answer.read(LIMIT + 1)
    except (OSError, ValueError) as e:
        raise Problem(f"No answer from {urllib.parse.urlsplit(address).hostname}") from e
    if len(data) > LIMIT:
        raise Problem("The answer is too large")
    return data


# --- Widgets ---

def widgets(shipped, own):
    found = {}
    for folder, user in ((Path(shipped), False), (Path(own), True)):
        for file in sorted(folder.glob("*/widget.json")) if folder.is_dir() else []:
            ident = file.parent.name
            if not re.fullmatch(r"[A-Za-z0-9_-]+", ident):
                continue
            try:
                w = json.loads(file.read_text())
                name = str(w["name"])
                sizes = [s for s in SIZES if s in w.get("sizes", SIZES)] or ["medium"]
                free = w.get("free") is True
                measure = [max(16, min(1600, int(w.get(k, 300)))) for k in ("width", "height")]
                grid = max(0, min(8, int(w.get("grid", 0)))) if free else 0
                settings = [s for s in w.get("settings", []) if isinstance(s, dict) and s.get("key")]
            except (OSError, ValueError, KeyError, TypeError, AttributeError) as e:
                print(f"widgets: {file}: {e}", file=sys.stderr)
                continue
            icon = next((str(file.parent / i) for i in ("icon.svg", "icon.png") if (file.parent / i).is_file()), "")
            preview = file.parent / "preview.png"
            found[ident] = {"id": ident, "name": name, "description": str(w.get("description", "")), "sizes": ["medium"] if free else sizes, "symbol": str(w.get("symbol", "widgets")),
                            "group": str(w.get("group", "")), "free": free, "width": measure[0], "height": measure[1], "grid": grid, "effect": str(w.get("effect", "")), "settings": settings, "icon": icon, "preview": str(preview) if preview.is_file() else "", "folder": str(file.parent), "user": user}
    # The user's widgets reach the kit as ../kit, like the shipped ones
    link, kit = Path(own) / "kit", Path(shipped) / "kit"
    if Path(own).is_dir() and (link.is_symlink() or not link.exists()) and (not link.is_symlink() or os.readlink(link) != str(kit)):
        try:
            link.unlink(missing_ok=True)
            link.symlink_to(kit)
        except OSError as e:
            print(f"widgets: {link}: {e}", file=sys.stderr)
    drawn = {i: [f.stem for f in (kit / i).glob("*.svg")] for i in ("fluent", "dots")}
    return {"widgets": sorted(found.values(), key=lambda w: w["name"]), "icons": drawn}


def user_dir(name, fallback):
    try:
        text = (Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config") / "user-dirs.dirs").read_text()
        said = re.search(rf'^XDG_{name}_DIR="(.+)"', text, re.M)
        if said:
            return Path(said[1].replace("$HOME", str(HOME)))
    except OSError:
        pass
    return HOME / fallback


def pictures(folder, count):
    base = user_dir("PICTURES", "Pictures")
    places = [base / "Screenshots"] if folder == "screenshots" else [Path(folder.removeprefix("file://")).expanduser() if folder else base]
    out = []
    for place in places:
        try:
            with os.scandir(place) as entries:
                for e in entries:
                    if not e.name.startswith(".") and e.name.lower().endswith((".png", ".jpg", ".jpeg", ".webp", ".gif", ".avif", ".jxl")) and e.is_file():
                        out.append((e.stat().st_mtime, e.path))
        except OSError:
            continue
    out.sort(reverse=True)
    return {"pictures": [{"path": p, "time": int(t * 1000)} for t, p in out[:int(count)]], "folder": str(places[0])}


# --- News ---

def words(text, most):
    import html
    text = re.sub(r"<[^>]*>", " ", html.unescape(html.unescape(text or "")))  # last, so that no tag comes out of it
    return " ".join(text.split())[:most]


def feed(address):
    import html
    import xml.etree.ElementTree as ET
    from email.utils import parsedate_to_datetime
    data = fetch(address)
    if re.search(rb"<!(DOCTYPE|ENTITY)", data[:4096], re.I):
        raise Problem("This is not a news feed")
    try:
        root = ET.fromstring(data)
    except ET.ParseError as e:
        raise Problem("This is not a news feed") from e

    def plain(tag):
        return tag.rsplit("}", 1)[-1].lower() if isinstance(tag, str) else ""

    def text(node, *names):
        return next((c.text or "" for n in names for c in node if plain(c.tag) == n and c.text), "")

    items = []
    for node in (n for n in root.iter() if plain(n.tag) in ("item", "entry")):
        link = text(node, "link") or next((c.get("href", "") for c in node if plain(c.tag) == "link" and c.get("rel", "alternate") == "alternate"), "")
        picture = next((c.get("url", "") for c in node.iter() if plain(c.tag) in ("thumbnail", "content", "enclosure")
                        and (c.get("type", "image").startswith("image") or c.get("medium") == "image")), "")
        body = text(node, "description", "summary", "encoded", "content")
        if not picture:
            inside = re.search(r'<img[^>]+src="(https://[^"]+)"', html.unescape(body))
            picture = inside[1] if inside else ""
        when = text(node, "pubdate", "published", "updated", "date")
        try:
            at = parsedate_to_datetime(when) if "," in when or re.match(r"\d+ \w{3}", when) else datetime.fromisoformat(when)
            stamp = int(at.timestamp() * 1000)
        except (ValueError, TypeError):
            stamp = 0
        items.append({"title": words(text(node, "title"), 200), "text": words(body, 240), "link": link if re.match(r"https?://", link.strip()) else "",
                      "picture": picture if picture.startswith("https://") else "", "time": stamp})
        if len(items) >= 30:
            break
    if not items:
        raise Problem("This is not a news feed")
    top = next((n for n in root.iter() if plain(n.tag) in ("channel", "feed")), root)
    return {"title": words(text(top, "title"), 80), "items": items}


# --- Calendar ---

DAYS = ["MO", "TU", "WE", "TH", "FR", "SA", "SU"]


def when(value, params):
    if len(value) == 8:
        return datetime.strptime(value, "%Y%m%d"), True
    at = datetime.strptime(value.rstrip("Z"), "%Y%m%dT%H%M%S")
    zone = timezone.utc if value.endswith("Z") else None
    if zone is None and params.get("TZID"):
        from zoneinfo import ZoneInfo
        try:
            zone = ZoneInfo(params["TZID"].strip('"'))
        except (KeyError, ValueError, OSError):
            pass # a name of its own: read it as local time
    return (at.replace(tzinfo=zone).astimezone().replace(tzinfo=None) if zone else at), False


def repeats(start, rule, last):
    """Every start of a repeated event up to `last`."""
    r = dict(p.split("=", 1) for p in rule.split(";") if "=" in p)
    every, left = max(1, int(r.get("INTERVAL", 1))), int(r.get("COUNT", 100000))
    if "UNTIL" in r:
        until, whole = when(r["UNTIL"], {})
        last = min(last, until + timedelta(days=1 if whole else 0))
    kind, step = r.get("FREQ", ""), 0
    days = [DAYS.index(d[-2:]) for d in r.get("BYDAY", "").split(",") if d[-2:] in DAYS]
    while left > 0 and step < 20000:
        if kind == "DAILY":
            batch = [start + timedelta(days=step * every)]
        elif kind == "WEEKLY":
            monday = start - timedelta(days=start.weekday()) + timedelta(weeks=step * every)
            batch = [monday + timedelta(days=d) for d in sorted(days or [start.weekday()])]
        elif kind in ("MONTHLY", "YEARLY"):
            month = start.month - 1 + step * every * (12 if kind == "YEARLY" else 1)
            year, month = start.year + month // 12, month % 12 + 1
            nth = re.fullmatch(r"(-?\d)([A-Z]{2})", r.get("BYDAY", ""))
            try:
                if nth and nth[2] in DAYS:
                    first = start.replace(year=year, month=month, day=1)
                    all_ = [d for d in (first + timedelta(days=i) for i in range(31)) if d.month == month and d.weekday() == DAYS.index(nth[2])]
                    n = int(nth[1])
                    batch = [all_[n - 1 if n > 0 else n]]
                else:
                    batch = [start.replace(year=year, month=month)]
            except (ValueError, IndexError):
                batch = [] # no 31st this month
        else:
            batch = [start] if step == 0 else [last + timedelta(days=1)]
        for at in batch:
            if at < start:
                continue
            if at > last or left <= 0:
                return
            left -= 1
            yield at
        step += 1


def ics(place, first, last):
    if re.match(r"(https?|webcal)://", place):
        raw = fetch(re.sub(r"^webcal:", "https:", place))
    else:
        try:
            with open(Path(place.removeprefix("file://")).expanduser(), "rb") as f:
                raw = f.read(LIMIT)
        except OSError as e:
            raise Problem("This calendar cannot be read") from e
    lines = re.sub(r"\r?\n[ \t]", "", raw.decode("utf-8", "replace")).splitlines()
    if not lines or not lines[0].lstrip("\ufeff").startswith("BEGIN:VCALENDAR"):
        raise Problem("This is not a calendar")
    begin, end = datetime.fromisoformat(first), datetime.fromisoformat(last) + timedelta(days=1)
    out, event, inner = [], None, 0
    for line in lines:
        if line == "BEGIN:VEVENT":
            event, inner = {"skip": set()}, 0
        elif event is None:
            continue
        elif line.startswith("BEGIN:"):
            inner += 1 # an alarm of the event has a description of its own
        elif line == "END:VEVENT":
            if "start" in event and not event.get("gone"):
                start, whole = event["start"]
                for at in repeats(start, event["rule"], end) if event.get("rule") else [start]:
                    if begin <= at < end and at not in event["skip"]:
                        out.append({"date": at.strftime("%Y-%m-%d"), "time": "" if whole else at.strftime("%H:%M"), "title": event.get("title", "")})
            event = None
            if len(out) > 1000:
                break
        elif line.startswith("END:"):
            inner -= 1
        elif inner == 0 and ":" in line:
            head, value = line.split(":", 1)
            name, *more = head.split(";")
            params = dict(p.split("=", 1) for p in more if "=" in p)
            try:
                if name == "DTSTART":
                    event["start"] = when(value, params)
                elif name == "SUMMARY":
                    event["title"] = re.sub(r"\\(.)", lambda m: " " if m[1] in "nN" else m[1], value)[:200]
                elif name == "RRULE":
                    event["rule"] = value
                elif name == "EXDATE":
                    event["skip"] |= {when(v, params)[0] for v in value.split(",")}
                elif name == "STATUS":
                    event["gone"] = value == "CANCELLED"
            except ValueError:
                continue
    return {"events": sorted(out, key=lambda e: (e["date"], e["time"]))}


# --- Clocks and matches ---

def zones(names):
    from zoneinfo import ZoneInfo, available_timezones
    known, out = sorted(available_timezones()), []
    for name in (n.strip() for n in names.split(",")):
        plain = name.lower().replace(" ", "_")
        match = next((z for z in known if z.lower() == plain), "") or next((z for z in known if z.lower().rsplit("/", 1)[-1] == plain), "") \
            or next((z for z in known if plain and z.lower().rsplit("/", 1)[-1].startswith(plain)), "")
        if name:
            offset = datetime.now(ZoneInfo(match)).utcoffset() if match else None
            out.append({"name": match.rsplit("/", 1)[-1].replace("_", " ") if match else name, "zone": match, "offset": int(offset.total_seconds() // 60) if offset is not None else None})
    return {"zones": out}


def football(league):
    if not re.fullmatch(r"[A-Za-z0-9_-]{1,30}", league):
        raise Problem("This league is not known")
    try:
        said = json.loads(fetch(f"https://api.openligadb.de/getmatchdata/{league}"))
    except ValueError as e:
        raise Problem("This league is not known") from e
    if not isinstance(said, list) or not said:
        raise Problem("No matches this week")
    out = []
    for m in said[:30]:
        final = sorted(m.get("matchResults") or [], key=lambda r: r.get("resultTypeID", 0))
        goals = (m.get("goals") or [])[-1:] or [{}]
        score = [final[-1]["pointsTeam1"], final[-1]["pointsTeam2"]] if m.get("matchIsFinished") and final else [goals[0].get("scoreTeam1") or 0, goals[0].get("scoreTeam2") or 0]
        out.append({"time": int(datetime.fromisoformat(m["matchDateTimeUTC"].replace("Z", "+00:00")).timestamp() * 1000), "done": bool(m.get("matchIsFinished")),
                    "home": m["team1"].get("shortName") or m["team1"]["teamName"], "away": m["team2"].get("shortName") or m["team2"]["teamName"], "score": score})
    return {"title": said[0].get("leagueName", ""), "round": (said[0].get("group") or {}).get("groupName", ""), "matches": out}


def main(args):
    ways = {"list": (widgets, 2), "pictures": (pictures, 2), "feed": (feed, 1), "ics": (ics, 3), "zones": (zones, 1), "football": (football, 1)}
    what, count = ways.get(args[0] if args else "", (None, 0))
    if not what or len(args) != count + 1:
        sys.exit(__doc__)
    return what(*args[1:])


if __name__ == "__main__":
    try:
        print(json.dumps({"ok": True, **main(sys.argv[1:])}))
    except Problem as e:
        print(json.dumps({"ok": False, "error": str(e)}))
    except Exception as e:  # an answer from outside in a form nobody thought of
        print(f"widgets: {type(e).__name__}: {e}", file=sys.stderr)
        print(json.dumps({"ok": False, "error": "The answer cannot be read"}))
