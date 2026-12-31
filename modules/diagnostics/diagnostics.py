#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Errors and numbers of the desktop, kept on this computer. Two ways lead to the network, both to the one address: `feedback send`,
one report when the user presses Send, and reports.py, what may go by itself. The address is BOX, a public box of ntfy.sh that forgets after some hours, or "address" in
diagnostics.json (https; "" sends nowhere). `inbox` fetches what others sent to the box.

  diagnostics.py sample [STYLE]   one short run, every 5 minutes, from services/diagnostics.qml: new errors, one line of numbers
  diagnostics.py read             { ok, on, errors, day, week, now, ready } for the settings pages
  diagnostics.py switch on|off
  diagnostics.py clear
  diagnostics.py report           a text file in Documents; { ok, path }
  diagnostics.py errors [--last]  the list for people: `muda errors`; --last: the newest one with all that is known, to hand on
  diagnostics.py feedback ...     what the user reports, `muda feedback`:
      draft            stdin { text, kind, recent, picture }: writes what would be sent; { ok, shown, picture }
      picture [SCREEN] a picture of the screen for the draft
      keep             the draft becomes a report; { ok, id }
      discard          the draft and its picture go
      show|send|delete ID
  diagnostics.py inbox            fetches the reports in the box and keeps them: `muda reports`. With "collect": true in
                                  diagnostics.json `sample` does it once an hour, because the box forgets

STATE/muda/diagnostics/2026-12-30.jsonl   one record in each line, `k` says what it is:
  sample                       t, version, style, shell and hyprland: { mem: MB (Pss), cpu: % of one core since the sample before }
  start                        t, version, ready: seconds from start to ready
  qml crash safe gpu module config
  update unit programs slow    id, first, last, n, version, what, where, detail, and context: the style, what was open and the last
                               things done in the shell before it, by name (services/diagnostics.qml writes them to TRAIL)
STATE/muda/feedback/ID.json    { format, id, state: kept or sent, made, sent, kind, body }; body is what is sent, word for word
A new source of errors is one more function in SOURCES that gives such records.

Never kept: window titles, names of files, networks and people, the arguments of programs. scrub() is the one place for that.
"""

import contextlib
import datetime
import fcntl
import getpass
import glob
import hashlib
import json
import os
import pwd
import re
import subprocess
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
HOME = str(Path.home())
STATE = Path(os.environ.get("XDG_STATE_HOME") or HOME + "/.local/state") / "muda"
STORE = STATE / "diagnostics"
REPORTS = STATE / "feedback"
DRAFT = REPORTS / ".draft"
CONFIG = Path(os.environ.get("MUDA_USER_DIR") or Path(os.environ.get("XDG_CONFIG_HOME") or HOME + "/.config") / "muda") / "diagnostics.json"
CACHE = Path(os.environ.get("XDG_CACHE_HOME") or HOME + "/.cache")
RUNTIME = Path(os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}")
TRAIL = RUNTIME / "muda-trail.json"
PICTURE = RUNTIME / "muda-feedback.jpg"
SHARE = os.environ.get("MUDA_SHARE") or (os.environ.get("XDG_DATA_HOME") or HOME + "/.local/share") + "/muda"
RELEASES = SHARE + "/releases/"
VERSION = HERE.parents[1].name if HERE.parents[2].name == "releases" else "dev"
DAYS = 30
BYTES = 20 * 1024 * 1024
CHUNK = 4 * 1024 * 1024  # a log that floods costs no more than this in one run
WEEK = 7 * 86400
SLOW_TIMES = 6


def read(path, limit=-1):
    try:
        with open(path, encoding="utf-8", errors="replace") as file:
            return file.read(limit)
    except OSError:
        return ""


def load(path, other):
    try:
        got = json.loads(read(path))
        return got if isinstance(got, type(other)) else other
    except ValueError:
        return other


def write(path, what):
    path.parent.mkdir(parents=True, exist_ok=True)
    new = path.with_name(f".{path.name}.new")
    new.write_text(json.dumps(what))
    os.replace(new, path)


def run(*command):
    try:
        return subprocess.run(command, capture_output=True, text=True, errors="replace", timeout=10, check=False).stdout
    except (OSError, subprocess.TimeoutExpired):
        return ""


def switched_on():
    return load(CONFIG, {}).get("on") is not False


# --- Nothing personal ---

def words(names):
    return [re.compile(rf"(?<!\w){re.escape(name)}(?!\w)", re.I) for name in sorted({n.strip() for n in names}, key=len, reverse=True) if len(name) > 1]


def full_name():
    try:
        name = pwd.getpwuid(os.getuid()).pw_gecos.split(",")[0]
    except KeyError:
        return []
    return [name, *(part for part in name.split() if len(part) > 3)]


NAMES = words([getpass.getuser(), os.uname().nodename, *full_name()])


def private():
    """Networks and serial numbers of this computer. They need programs, so only a report of the user asks for them"""
    found = [re.sub(r"\\(.)", r"\1", line) for line in run("nmcli", "-g", "NAME", "connection", "show").splitlines()]
    with contextlib.suppress(ValueError, TypeError):
        found += [str(m.get("serial") or "") for m in json.loads(run("hyprctl", "-j", "monitors", "all"))]
    found += [read(path).strip() for path in glob.glob("/sys/class/dmi/id/*_serial") + glob.glob("/sys/class/power_supply/*/serial_number")]
    return words(n for n in found if len(n.strip()) > 2 and n != "lo")


def folder(match):
    """A path of the user: our own folders keep their name, of the rest only the kind of file stays"""
    path = match[0].replace("file://", "").replace(HOME, "~")
    own = re.match(r"~/\.(?:local/(?:share|state)|config|cache)/(?:muda|icons/Muda-[\w-]+)/", path)
    kind = re.search(r"\.\w{1,5}$", path.rstrip(" \"'.,;)"))
    return f"{own[0] if own else '~/'}…{kind[0] if kind else ''}"


def hide(text, more=(), sentence=False):
    """Paths, addresses, serial numbers and names. sentence: written by a person, a path ends at the next space"""
    text = re.sub(rf"(?:file://)?{re.escape(RELEASES)}[^/\s]+/", "", text.replace("\\x2d", "-"))
    # A path may have spaces: it ends at a colon or with the line
    end = r"[^:\"'\s]*" if sentence else r"[^:\"'\n]*"
    text = re.sub(rf"(?:file://)?(?:{re.escape(HOME)}|/(?:home|root|run/media|run/user|media|mnt|tmp|var/tmp))/{end}", folder, text)
    if sentence:
        text = re.sub(r"~/[^:\"'\s]*", folder, text)
    text = re.sub(r"\b(?!file|qrc|qs)\w+://\S+|[\w.+-]+@[\w-]+\.[\w.]+|\b\d{1,3}(?:\.\d{1,3}){3}\b|\b(?:[0-9a-fA-F]{2}[:-]){5}[0-9a-fA-F]{2}\b"
                  r"|(?i:(?<![\w:])[0-9a-f]{1,4}(?:::?[0-9a-f]{1,4}){4,7}(?![\w:])|(?<![\w:])[0-9a-f]{0,4}::[0-9a-f:]{2,}(?!\w))|\+\d[\d ()-]{7,}\d", "(address)", text)
    text = re.sub(r"(?i)\b(b?ssid[\"']?\s*[=:]\s*)([\"'])(?:\\.|(?!\2).)*(?:\2|$)", r"\1\2…\2", text, flags=re.M)
    text = re.sub(r"(?i)\b(b?ssid[=:] ?)(?![\"'\s])[^\n]+|(uuid[=:/] ?[\"']?)[\w-]+|\b(serial ?(?:number|no)?\W{1,3})(?=\w*\d)\w+", lambda m: f"{m[1] or m[2] or m[3]}…", text)
    text = re.sub(r"(?<![A-Za-z\d])(?:[0-9a-fA-F]{2}_){5}[0-9a-fA-F]{2}(?![A-Za-z\d])", "(address)", text)
    text = re.sub(r"(?:(?<![A-Za-z\d])|(?<=enx)|(?<=wlx))(?:(?i:(?:0x)?[0-9a-f]{12,}|[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12})|(?=[A-Z]*\d)(?=\d*[A-Z])[A-Z\d]{8,})(?![A-Za-z\d])", "…", text)
    for name in (*NAMES, *more):
        text = name.sub("…", text)
    return text


def scrub(text):
    """What a program wrote: also without anything between quotes, on one line"""
    text = re.sub(r"(?i)\b(property) (['\"])(\w+)\2", r"\1 \3", text)
    text = re.sub(r"\"[^\n]*\"|(?<!\w)'[^\n]*'(?!\w)", "\"…\"", hide(text))
    return " ".join(text.split())[:300]


def record(kind, when, what, where="", detail="", version="", count=1):
    same = re.sub(r"0x[0-9a-fA-F]+|\d+", "", what if kind == "qml" else f"{what} {' < '.join(detail.split(' < ')[:2])}")
    return {"k": kind, "id": hashlib.sha1(f"{kind} {where} {same}".encode()).hexdigest()[:10], "first": int(when), "last": int(when), "at": when, "n": count,
            "version": version or VERSION, "what": what, "where": where, "detail": detail}


# --- What was going on ---

def before(trail, when):
    """The style, the open panels and the last five things done until then; None when nobody wrote it down"""
    steps = [s for s in trail if s["t"] <= when + 0.3]  # the first complaint of a panel can be older than the word that it opened
    if not steps:
        return None
    return {"style": steps[-1]["style"], "open": steps[-1]["open"], "did": [f"{time.strftime('%H:%M:%S', time.localtime(s['t']))} {s['did']}" for s in steps[-5:]]}


# --- Where errors come from: each gives records newer than what `state` says, and moves it on ---

LINE = re.compile(r"^(?:(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)\S*)?\s*(WARN|ERROR|FATAL|CRITICAL|INFO)\s?([\w.]*): ?(.*)$")
PLACE = re.compile(r"^(?:QML [^\[:]+ at )?(\S+\.(?:qml|js|mjs|py|lua))(?:\[|:)(-?\d+)(?::-?\d+)?\]?:? ?(.*)$")
# What these say may name a network, a device or a town
CLOSED = re.compile(r"(?i)vpn|nmcli|network|near|weather|hotspot|bluetooth")


def moment(text):
    try:
        return datetime.datetime.fromisoformat(text).timestamp()
    except (TypeError, ValueError):
        return time.time()


def placed(place):
    """(FILE:LINE as seen from the release, what is said there) of a match of PLACE"""
    file = re.sub(r"^(?:qs:)?@?(?:/qs/)?|^qrc:/qt/qml/", "", re.sub(rf"^(?:file://)?{re.escape(RELEASES)}[^/]+/", "", place[1]))
    return f"{scrub(os.path.normpath(file) if '/../' in file else file)}:{place[2].lstrip('-')}", place[3]


def shell_line(level, topic, text):
    """(what, where) of a line that is an error of ours, None for what Qt and drivers say among themselves"""
    place = PLACE.match(text)
    if level == "INFO" or topic == "qt.qml.usedbeforedeclared" or text.startswith("---") or not (place or level != "WARN" or topic in ("", "scene", "qml") or topic.startswith("caelestia")):
        return None
    where = ""
    if place:
        where, text = placed(place)
    elif CLOSED.search(topic) or CLOSED.match(text):
        text = text.split(":")[0]
    return scrub(text), where


def shell_logs(state):
    """Quickshell keeps the log of every start, with times, until the user logs out; shell.log only has the last one"""
    seen, out = state.setdefault("logs", {}), []
    base = RUNTIME / "quickshell" / "by-id"
    logs = {path.parent.name: path for path in base.glob("*/log.log")} or {"shell.log": STATE / "shell.log"}
    for name in [n for n in seen if n not in logs]:
        del seen[name]
    for name, path in logs.items():
        at = seen.get(name, 0)
        try:
            size = path.stat().st_size
        except OSError:
            continue
        if at < 0 or size == at:
            continue
        head = read(path, 600)
        config = re.search(r'Launching config: "([^"]+)"', head)
        if not config and size < 600:
            continue
        # Shells of somebody else, and those we try things in, are not looked at again
        if not config or not config[1].startswith(RELEASES):
            seen[name] = -1
            continue
        version = config[1][len(RELEASES):].split("/")[0]
        if size < at:
            at = 0
        fresh = at == 0
        with open(path, "rb") as file:
            file.seek(max(at, size - CHUNK))
            data = file.read(CHUNK)
        end = data.rfind(b"\n") + 1
        seen[name] = max(at, size - CHUNK) + end
        found, start = {}, None
        for line in re.sub(r"\x1b\[[\d;]*m", "", data[:end].decode(errors="replace")).splitlines():
            parts = LINE.match(line)
            if not parts:
                continue
            when, level, topic, text = parts.groups()
            if text.startswith("Launching config"):
                start = moment(line[:23]) if when else None
            elif text == "Configuration Loaded" and start and "/quickshell/caelestia/" in config[1]:
                out.append({"k": "start", "t": int(start), "version": version, "ready": round(moment(line[:23]) - start, 1)})
                start = None
            got = shell_line(level, topic, text)
            if not got or not got[0]:
                continue
            new = record("qml", moment(when), *got, version=version) | ({"topic": topic} if topic else {})
            old = found.setdefault(new["id"], new)
            if old is not new:
                old["n"] += 1
                old["last"], old["at"] = new["last"], new["at"]
        out += found.values()
        if fresh and "/quickshell/caelestia/" in config[1]:
            state["started"] = True  # for modules()
    return out


def journal(state, name, *what):
    """New entries only; without the right to read them there are none"""
    since = state.setdefault("journal", {}).get(name) or int((time.time() - WEEK) * 1e6)
    out = []
    for line in run("journalctl", "--no-pager", "--quiet", "--all", "-o", "json", f"--since=@{since // 10**6}", *what).splitlines():
        with contextlib.suppress(ValueError, KeyError):
            entry = json.loads(line)
            entry["at"] = int(entry["__REALTIME_TIMESTAMP"])
            if entry["at"] > since:
                out.append(entry)
    # Not older than a minute, or each run would look through the whole week again
    state["journal"][name] = max([since, int((time.time() - 60) * 1e6), *(e["at"] for e in out)])
    return out


def ours(exe, line):
    """Whether a program that crashed belongs to the desktop, not to somebody who builds or tries something"""
    name = os.path.basename(exe)
    if name == "dolphin" or RELEASES in line or exe.startswith(SHARE + "/"):
        return True
    config = re.search(r"\s(?:-c|--config)[ =](\S+)", line)
    return name == "Hyprland" and line != "" and "--verify-config" not in line and (not config or config[1].startswith((SHARE, HOME + "/.config/hypr")))


def crash_before(entry):
    """Quickshell starts itself again without its arguments and names the crash it comes from; its window that shows the crash has a DUMP_FD too"""
    said = entry.get("COREDUMP_ENVIRON") or ""
    names = dict(re.findall(r"^__QUICKSHELL_CRASH_(DUMP_PID|DUMP_FD)=(\d+)$", bytes(said).decode(errors="replace") if isinstance(said, list) else str(said), re.M))
    return None if "DUMP_FD" in names else names.get("DUMP_PID")


def crashes(state):
    out, known, shells = [], state.setdefault("pids", []), state.setdefault("shells", {})
    fields = "COREDUMP_EXE,COREDUMP_CMDLINE,COREDUMP_PID,COREDUMP_SIGNAL_NAME,COREDUMP_ENVIRON,MESSAGE"
    for entry in journal(state, "crash", f"--output-fields={fields}", "MESSAGE_ID=fc2e22bc6ee647b6b90729ab34a250b1"):
        exe, line, pid = (str(entry.get(f"COREDUMP_{part}") or "") for part in ("EXE", "CMDLINE", "PID"))
        twice = pid in known
        known.append(pid)
        if os.path.basename(exe) in ("quickshell", "qs"):
            line = shells.get(f"{entry.get('_BOOT_ID')}:{crash_before(entry)}", line)
        if twice or not ours(exe, line):
            continue
        if os.path.basename(exe) in ("quickshell", "qs"):
            shells[f"{entry.get('_BOOT_ID')}:{pid}"] = line
        # The first thread is the one that fell; what only reports the fall says nothing
        thread = str(entry.get("MESSAGE") or "").partition("Stack trace of thread")[2].split("\n\n")[0]
        found = [f for f in re.findall(r"#\d+\s+0x\w+ (.+?) \((\S+)(?: \+ \w+)?\)", thread) if f[0] != "n/a" and not f[1].startswith(("libc.so", "libstdc++"))][:4]
        readable = run("c++filt", "-p", *(f[0] for f in found)).splitlines() if found else []
        frames = [f"{name} ({lib})" for name, (_, lib) in zip(readable if len(readable) == len(found) else [f[0] for f in found], found)]
        release = line.partition(RELEASES)[2].split("/")[0]
        name = os.path.basename(exe)
        if name in ("quickshell", "qs") or name.startswith("python"):  # which of ours it ran
            name = re.sub(r"^build/prefix/etc/xdg/quickshell/caelestia.*", "shell", line.partition(RELEASES + release + "/")[2].split(" ")[0]) or name
        out.append(record("crash", entry["at"] / 1e6, name, detail=scrub(" < ".join([str(entry.get("COREDUMP_SIGNAL_NAME") or ""), *frames])), version=release))
    for path in glob.glob(str(CACHE / "hyprland" / "hyprlandCrashReport*.txt")):
        pid, when = re.sub(r"\D", "", os.path.basename(path)), os.path.getmtime(path)
        if pid in known or when < time.time() - WEEK:
            continue
        known.append(pid)
        text = read(path, 2000)
        signal, tag = re.search(r"received signal \d+ ?\((\w+)\)", text), re.search(r"^Tag: (\S+)", text, re.M)
        out.append(record("crash", when, "Hyprland", detail=" < ".join(filter(None, [f"SIG{signal[1]}" if signal else "", tag and tag[1]]))))
    state["pids"] = known[-200:]
    state["shells"] = dict(list(shells.items())[-50:])
    return out


def gpu(state):
    words = r"ring \S+ timeout|gpu reset|gpu hang|gpu recovery|NVRM: Xid"
    out = {}
    for entry in journal(state, "gpu", "-k", "--output-fields=MESSAGE", "-g", words):
        # An Xid goes on with the name of a program
        text = re.sub(r"\b[0-9a-f]{4}:[0-9a-f]{2}:[0-9a-f]{2}\.\d:? ?|, (?:pid|name|signaled|emitted)\b.*", "", str(entry.get("MESSAGE")))
        new = record("gpu", entry["at"] / 1e6, re.sub(r"^(\w+) \1: ", "", scrub(text)))
        old = out.setdefault(new["id"], new)
        if old is not new:
            old["n"] += 1
            old["last"] = new["last"]
    return list(out.values())


def safe_mode(state):
    path = STATE / "safe"
    try:
        when = path.stat().st_mtime
    except OSError:
        return []
    if when == state.get("safe"):
        return []
    state["safe"] = when
    level, release, reason = (read(path).splitlines() + ["", "", ""])[:3]
    return [record("safe", when, level, detail=scrub(reason), version=os.path.basename(release))]


def modules(state):
    """After a start of the shell: enabled modules that are broken or cannot run"""
    if not state.pop("started", False):
        return []
    answer = run("python3", "-B", str(HERE.parents[1] / "shell" / "profiles" / "modules_engine.py"), "list", "--json")
    try:
        found = json.loads(answer)["modules"]
    except (ValueError, KeyError):
        return []
    return [record("module", time.time(), m["name"], detail=scrub(m["reason"])) for m in found if m["state"] == "broken" or (m["appliedSource"] and m["state"] != "on")]


def updates(state):
    """The updates of the user and what the installer left for the first network"""
    out = []
    for name, path in (("run", STATE / "updates" / "run.json"), ("finish", Path("/run/muda/finish.json"))):
        told = load(path, {})
        mark = f"{told.get('id', '')} {told.get('error', '')}"
        if told.get("state") != "failed" or told.get("error") in ("offline", "locked", "busy", "battery", "cancelled") or state.setdefault("updates", {}).get(name) == mark:
            continue
        state["updates"][name] = mark
        step = "finish" if name == "finish" else next((s.get("name", "") for s in told.get("steps", []) if s.get("state") == "failed"), "")
        out.append(record("update", told.get("ended") or time.time(), step, detail=re.sub(r"[^a-z]", "", str(told.get("error")))))
    return out


def programs(state):
    """Those of the first start that could not be installed: modules/first-start/programs.py writes the step and the cause, never which"""
    told = load(STATE / "first-start-failed.json", {})
    if not isinstance(told.get("t"), int) or told["t"] == state.get("programs"):
        return []
    state["programs"] = told["t"]
    word = lambda name: re.sub(r"[^a-z]", "", str(told.get(name)))
    return [record("programs", told["t"], word("step"), detail=word("cause"))]


def slow(state):
    """Slow for long: of what was opened and closed in the last half hour at least half, and SLOW_TIMES, had to wait for the shell.
    services/diagnostics.qml measures only then and writes `late` (ms) to that step of TRAIL. Once a day"""
    today, now = str(datetime.date.today()), time.time()
    if state.get("slow") == today:
        return []
    steps = [s for s in load(TRAIL, []) if now - 1800 < s["t"] <= now and s["did"].startswith(("opened ", "closed "))]
    late = [s for s in steps if s.get("late")]
    if len(late) < SLOW_TIMES or len(late) * 2 < len(steps) or late[-1]["t"] - late[0]["t"] < 120:
        return []
    state["slow"] = today

    def ran(path):
        with contextlib.suppress(OSError):
            return load(path, {}).get("state") == "working" or path.stat().st_mtime >= late[0]["t"]
        return False

    beside = next((name for name, path in (("finish", Path("/run/muda/finish.json")), ("update", STATE / "updates" / "run.json")) if ran(path)), "nothing known")
    middle = sorted(s["late"] for s in late)[len(late) // 2]
    return [record("slow", late[-1]["t"], "the desktop", detail=f"{middle} ms late, beside it: {beside}", count=len(late))]


def units(state):
    """Our own services that ended with a fault"""
    ask = ("list-units", "--state=failed", "--plain", "--no-legend", "--no-pager", "muda-*")
    failed = sorted({line.split()[0] for line in (run("systemctl", "--user", *ask) + run("systemctl", *ask)).splitlines() if line.startswith("muda-")})
    new = [name for name in failed if name not in state.get("units", [])]
    state["units"] = failed
    return [record("unit", time.time(), name) for name in new]


def compositor(state):
    """What Hyprland says against its configuration, ours and that of the user"""
    if not os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        return []
    said = [line.strip() for line in run("hyprctl", "configerrors").splitlines() if line.strip()]
    marks = [hashlib.sha1(line.encode()).hexdigest()[:10] for line in said]
    known, state["config"] = state.get("config", []), marks
    fresh = [PLACE.match(line) or line for line, mark in zip(said, marks) if mark not in known]
    parts = [(line, "") if isinstance(line, str) else tuple(reversed(placed(line))) for line in fresh]
    return [record("config", time.time(), scrub(what), where) for what, where in parts]


SOURCES = [shell_logs, crashes, gpu, safe_mode, modules, updates, programs, slow, units, compositor]


# --- Numbers ---

def usage(name, pid, state):
    """MB and % of one core since the sample before; None when it does not run"""
    stat = read(f"/proc/{pid}/stat").rpartition(") ")[2].split()
    if not pid or len(stat) < 20:
        return None
    tick = os.sysconf("SC_CLK_TCK")
    used, began, now = (int(stat[11]) + int(stat[12])) / tick, int(stat[19]) / tick, float(read("/proc/uptime").split()[0])
    old = state.setdefault("cpu", {}).get(name)
    state["cpu"][name] = [pid, began, used, now]
    since, before = (old[3], old[2]) if old and old[:2] == [pid, began] and now > old[3] else (began, 0)
    pss = re.search(r"^Pss:\s+(\d+)", read(f"/proc/{pid}/smaps_rollup"), re.M)
    return {"mem": round(int(pss[1]) / 1024) if pss else None, "cpu": round(100 * (used - before) / max(1, now - since), 2)}


def numbers(style, state):
    lock = RUNTIME / "hypr" / (os.environ.get("HYPRLAND_INSTANCE_SIGNATURE") or "-") / "hyprland.lock"
    return {"k": "sample", "t": int(time.time()), "version": VERSION, "style": re.sub(r"[^\w-]", "", style)[:40],
            "shell": usage("shell", read(RUNTIME / "muda-shell.up").strip(), state), "hyprland": usage("hyprland", read(lock).split("\n")[0].strip(), state)}


# --- The files ---

def days():
    return sorted(STORE.glob("????-??-??.jsonl"))


def store(records):
    oldest = str(datetime.date.today() - datetime.timedelta(days=DAYS))
    lines = {}
    for r in records:
        day = str(datetime.date.fromtimestamp(r.get("t") or r["last"]))
        if day > oldest:
            lines.setdefault(day, []).append(json.dumps(r, ensure_ascii=False, separators=(",", ":")) + "\n")
    for path in days():
        if path.stem <= oldest:
            path.unlink()
    for day, new in lines.items():
        with open(STORE / f"{day}.jsonl", "a", encoding="utf-8") as file:
            file.writelines(new)
    size = 0
    for path in reversed(days()):  # the newest stay
        size += path.stat().st_size
        if size > BYTES:
            path.unlink()


@contextlib.contextmanager
def alone():
    STORE.mkdir(parents=True, exist_ok=True, mode=0o700)
    with open(STORE / ".lock", "w", encoding="ascii") as file:
        fcntl.flock(file, fcntl.LOCK_EX)
        yield


def collect(style=None, keep=True):
    """style: None takes no numbers. keep: False only moves on to now"""
    with alone():
        state = load(STORE / "state.json", {})
        records = []
        for source in SOURCES:
            try:
                records += source(state)
            except Exception as error:  # one source that changed its format does not stop the others
                print(f"{source.__name__}: {type(error).__name__}", file=sys.stderr)
                records.append(record("module", time.time(), "diagnostics", detail=f"{source.__name__}: {type(error).__name__}"))
        trail = load(TRAIL, [])
        for r in records:
            if "at" in r and (context := before(trail, r.pop("at"))):
                r["context"] = context
        if style is not None:
            records.append(numbers(style, state))
        if keep:
            store(records)
        write(STORE / "state.json", state)
    if keep and any(r["k"] not in ("sample", "start") for r in records):
        import reports as by_itself
        by_itself.remember(records)
    return records


def records():
    for path in days():
        for line in read(path).splitlines():
            with contextlib.suppress(ValueError):
                yield json.loads(line)


def gathered():
    """(errors, newest first; samples; starts)"""
    errors, samples, starts = {}, [], []
    for r in records():
        if r["k"] in ("sample", "start"):
            (samples if r["k"] == "sample" else starts).append(r)
            continue
        e = errors.setdefault(r["id"], {**r, "n": 0, "versions": []})
        e["n"] += r["n"]
        if r["last"] >= e["last"] and "context" in r:
            e["context"] = r["context"]
        e["first"], e["last"] = min(e["first"], r["first"]), max(e["last"], r["last"])
        if r["version"] not in e["versions"]:
            e["versions"].append(r["version"])
    return sorted(errors.values(), key=lambda e: -e["last"]), sorted(samples, key=lambda s: s["t"]), sorted(starts, key=lambda s: s["t"])


def total(sample, what):
    parts = [sample[p][what] for p in ("shell", "hyprland") if sample.get(p) and sample[p][what] is not None]
    return sum(parts) if parts else None


def mean(values):
    values = [v for v in values if v is not None]
    return round(sum(values) / len(values), 1) if values else None


def buckets(samples, span, count):
    """[[MB, %] or None]: shell and Hyprland together, None while the computer was off"""
    start, out = time.time() - span, [[] for _ in range(count)]
    for s in samples:
        at = int((s["t"] - start) * count / span)
        if 0 <= at < count:
            out[at].append(s)
    both = [[mean(total(s, what) for s in part) for what in ("mem", "cpu")] for part in out]
    return [pair if None not in pair else None for pair in both]


def documents():
    text = read(Path(os.environ.get("XDG_CONFIG_HOME") or HOME + "/.config") / "user-dirs.dirs")
    found = re.search(r'^XDG_DOCUMENTS_DIR="(.+)"', text, re.M)
    place = found[1].replace("$HOME", HOME) if found else HOME + "/Documents"
    return Path(place if os.path.isdir(place) else HOME)


def title(e):
    return {"crash": "{} crashed", "safe": "Started in safe mode {}", "gpu": "Graphics card: {}", "module": "Module {} does not work", "update": "The update stopped at {}", "unit": "The service {} failed", "config": "Hyprland configuration: {}",
            "programs": "Programs of the first start could not be installed ({})", "slow": "Slow for long: {}"}.get(e["k"], "{}").format(e["what"])


def as_text(errors):
    out = []
    for e in errors:
        out.append(f"{e['n']:>6} x  {time.strftime('%Y-%m-%d %H:%M', time.localtime(e['last']))}  {title(e)}")
        out += [f"{'':10}{line}" for line in (e["where"], e["detail"], f"since {time.strftime('%Y-%m-%d %H:%M', time.localtime(e['first']))}, in {', '.join(e['versions'])}") if line]
    return "\n".join(out) or "No errors."


def facts(style):
    cards = {f"{read(c + '/vendor').strip()}:{read(c + '/device').strip()} {os.path.basename(os.path.realpath(c + '/driver'))}" for c in glob.glob("/sys/class/drm/card?/device") if read(c + "/vendor")}
    return {"Version": VERSION, "Style": style, "Hyprland": (run("Hyprland", "--version").splitlines() or ["unknown"])[0][:60],
            "Shell": (run("qs", "--version").splitlines() or ["unknown"])[0][:80], "Kernel": os.uname().release, "Graphics": ", ".join(sorted(cards)) or "unknown"}


def last_error():
    """The newest one, with all that is known, to hand to somebody who can repair it"""
    errors, samples, _ = gathered()
    if not errors:
        return "No errors."
    e, clock = errors[0], lambda t: time.strftime("%Y-%m-%d %H:%M:%S", time.localtime(t))
    context = e.get("context") or {}
    lines = [f"Error in Muda: {title(e)}", ""]
    lines += [f"{name:<10}{value}" for name, value in (("Where", e["where"]), ("Details", e["detail"]), ("Times", f"{e['n']}, first {clock(e['first'])}, last {clock(e['last'])}"),
                                                    ("Seen in", ", ".join(e["versions"])), ("Open", ", ".join(context.get("open", [])) or ("nothing" if context else ""))) if value]
    if context:
        lines += ["", "Done just before", *(f"  {step}" for step in context["did"])]
    lines += ["", "This computer", *(f"  {name:<10}{value}" for name, value in facts(context.get("style") or (samples[-1]["style"] if samples else "unknown")).items())]
    near = [other for other in errors[1:] if abs(other["last"] - e["last"]) < 60][:5]
    if near:
        lines += ["", "Within the same minute", *(f"  {title(other)}{'  ' + other['where'] if other['where'] else ''}" for other in near)]
    return "\n".join(lines)


def report():
    errors, samples, starts = gathered()
    lines = ["Muda report", "", f"Made      {time.strftime('%Y-%m-%d %H:%M')}", *(f"{name:<10}{value}" for name, value in facts(samples[-1]["style"] if samples else "unknown").items()), "",
             "How it does, average of each day (MB of memory, % of one processor core)"]
    each = {}
    for s in samples:
        each.setdefault(str(datetime.date.fromtimestamp(s["t"])), []).append(s)
    for day, part in each.items():
        values = [f"{name} {mean(s[key]['mem'] for s in part if s[key])} MB {mean(s[key]['cpu'] for s in part if s[key])} %" for key, name in (("shell", "shell"), ("hyprland", "Hyprland")) if any(s[key] for s in part)]
        lines.append(f"  {day}  {', '.join(values)}")
    lines += [f"Start until ready, the last ten: {', '.join(str(s['ready']) + ' s' for s in starts[-10:]) or 'unknown'}", "", f"Errors of the last {DAYS} days, newest first", as_text(errors), ""]
    base, number = documents() / f"muda-report-{datetime.date.today()}", 1
    while True:
        path = Path(f"{base}{f'-{number}' if number > 1 else ''}.txt")
        try:
            with open(path, "x", encoding="utf-8") as file:
                file.write("\n".join(lines))
            return str(path)
        except FileExistsError:
            number += 1


# --- What the user reports ---

KINDS = {"broken": "does not work", "looks": "looks wrong", "slow": "slow", "idea": "idea"}


BOX = "https://ntfy.sh/muda-reports-bdcfe5814c49b8c6"
INBOX = REPORTS.parent / "inbox"
PART, PARTS = 3600, 16  # ntfy: a message has 4096 bytes and stays 12 hours, a file stays 3


def address():
    """Where reports go, only https"""
    url = load(CONFIG, {}).get("address", BOX)
    return url if isinstance(url, str) and re.fullmatch(r"https://[\w.-]+(?::\d+)?(?:/\S*)?", url) else ""


def clean(value, more):
    if isinstance(value, dict):
        return {key: clean(v, more) for key, v in value.items()}
    if isinstance(value, list):
        return [clean(v, more) for v in value]
    return hide(value, more) if isinstance(value, str) else value


def noted():
    """The last ten minutes: errors, what was done in the shell, the newest numbers"""
    if switched_on():
        collect()
    since = time.time() - 600
    errors, samples, _ = gathered()
    keep = ("what", "where", "detail", "context")
    return {"errors": [{"title": title(e), "times": e["n"], **{k: e[k] for k in keep if e.get(k)}} for e in errors if e["last"] >= since][:20],
            "done": [f"{time.strftime('%H:%M:%S', time.localtime(s['t']))} {s['did']}" for s in load(TRAIL, []) if s["t"] >= since],
            "numbers": {k: samples[-1][k] for k in ("shell", "hyprland")} if samples and samples[-1]["t"] >= since else None}


def private_write(path, text):
    REPORTS.mkdir(parents=True, exist_ok=True, mode=0o700)
    new = path.with_name(f".{path.name}.new")
    with open(os.open(new, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w", encoding="utf-8") as file:
        file.write(text)
    os.replace(new, path)


SPOKE = re.compile(r"(?i)error|fatal|abort|assert|signal|killed|terminated|invalid|fail|cannot|could not|not found")


def last_words(path, room=12000):
    """What the shell and its libraries complained of at the end of a log, the newest last. What only informs may name anything: it stays here"""
    try:
        with open(path, "rb") as file:
            ended = os.fstat(file.fileno())
            file.seek(max(0, ended.st_size - 256 * 1024))
            lines = re.sub(r"\x1b\[[\d;]*m", "", file.read().decode(errors="replace")).splitlines()[-100:]
    except OSError:
        return None
    told = []
    for line in lines:
        parts = LINE.match(line)
        level, topic, text = parts.groups()[1:] if parts else ("", "", line)
        if level == "INFO" or not level and (re.match(r"\s*DEBUG\b", line) or not SPOKE.search(line)):
            continue
        if CLOSED.search(topic) or CLOSED.match(text):
            text = text.split(":")[0] if ":" in text else "…"
        told.append(" ".join(part for part in (level, topic, scrub(text)) if part))
    while told and sum(len(line.encode()) + 8 for line in told) > room:
        told.pop(0)
    return {"until": time.strftime("%Y-%m-%d %H:%M:%S", time.localtime(ended.st_mtime)), "lines": told}


def draft(asked):
    more, trail = private(), load(TRAIL, [])
    body = {"format": 1, "number": os.urandom(4).hex(), "made": time.strftime("%Y-%m-%d %H:%M"), "kind": KINDS.get(asked.get("kind"), KINDS["broken"]),
            "text": hide(str(asked.get("text") or "")[:8000].strip(), more, sentence=True)}
    known_facts = facts(trail[-1]["style"] if trail else "unknown")
    body["computer"] = clean(known_facts if asked.get("recent") else {k: known_facts[k] for k in ("Version", "Style")}, more)
    if asked.get("recent"):
        body["last ten minutes"] = clean(noted(), more)
        logs = {"the shell now": last_words(STATE / "shell.log"), "the shell before": last_words(STATE / "shell-before.log")}
        body["last complaints"] = clean({name: said for name, said in logs.items() if said}, more)
    if asked.get("picture") and PICTURE.is_file():
        import base64
        body["picture"] = base64.b64encode(PICTURE.read_bytes()).decode()
    private_write(DRAFT, json.dumps(body, ensure_ascii=False, indent=2))
    return shown(read(DRAFT))


def shown(body):
    """What is sent, word for word. Only the letters a picture is made of are left out: the picture itself is beside it"""
    picture = re.search(r'^  "picture": "([A-Za-z0-9+/=]+)"', body, re.M)
    return {"shown": body.replace(picture[1], f"(the picture, {len(picture[1]) // 1024} KB)") if picture else body, "picture": bool(picture)}


def reports():
    found = (load(path, {}) for path in REPORTS.glob("*.json"))
    return sorted(({**{k: r.get(k) for k in ("id", "state", "made", "sent", "kind")}, "text": load_text(r)} for r in found if r.get("id")), key=lambda r: -r["made"])


def load_text(kept):
    try:
        return " ".join(json.loads(kept["body"])["text"].split())[:120]
    except (ValueError, KeyError, TypeError, AttributeError):
        return ""


def pieces(text):
    """Cut so that each has at most PART bytes and no letter is cut in two"""
    data, found = text.encode(), []
    while data:
        piece = data[:PART].decode(errors="ignore")
        found.append(piece)
        data = data[len(piece.encode()):]
    return found


def send(kept):
    if not address():
        raise OSError(0, "There is no address to send it to")
    if not address().startswith("https://ntfy.sh/"):
        return talk(address(), kept["body"].encode(), {"Content-Type": "application/json; charset=utf-8"})
    parts = pieces(shown(kept["body"])["shown"])
    if len(parts) > PARTS:
        raise OSError(0, "The report is too long: leave out what Muda noted")
    for number, part in enumerate(parts, 1):
        talk(address(), part.encode(), {"Title": f"Muda {kept['id']} {number}/{len(parts)}"})
    if picture := json.loads(kept["body"]).get("picture"):
        import base64
        talk(address(), base64.b64decode(picture), {"Title": f"Muda {kept['id']} picture", "Filename": f"{kept['id']}.jpg"})
    return None


def talk(url, data=None, headers=None, limit=1 << 23, patience=30):
    import http.client  # here and not above: `sample` runs every five minutes
    import urllib.request

    class Stay(urllib.request.HTTPRedirectHandler):
        """One address only: not where it points to"""

        def redirect_request(self, *_):
            return None

    ask = urllib.request.Request(url, data, {"User-Agent": "muda", **(headers or {})}, method="GET" if data is None else "POST")
    try:
        with urllib.request.build_opener(Stay).open(ask, timeout=patience) as got:
            if got.status >= 300:
                raise OSError(0, f"The other side said {got.status}")
            return got.read(limit)
    except urllib.error.HTTPError as error:
        raise OSError(0, f"The other side said {error.code}") from None
    except (urllib.error.URLError, TimeoutError, http.client.HTTPException):
        raise OSError(0, "The other side cannot be reached") from None


def inbox():
    """What lies in the box, kept here. Anybody can write into it: only whole reports of our form are taken, as text"""
    if not address().startswith("https://ntfy.sh/"):
        raise OSError(0, "Only the box at ntfy.sh can be read")
    import reports as by_itself
    found, pictures = {}, {}
    for line in talk(f"{address()}/json?poll=1&since=all").decode(errors="replace").splitlines():
        with contextlib.suppress(ValueError, AttributeError, TypeError):
            message = json.loads(line)
            title = re.fullmatch(r"Muda ([0-9a-f]{8}) (?:(\d{1,2})/(\d{1,2})|picture|auto)", message.get("title") or "")
            if title and title[0].endswith("auto"):
                by_itself.take_in(title[1], message["message"], min(time.time(), int(message["time"])))
                continue
            if title and title[2]:
                found.setdefault(title[1], {})[int(title[2]), int(title[3])] = message["message"]
            elif title and (file := message.get("attachment")) and file["url"].startswith("https://ntfy.sh/file/") and file.get("size", 0) < 1 << 23:
                pictures[title[1]] = file["url"]
    INBOX.mkdir(parents=True, exist_ok=True, mode=0o700)
    for ident, parts in found.items():
        path, total = INBOX / f"{ident}.json", max(of for _, of in parts)
        if not path.exists() and total <= PARTS and all((n, total) in parts for n in range(1, total + 1)):
            with contextlib.suppress(ValueError, KeyError, TypeError):
                body = "".join(parts[n, total] for n in range(1, total + 1))
                if json.loads(body)["number"] == ident and len(list(INBOX.glob("*.json"))) < 500:
                    private_write(path, body)
        image = path.with_suffix(".jpg")
        if path.exists() and ident in pictures and not image.exists():
            with contextlib.suppress(OSError):
                data = talk(pictures[ident])
                if data.startswith(b"\xff\xd8"):
                    image.write_bytes(data)
    return kept_inbox()


def kept_inbox():
    return sorted(INBOX.glob("*.json"), key=lambda path: path.stat().st_mtime, reverse=True)


def inbox_text(paths):
    """For a terminal: letters that steer it are taken out"""
    lines = []
    for path in paths[:30]:
        told = load(path, {})
        text = "".join(c for c in f"{told.get('made')}  {told.get('kind')}: {' '.join(str(told.get('text')).split())[:160]}" if c.isprintable())
        lines.append(f"{text}\n    {path}" + ("  (with picture)" if path.with_suffix(".jpg").exists() else ""))
    return "\n".join(lines) or "Nothing was reported"


def feedback(action, ident):
    if action == "draft":
        return draft(json.load(sys.stdin))
    if action == "picture":
        PICTURE.unlink(missing_ok=True)
        os.close(os.open(PICTURE, os.O_WRONLY | os.O_CREAT, 0o600))
        run("grim", *(["-o", ident] if ident else []), "-t", "jpeg", "-q", "80", str(PICTURE))
        if not PICTURE.stat().st_size:
            PICTURE.unlink()
            raise OSError(0, "No picture could be taken")
        return {"path": str(PICTURE)}
    if action == "discard":
        DRAFT.unlink(missing_ok=True)
        PICTURE.unlink(missing_ok=True)
        return {}
    if action == "keep":
        body = DRAFT.read_text(encoding="utf-8")
        told = json.loads(body)
        ident = told["number"]
        private_write(REPORTS / f"{ident}.json", json.dumps({"format": 1, "id": ident, "state": "kept", "made": int(time.time()), "sent": None, "kind": told["kind"], "body": body}, ensure_ascii=False))
        feedback("discard", "")
        return {"id": ident, "reports": reports()}
    if not re.fullmatch(r"[0-9a-f]{8}", ident):
        raise OSError(0, "No such report")
    path = REPORTS / f"{ident}.json"
    if action == "delete":
        path.unlink(missing_ok=True)
        return {"reports": reports()}
    kept = load(path, {})
    if "body" not in kept:
        raise OSError(0, "No such report")
    if action == "show":
        return shown(kept["body"])
    if action == "send":
        send(kept)
        private_write(path, json.dumps({**kept, "state": "sent", "sent": int(time.time())}, ensure_ascii=False))
        return {"reports": reports()}
    raise OSError(0, "Unknown")


def main(argv):
    action = argv[0] if argv else ""
    answer = {"ok": True}
    if action == "sample":
        if switched_on():
            import reports as by_itself
            collect(argv[1] if len(argv) > 1 else "")
            by_itself.sample()
        last = INBOX / ".last"
        if load(CONFIG, {}).get("collect") and (not last.exists() or time.time() - last.stat().st_mtime > 3600):
            with contextlib.suppress(OSError):
                inbox()
                last.touch()
    elif action == "inbox":
        import reports as by_itself
        try:
            told = inbox_text(inbox())
        except OSError as problem:
            told = f"The box cannot be read now ({problem.strerror}). These came before:\n{inbox_text(kept_inbox())}"
        print(f"Written by people\n{told}\n\nBy themselves\n{by_itself.grouped_text()}")
        return 0
    elif action == "read":
        errors, samples, starts = gathered()
        answer |= {"on": switched_on(), "errors": errors[:200], "day": buckets(samples, 86400, 96), "week": buckets(samples, WEEK, 84),
                   "now": samples[-1] if samples else None, "ready": starts[-1]["ready"] if starts else None, "reports": reports(), "canSend": bool(address())}
    elif action == "switch" and argv[1:] in (["on"], ["off"]):
        if argv[1] == "on" and not switched_on():
            collect(keep=False)  # what happened while it was off stays unknown
        write(CONFIG, {**load(CONFIG, {}), "format": 1, "on": argv[1] == "on"})
        answer["on"] = argv[1] == "on"
    elif action == "clear":
        with alone():
            for path in days():
                path.unlink()
    elif action == "report":
        answer["path"] = report()
    elif action == "feedback" and len(argv) > 1:
        answer |= feedback(argv[1], argv[2] if len(argv) > 2 else "")
    elif action == "errors":
        if switched_on():
            collect()
        else:
            print("Diagnostics are off: nothing new is written down.\n")
        if "--last" in argv:
            print(last_error())
            return 0
        if at_install := load("/var/lib/muda/computer.json", {}):
            import computer
            print(f"What the USB found before Muda was installed. {computer.as_text(at_install)}\n")
        print(as_text(list(reversed(gathered()[0]))))  # the newest is the one above the prompt
        return 0
    else:
        print(__doc__, file=sys.stderr)
        return 2
    print(json.dumps(answer, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except OSError as problem:
        print(json.dumps({"ok": False, "error": problem.strerror or "It did not work"}))
        sys.exit(1)
