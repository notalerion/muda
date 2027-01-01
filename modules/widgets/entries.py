#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# New: looked at khal and python-icalendar, which write a whole entry anew; here only the lines that change are written
"""The calendar of the user: one plain .ics file (RFC 5545) that other programs read and write too.

  entries.py own FROM TO     what stands in it between two days (YYYY-MM-DD)
  entries.py coming          the reminders of the next 31 days
  entries.py read            {place, from, to}: a calendar that is only read, a file or an address
  entries.py write           {uid, rid, at, title, date, time, minutes, repeat, remind}: a new one without uid; only the keys that are there change
  entries.py remove          {uid, rid, at}: with `at` only that day of a repeated one
  entries.py undo            {uid, before, after}: the entry as it was, when it still stands as `write` or `remove` left it (`after`)
  entries.py take            [{id, date, time, title}]: the ones the widget kept until 2026

The last five read JSON from stdin: words and addresses are nobody else's. One line of JSON is the answer.
"""

import base64
import fcntl
import hashlib
import json
import os
import re
import sys
import tempfile
import time
import uuid
from datetime import date, datetime, timedelta, timezone
from pathlib import Path

from web import LIMIT, Problem, fetch

DAYS = ["MO", "TU", "WE", "TH", "FR", "SA", "SU"]
SIMPLE = {"daily": "FREQ=DAILY", "weekly": "FREQ=WEEKLY", "monthly": "FREQ=MONTHLY", "yearly": "FREQ=YEARLY"}
HOUR = timedelta(hours=1)
FRESH_SECONDS = 900
FORGOTTEN_SECONDS = 30 * 86400
MOST = 1000
LONGEST_DAYS = 60
AHEAD_DAYS = 31
PROPERTY = re.compile(r'([A-Za-z0-9-]+)((?:;[^=;:]+=(?:"[^"]*"|[^";:])*)*):(.*)', re.S)


def folder(variable, usual):
    return Path(os.environ.get(variable) or Path.home() / usual)


def own_file():
    return Path(os.path.realpath(folder("XDG_DATA_HOME", ".local/share") / "calendars" / "personal.ics"))


class Line:
    """A line as it stands in the file (`raw`, folded, with its end) and what it says."""

    def __init__(self, raw):
        self.raw = raw
        said = re.sub(r"\r?\n[ \t]", "", raw).rstrip("\r\n")
        self.text = said.encode("utf-8", "surrogateescape").decode("utf-8", "replace")
        found = PROPERTY.fullmatch(self.text)
        self.name = found[1].upper() if found else ""
        self.params = dict(p.split("=", 1) for p in re.findall(r';([^=;:]+=(?:"[^"]*"|[^";:])*)', found[2])) if found else {}
        self.params = {k.upper(): v.strip('"') for k, v in self.params.items()}
        self.value = found[3] if found else ""

    def is_(self, name, value):
        return self.name == name and self.value.strip().upper() == value


def lines_of(text):
    return [Line(raw) for raw in re.findall(r"[^\n]*(?:\n[ \t][^\n]*)*(?:\n|$)", text) if raw]


def bytes_of(lines):
    return "".join(line.raw for line in lines).encode("utf-8", "surrogateescape")


def folded(text, end):
    out, room = [""], 75
    for letter in text:
        size = len(letter.encode("utf-8", "surrogateescape"))
        if size > room:
            out.append(" ")
            room = 74
        out[-1] += letter
        room -= size
    return Line(end.join(out) + end)


def escaped(title):
    clean = re.sub(r"[\x00-\x1f\x7f]+", " ", title).strip()
    return re.sub(r"([\\;,])", r"\\\1", clean)


def plain(value):
    return re.sub(r"\\(.)", lambda m: " " if m[1] in "nN" else m[1], value)


def zone_of(params):
    from zoneinfo import ZoneInfo
    try:
        return ZoneInfo(params["TZID"])
    except (KeyError, ValueError, OSError):
        return None


def when(value, params):
    value = value.strip()
    if len(value) == 8:
        return datetime.strptime(value, "%Y%m%d"), True
    at = datetime.strptime(value.rstrip("Z"), "%Y%m%dT%H%M%S")
    return at.replace(tzinfo=timezone.utc if value.endswith("Z") else zone_of(params)), False


def here(at):
    return at.astimezone().replace(tzinfo=None) if at.tzinfo else at


def like(at, model):
    return at.astimezone(model.tzinfo) if model.tzinfo else here(at)


def length_of(text):
    m = re.fullmatch(r"([+-]?)P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?", text.strip())
    if not m:
        raise ValueError(text)
    weeks, days, hours, minutes, seconds = (int(x or 0) for x in m.groups()[1:])
    return timedelta(weeks=weeks, days=days, hours=hours, minutes=minutes, seconds=seconds) * (-1 if m[1] == "-" else 1)


class Entry:
    def __init__(self, lines):
        self.lines = lines
        self.uid = self.rid = self.rule = ""
        self.title = ""
        self.start = self.end = self.moved = None
        self.whole = self.gone = False
        self.skip, self.more, self.alarms = set(), [], []
        depth, length = 0, None
        for line in lines[1:-1]:
            if line.name == "BEGIN":
                depth += 1
            elif line.name == "END":
                depth -= 1
            elif depth == 0:
                try:
                    length = self.take(line) or length
                except (ValueError, OverflowError):
                    continue
        self.end = self.sound_end(length)
        for first, last in self.alarm_places():
            minutes = reminder_of(lines[first:last + 1])
            if minutes is not None:
                self.alarms.append(minutes)

    def sound_end(self, length):
        try:
            if self.start and length:
                return self.start + length
            return like(self.end, self.start) if self.start and self.end else None
        except (ValueError, OverflowError):
            return None

    def take(self, line):
        name, value = line.name, line.value
        if name == "UID":
            self.uid = value.strip()
        elif name == "SUMMARY":
            self.title = plain(value)[:200]
        elif name == "DTSTART":
            self.start, self.whole = when(value, line.params)
        elif name == "DTEND":
            self.end = when(value, line.params)[0]
        elif name == "DURATION":
            return length_of(value)
        elif name == "RRULE":
            self.rule = value.strip()
        elif name == "EXDATE":
            self.skip |= {here(when(v, line.params)[0]) for v in value.split(",")}
        elif name == "RDATE" and line.params.get("VALUE") != "PERIOD":
            self.more += [when(v, line.params)[0] for v in value.split(",")]
        elif name == "RECURRENCE-ID":
            self.rid, self.moved = value.strip(), here(when(value, line.params)[0])
        elif name == "STATUS":
            self.gone = value.strip().upper() == "CANCELLED"
        return None

    def alarm_places(self):
        out, begun = [], None
        for i, line in enumerate(self.lines):
            if line.is_("BEGIN", "VALARM"):
                begun = i
            elif line.is_("END", "VALARM") and begun is not None:
                out.append((begun, i))
                begun = None
        return out

    def days(self):
        if not self.whole or not self.end:
            return 1
        return max(1, min(LONGEST_DAYS, (here(self.end) - here(self.start)).days))

    def repeat(self, *left_out):
        return "other" if self.more else name_of(self.rule, ("WKST=", *left_out))

    def starts(self, last):
        yield from repeats(self.start, self.rule, last) if self.rule else [self.start]
        yield from self.more


def name_of(rule, left_out):
    parts = ";".join(sorted(p for p in rule.upper().split(";") if p and p != "INTERVAL=1" and not p.startswith(left_out)))
    return "" if not parts else next((k for k, v in SIMPLE.items() if v == parts), "other")


def reminder_of(lines):
    for line in lines:
        if line.name == "TRIGGER" and line.params.get("RELATED") != "END" and line.params.get("VALUE") != "DATE-TIME":
            try:
                return -round(length_of(line.value).total_seconds() / 60)
            except (ValueError, OverflowError):
                return None
    return None


def repeats(start, rule, last):
    """Every start of a repeated entry up to `last`, on the clock of its own zone."""
    r = dict(p.split("=", 1) for p in rule.upper().split(";") if "=" in p)
    every, left = max(1, int(r.get("INTERVAL", 1))), int(r.get("COUNT", 100000))
    last = like(last, start)
    if "UNTIL" in r:
        until, whole = when(r["UNTIL"], {})
        last = min(last, like(until + (timedelta(days=1, seconds=-1) if whole else timedelta()), start))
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
            if (year, month) > (last.year, last.month):
                return
            try:
                if nth and nth[2] in DAYS:
                    first = start.replace(year=year, month=month, day=1)
                    all_ = [d for d in (first + timedelta(days=i) for i in range(31)) if d.month == month and d.weekday() == DAYS.index(nth[2])]
                    n = int(nth[1])
                    batch = [all_[n - 1 if n > 0 else n]]
                else:
                    batch = [start.replace(year=year, month=month)]
            except (ValueError, IndexError):
                batch = []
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


class Calendar:
    def __init__(self, raw):
        self.lines = lines_of(raw.decode("utf-8", "surrogateescape"))
        first = self.lines[0].text.lstrip("\ufeff").strip().upper() if self.lines else ""
        if first != "BEGIN:VCALENDAR":
            raise Problem("This is not a calendar")
        self.end = "\r\n" if self.lines[0].raw.endswith("\r\n") else "\n"

    def whole(self):
        """Every part that begins ends too: only then it may be written."""
        open_ = []
        for line in self.lines:
            if line.name == "BEGIN":
                open_.append(line.value.strip().upper())
            elif line.name == "END" and (not open_ or open_.pop() != line.value.strip().upper()):
                return False
        return not open_

    def places(self):
        begun = None
        for i, line in enumerate(self.lines):
            if line.is_("BEGIN", "VEVENT"):
                begun = i
            elif line.is_("END", "VEVENT") and begun is not None:
                yield begun, i + 1
                begun = None

    def entries(self):
        return [Entry(self.lines[a:b]) for a, b in self.places()]

    def of(self, uid):
        return [(a, b) for a, b in self.places() if Entry(self.lines[a:b]).uid == uid]

    def raw(self, uid):
        return bytes_of(line for a, b in self.of(uid) for line in self.lines[a:b])

    def swap(self, uid, blocks):
        """The entries of this uid give way to these lists of lines."""
        places = self.of(uid)
        at = places[0][0] if places else max(i for i, line in enumerate(self.lines) if line.is_("END", "VCALENDAR"))
        for a, b in reversed(places):
            del self.lines[a:b]
        self.lines[at:at] = [line for block in blocks for line in block]


EMPTY = b"BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//Muda//Calendar//EN\r\nCALSCALE:GREGORIAN\r\nEND:VCALENDAR\r\n"


def content(path):
    try:
        return path.read_bytes()
    except FileNotFoundError:
        return b""
    except OSError as e:
        raise Problem("This calendar cannot be read") from e


def mark(path):
    try:
        s = path.stat()
        return s.st_ino, s.st_mtime_ns, s.st_size
    except FileNotFoundError:
        return None


def put(path, data, mode, still=lambda: True):
    """Whole or not at all; False when `still` no longer holds."""
    handle, name = tempfile.mkstemp(dir=path.parent, prefix=f".{path.name}.")
    try:
        with os.fdopen(handle, "wb") as f:
            f.write(data)
            f.flush()
            os.fsync(f.fileno())
        os.chmod(name, mode)
        if not still():
            return False
        os.replace(name, path)
        name = ""
        return True
    finally:
        if name:
            os.unlink(name)


def change(step):
    """step(calendar) gives the answer. Another program may write at the same moment: then it is done anew on what is there."""
    path = own_file()
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        with open(path.parent / f".{path.name}.lock", "w") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            for _ in range(5):
                before = mark(path)
                raw = content(path)
                calendar = Calendar(raw if raw.strip() else EMPTY)
                if not calendar.whole():
                    raise Problem("The calendar file is damaged, nothing was changed")
                answer = step(calendar)
                data = bytes_of(calendar.lines)
                if data == raw:
                    return answer
                mode = path.stat().st_mode & 0o777 if before else 0o600
                if raw:
                    put(path.parent / f".{path.name}.before", raw, mode)
                if put(path, data, mode, lambda: mark(path) == before):
                    return answer
            raise Problem("Another program is writing the calendar")
    except OSError as e:
        raise Problem("The calendar cannot be written") from e


def shown(entries, first, last):
    begin, end = datetime.fromisoformat(first), datetime.fromisoformat(last) + timedelta(days=1)
    changed = {}
    for e in entries:
        if e.moved:
            changed.setdefault(e.uid, set()).add(e.moved)
    out = []
    for e in entries:
        if not e.start or e.gone:
            continue
        away = e.skip | (changed.get(e.uid, set()) if not e.moved else set())
        try:
            for start in e.starts(end):
                at = here(start)
                if at in away or at >= end:
                    continue
                for n in range(e.days()):
                    day = at + timedelta(days=n)
                    if begin <= day < end:
                        out.append({
                            "uid": e.uid, "rid": e.rid, "at": at.isoformat(timespec="minutes"), "date": day.strftime("%Y-%m-%d"),
                            "time": "" if e.whole else at.strftime("%H:%M"),
                            "until": "" if e.whole or not e.end or e.end <= e.start else here(start + (e.end - e.start)).strftime("%H:%M"),
                            "title": e.title, "repeat": "one" if e.moved else e.repeat(), "remind": e.alarms[0] if e.alarms else None,
                        })
                if len(out) > MOST:
                    break
        except (ValueError, OverflowError, TypeError):
            continue
    return sorted(out, key=lambda e: (e["date"], e["time"], e["title"]))[:MOST]


def own(first, last):
    raw = content(own_file())
    return {"path": str(own_file()), "there": bool(raw), "entries": shown(Calendar(raw).entries(), first, last) if raw.strip() else []}


def downloaded(address):
    kept = folder("XDG_CACHE_HOME", ".cache") / "muda" / "calendars"
    path = kept / hashlib.sha256(address.encode()).hexdigest()
    now = time.time()
    try:
        if now - path.stat().st_mtime < FRESH_SECONDS:
            return path.read_bytes()
    except OSError:
        pass
    try:
        data = fetch(address)
        Calendar(data)
    except Problem:
        if path.is_file():
            return path.read_bytes()
        raise
    try:
        kept.mkdir(parents=True, exist_ok=True)
        put(path, data, 0o600)
        for old in kept.iterdir():
            if now - old.stat().st_mtime > FORGOTTEN_SECONDS:
                old.unlink()
    except OSError:
        pass
    return data


def read_place(place, first, last):
    if re.match(r"(https?|webcal)://", place):
        raw = downloaded(re.sub(r"^webcal:", "https:", place))
    else:
        try:
            with open(Path(place.removeprefix("file://")).expanduser(), "rb") as f:
                raw = f.read(LIMIT)
        except OSError as e:
            raise Problem("This calendar cannot be read") from e
    return shown(Calendar(raw).entries(), first, last)


def read(ask):
    return {"entries": read_place(ask["place"], ask["from"], ask["to"])}


def coming():
    raw = content(own_file())
    entries = Calendar(raw).entries() if raw.strip() else []
    begin = date.today() - timedelta(days=1)
    out = []
    for e in shown(entries, begin.isoformat(), (begin + timedelta(days=AHEAD_DAYS + 7)).isoformat()):
        if e["remind"] is None or e["at"][:10] != e["date"]:
            continue
        start = datetime.fromisoformat(e["at"])
        over = start if e["time"] else start + timedelta(days=1)
        at = (start.timestamp() - e["remind"] * 60) * 1000
        out.append({"id": f"{e['uid']} {e['at']} {e['remind']}", "at": at, "start": start.timestamp() * 1000, "over": over.timestamp() * 1000, "date": e["date"], "time": e["time"], "title": e["title"]})
    return {"coming": out, "any": bool(entries)}


class Form:
    """How an entry writes its moments: whole days, a zone of its own, UTC, or the time wherever one is."""

    def __init__(self, whole, line=None):
        self.whole = whole
        self.utc = bool(line) and line.value.strip().endswith("Z")
        self.zone = line.params.get("TZID") if line and not self.utc else None

    def say(self, name, moments):
        if self.whole:
            return f"{name};VALUE=DATE:" + ",".join(m.strftime("%Y%m%d") for m in moments)
        zone = f';TZID="{self.zone}"' if self.zone and re.search(r"[;:,]", self.zone) else f";TZID={self.zone}" if self.zone else ""
        return f"{name}{zone}:" + ",".join(m.strftime("%Y%m%dT%H%M%S") + ("Z" if self.utc else "") for m in moments)


def stamp():
    return datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")


def outer(lines, name):
    """Where a property of the entry itself stands, not one of its reminders."""
    depth = 0
    for i, line in enumerate(lines[1:-1], 1):
        depth += line.name == "BEGIN"
        if depth == 0 and line.name == name:
            yield i
        depth -= line.name == "END"


def set_line(lines, name, text, end):
    places = list(outer(lines, name))
    for i in reversed(places):
        del lines[i]
    if text is not None:
        lines.insert(places[0] if places else 1, folded(text, end))


def chosen_start(ask, old):
    day = ask.get("date") or old.strftime("%Y-%m-%d")
    clock = ask["time"] if "time" in ask else old.strftime("%H:%M")
    return datetime.fromisoformat(f"{day}T{clock or '00:00'}"), clock == ""


def move(entry, lines, others, ask, end):
    """Another day or time: the start, its end, and the days that are left out or changed go along."""
    ends_rule = ask.get("repeat") == "" and entry.repeat() != ""
    at = datetime.fromisoformat(ask["at"]) if ask.get("at") else here(entry.start)
    if "time" not in ask and entry.whole:
        ask = ask | {"time": ""}
    wanted, whole = chosen_start(ask, at)
    other_day = wanted.date() != at.date() and entry.repeat("UNTIL=", "COUNT=") == "other"
    other_kind = whole != entry.whole and entry.repeat() == "other"
    if ask.get("repeat") is None and (other_day or other_kind):
        raise Problem("Only the program that made this entry can move it")
    form = Form(whole, lines[next(outer(lines, "DTSTART"))] if not entry.whole else None)
    base = entry.start if not ends_rule else like(at, entry.start)
    own_wanted = like(wanted, entry.start) if not whole and not entry.whole else wanted
    own_at = like(at, entry.start) if not whole and not entry.whole else at
    days = own_wanted.date() - own_at.date()

    def shifted(moment):
        return datetime.combine(moment.date() + days, own_wanted.time())

    start = shifted(base)
    set_line(lines, "DTSTART", form.say("DTSTART", [start]), end)
    if whole != entry.whole:
        set_line(lines, "DURATION", None, end)
        set_line(lines, "DTEND", None if whole else form.say("DTEND", [start + HOUR]), end)
    elif list(outer(lines, "DTEND")) and entry.end:
        finish = start.replace(tzinfo=entry.start.tzinfo) + (entry.end - entry.start)
        set_line(lines, "DTEND", form.say("DTEND", [finish]), end)
    if entry.rule and not ends_rule:
        by = own_wanted.replace(tzinfo=None) - own_at.replace(tzinfo=None)
        set_line(lines, "RRULE", f"RRULE:{later_until(entry, by)}", end)
    for block, name in [(lines, "EXDATE"), (lines, "RDATE"), *((o, "RECURRENCE-ID") for o in others)]:
        for i in list(outer(block, name)):
            if block[i].params.get("VALUE") == "PERIOD":
                continue
            moments = [when(v, block[i].params)[0] for v in block[i].value.split(",")]
            block[i] = folded(form.say(name, [shifted(like(m, entry.start)) for m in moments]), end)


def later_until(entry, by):
    def shifted(found):
        moment, whole = when(found[1], {})
        if whole:
            return "UNTIL=" + (moment + timedelta(days=by.days)).strftime("%Y%m%d")
        there = (like(moment, entry.start).replace(tzinfo=None) + by).replace(tzinfo=entry.start.tzinfo)
        utc = found[1].upper().endswith("Z")
        return "UNTIL=" + (there.astimezone(timezone.utc) if utc else there).strftime("%Y%m%dT%H%M%S") + ("Z" if utc else "")

    return re.sub(r"UNTIL=([0-9TZ]+)", shifted, entry.rule, flags=re.I)


def alarm(minutes, title, end):
    size = abs(minutes)
    trigger = f"{'-' if minutes > 0 else ''}PT{size}M"
    return [folded(t, end) for t in ("BEGIN:VALARM", "ACTION:DISPLAY", f"DESCRIPTION:{escaped(title) or 'Reminder'}", f"TRIGGER:{trigger}", "END:VALARM")]


def set_reminder(lines, minutes, title, end):
    entry = Entry(lines)
    at = len(lines) - 1
    for first, last in entry.alarm_places():
        if reminder_of(lines[first:last + 1]) is not None:
            del lines[first:last + 1]
            at = first
            break
    if minutes is not None:
        lines[at:at] = alarm(int(minutes), title, end)


def created(ask, end):
    whole = not ask.get("time")
    start = datetime.fromisoformat(f"{ask['date']}T{ask.get('time') or '00:00'}")
    form = Form(whole)
    texts = ["BEGIN:VEVENT", f"UID:{ask['uid']}", f"DTSTAMP:{stamp()}", form.say("DTSTART", [start])]
    if not whole:
        texts.append(form.say("DTEND", [start + timedelta(minutes=int(ask.get("minutes") or 60))]))
    texts.append(f"SUMMARY:{escaped(ask['title'])}")
    if ask.get("repeat"):
        texts.append(f"RRULE:{SIMPLE[ask['repeat']]}")
    lines = [folded(t, end) for t in [*texts, "END:VEVENT"]]
    if ask.get("remind") is not None:
        set_reminder(lines, ask["remind"], ask["title"], end)
    return lines


def found(calendar, uid):
    blocks = [calendar.lines[a:b] for a, b in calendar.of(uid)] if uid else []
    if not blocks:
        raise Problem("This entry is no longer there")
    return blocks, base64.b64encode(calendar.raw(uid)).decode()


def stands(calendar, uid):
    """A mark of all that stands under this uid, "" when there is nothing."""
    raw = calendar.raw(uid)
    return hashlib.sha256(raw).hexdigest() if raw else ""


def done(calendar, uid, before, title):
    return {"uid": uid, "before": before, "after": stands(calendar, uid), "title": title}


def pick(blocks, rid):
    for block in blocks:
        if Entry(block).rid == rid:
            return block
    raise Problem("This entry is no longer there")


def write(ask):
    if "title" in ask and not escaped(ask["title"]):
        raise Problem("An entry needs a name")

    def step(calendar):
        end = calendar.end
        if not ask.get("uid"):
            uid = f"{uuid.uuid4()}@muda"
            calendar.swap(uid, [created(ask | {"uid": uid}, end)])
            return done(calendar, uid, "", ask["title"])
        blocks, before = found(calendar, ask["uid"])
        lines = pick(blocks, ask.get("rid", ""))
        entry = Entry(lines)
        if not entry.start:
            raise Problem("Only the program that made this entry can move it")
        others = [b for b in blocks if b is not lines] if not entry.rid else []
        if "date" in ask or "time" in ask or ask.get("repeat") == "":
            move(entry, lines, others, ask, end)
        if "repeat" in ask and not entry.rid:
            set_line(lines, "RRULE", f"RRULE:{SIMPLE[ask['repeat']]}" if ask["repeat"] else None, end)
            if ask["repeat"] == "":
                for name in ("EXDATE", "RDATE"):
                    set_line(lines, name, None, end)
                blocks = [lines]
        if "title" in ask:
            set_line(lines, "SUMMARY", f"SUMMARY:{escaped(ask['title'])}", end)
        if "remind" in ask:
            set_reminder(lines, ask["remind"], ask.get("title", entry.title), end)
        for name in ("DTSTAMP", "LAST-MODIFIED"):
            set_line(lines, name, f"{name}:{stamp()}", end)
        for i in outer(lines, "SEQUENCE"):
            if lines[i].value.strip().isdigit():
                lines[i] = folded(f"SEQUENCE:{int(lines[i].value) + 1}", end)
        calendar.swap(ask["uid"], blocks)
        return done(calendar, ask["uid"], before, Entry(lines).title)

    return change(step)


def remove(ask):
    def step(calendar):
        blocks, before = found(calendar, ask["uid"])
        rest, title = [], Entry(blocks[0]).title
        if ask.get("at"):
            lines = pick(blocks, ask.get("rid", ""))
            entry = Entry(lines)
            rest = [b for b in blocks if not (entry.rid and b is lines)]
            main = next((b for b in rest if not Entry(b).rid), None)
            if main:
                series = Entry(main)
                gone = like(entry.moved or datetime.fromisoformat(ask["at"]), series.start)
                form = Form(series.whole, None if series.whole else main[next(outer(main, "DTSTART"))])
                main.insert(len(main) - 1, folded(form.say("EXDATE", [gone]), calendar.end))
        calendar.swap(ask["uid"], rest)
        return done(calendar, ask["uid"], before, title)

    return change(step)


def undo(ask):
    def step(calendar):
        if stands(calendar, ask["uid"]) != ask["after"]:
            raise Problem("Another program changed this entry meanwhile")
        calendar.swap(ask["uid"], [lines_of(base64.b64decode(ask["before"]).decode("utf-8", "surrogateescape"))] if ask["before"] else [])
        return {}

    return change(step)


def take(old):
    def step(calendar):
        there = {e.uid for e in calendar.entries()}
        for e in old:
            uid = f"{e['id']}@muda-widget"
            if uid in there:
                continue
            try:
                calendar.swap(uid, [created({"uid": uid, "date": e["date"], "time": e["time"], "title": e["title"], "remind": 0 if e["time"] else None}, calendar.end)])
            except ValueError:
                continue
        return {}

    return change(step)


def main(args):
    asked = {"read": read, "write": write, "remove": remove, "undo": undo, "take": take}
    if len(args) == 3 and args[0] == "own":
        return own(*args[1:])
    if args == ["coming"]:
        return coming()
    if len(args) == 1 and args[0] in asked:
        return asked[args[0]](json.load(sys.stdin.buffer))
    sys.exit(__doc__)


if __name__ == "__main__":
    try:
        print(json.dumps({"ok": True, **main(sys.argv[1:])}))
    except Problem as e:
        print(json.dumps({"ok": False, "error": str(e)}))
    except Exception as e:
        print(f"entries: {type(e).__name__}: {e}", file=sys.stderr)
        print(json.dumps({"ok": False, "error": "The calendar cannot be read"}))
