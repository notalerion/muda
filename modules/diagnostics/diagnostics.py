#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Errors and numbers of the desktop, kept on this computer. Nothing here goes to the network.

  diagnostics.py sample [STYLE]   one short run, every 5 minutes, from services/diagnostics.qml: new errors, one line of numbers
  diagnostics.py read             { ok, on, errors, day, week, now, ready } for the settings pages
  diagnostics.py switch on|off
  diagnostics.py clear
  diagnostics.py report           a text file in Documents; { ok, path }
  diagnostics.py errors           the list for people: `muda errors`

STATE/muda/diagnostics/2026-12-30.jsonl   one record in each line, `k` says what it is:
  sample                       t, version, style, shell and hyprland: { mem: MB (Pss), cpu: % of one core since the sample before }
  start                        t, version, ready: seconds from start to ready
  qml crash safe gpu module    id, first, last, n, version, what, where, detail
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
import platform
import re
import socket
import subprocess
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
HOME = str(Path.home())
STATE = Path(os.environ.get("XDG_STATE_HOME") or HOME + "/.local/state") / "muda"
STORE = STATE / "diagnostics"
CONFIG = Path(os.environ.get("MUDA_USER_DIR") or Path(os.environ.get("XDG_CONFIG_HOME") or HOME + "/.config") / "muda") / "diagnostics.json"
CACHE = Path(os.environ.get("XDG_CACHE_HOME") or HOME + "/.cache")
RUNTIME = Path(os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}")
SHARE = os.environ.get("MUDA_SHARE") or (os.environ.get("XDG_DATA_HOME") or HOME + "/.local/share") + "/muda"
RELEASES = SHARE + "/releases/"
VERSION = HERE.parents[1].name if HERE.parents[2].name == "releases" else "dev"
DAYS = 30
BYTES = 20 * 1024 * 1024
CHUNK = 4 * 1024 * 1024  # a log that floods costs no more than this in one run
WEEK = 7 * 86400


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

NAMES = [re.compile(rf"\b{re.escape(name)}\b") for name in {getpass.getuser(), socket.gethostname()} if len(name) > 1]


def folder(match):
    """A path of the user: our own folders keep their name, of the rest only the kind of file stays"""
    path = match[0].replace("file://", "").replace(HOME, "~")
    own = re.match(r"~/\.(?:local/(?:share|state)|config|cache)/(?:muda|icons/Muda-[\w-]+)/", path)
    kind = re.search(r"\.\w{1,5}$", path.rstrip(" \"'.,;)"))
    return f"{own[0] if own else '~/'}…{kind[0] if kind else ''}"


def scrub(text):
    text = re.sub(rf"(?:file://)?{re.escape(RELEASES)}[^/\s]+/", "", text)
    text = re.sub(r"(?i)\b(property) (['\"])(\w+)\2", r"\1 \3", text)
    # A path may have spaces: it ends at a colon or with the line
    text = re.sub(rf"(?:file://)?(?:{re.escape(HOME)}|/(?:home|root|run/media|run/user|media|mnt|tmp|var/tmp))/[^:\"'\n]*", folder, text)
    text = re.sub(r"\"[^\n]*\"|(?<!\w)'[^\n]*'(?!\w)", "\"…\"", text)
    text = re.sub(r"\b(?!file|qrc|qs)\w+://\S+|\b[\w.+-]+@[\w-]+\.[\w.]+|\b\d{1,3}(?:\.\d{1,3}){3}\b|\b(?:[0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}\b", "(address)", text)
    text = re.sub(r"\b[0-9a-f]{16,}\b", "…", text)
    for name in NAMES:
        text = name.sub("…", text)
    return " ".join(text.split())[:300]


def record(kind, when, what, where="", detail="", version="", count=1):
    same = re.sub(r"0x[0-9a-fA-F]+|\d+", "", what if kind == "qml" else f"{what} {' < '.join(detail.split(' < ')[:2])}")
    return {"k": kind, "id": hashlib.sha1(f"{kind} {where} {same}".encode()).hexdigest()[:10], "first": int(when), "last": int(when), "n": count,
            "version": version or VERSION, "what": what, "where": where, "detail": detail}


# --- Where errors come from: each gives records newer than what `state` says, and moves it on ---

LINE = re.compile(r"^(?:(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)\S*)?\s*(WARN|ERROR|FATAL|CRITICAL|INFO)\s?([\w.]*): ?(.*)$")
PLACE = re.compile(r"^(?:QML [^\[:]+ at )?(\S+\.(?:qml|js|mjs))(?:\[|:)(-?\d+)(?::-?\d+)?\]?:? ?(.*)$")
# What these say may name a network, a device or a town
CLOSED = re.compile(r"(?i)vpn|nmcli|network|near|weather|hotspot|bluetooth")


def moment(text):
    try:
        return datetime.datetime.fromisoformat(text).timestamp()
    except (TypeError, ValueError):
        return time.time()


def shell_line(level, topic, text):
    """(what, where) of a line that is an error of ours, None for what Qt and drivers say among themselves"""
    place = PLACE.match(text)
    if level == "INFO" or topic == "qt.qml.usedbeforedeclared" or text.startswith("---") or not (place or level != "WARN" or topic in ("", "scene", "qml") or topic.startswith("caelestia")):
        return None
    where = ""
    if place:
        file = re.sub(r"^(?:qs:)?@?(?:/qs/)?|^qrc:/qt/qml/", "", re.sub(rf"^(?:file://)?{re.escape(RELEASES)}[^/]+/", "", place[1]))
        where, text = f"{scrub(file)}:{place[2].lstrip('-')}", place[3]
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
            new = record("qml", moment(when), *got, version=version)
            old = found.setdefault(new["id"], new)
            if old is not new:
                old["n"] += 1
                old["last"] = new["last"]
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


def crashes(state):
    out, known = [], state.setdefault("pids", [])
    fields = "COREDUMP_EXE,COREDUMP_CMDLINE,COREDUMP_PID,COREDUMP_SIGNAL_NAME,MESSAGE"
    for entry in journal(state, "crash", f"--output-fields={fields}", "MESSAGE_ID=fc2e22bc6ee647b6b90729ab34a250b1"):
        exe, line, pid = (str(entry.get(f"COREDUMP_{part}") or "") for part in ("EXE", "CMDLINE", "PID"))
        twice = pid in known
        known.append(pid)
        if twice or not ours(exe, line):
            continue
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


SOURCES = [shell_logs, crashes, gpu, safe_mode, modules]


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
        if style is not None:
            records.append(numbers(style, state))
        if keep:
            store(records)
        write(STORE / "state.json", state)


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
    return {"crash": "{} crashed", "safe": "Started in safe mode {}", "gpu": "Graphics card: {}", "module": "Module {} does not work"}.get(e["k"], "{}").format(e["what"])


def as_text(errors):
    out = []
    for e in errors:
        out.append(f"{e['n']:>6} x  {time.strftime('%Y-%m-%d %H:%M', time.localtime(e['last']))}  {title(e)}")
        out += [f"{'':10}{line}" for line in (e["where"], e["detail"], f"since {time.strftime('%Y-%m-%d %H:%M', time.localtime(e['first']))}, in {', '.join(e['versions'])}") if line]
    return "\n".join(out) or "No errors."


def report():
    errors, samples, starts = gathered()
    cards = {f"{read(c + '/vendor').strip()}:{read(c + '/device').strip()} {os.path.basename(os.path.realpath(c + '/driver'))}" for c in glob.glob("/sys/class/drm/card?/device") if read(c + "/vendor")}
    lines = ["Muda report", "", f"Made      {time.strftime('%Y-%m-%d %H:%M')}", f"Version   {VERSION}", f"Style     {samples[-1]['style'] if samples else 'unknown'}",
             f"Hyprland  {(run('Hyprland', '--version').splitlines() or ['unknown'])[0][:60]}", f"Shell     {(run('qs', '--version').splitlines() or ['unknown'])[0][:80]}",
             f"Kernel    {platform.release()}", f"Graphics  {', '.join(sorted(cards)) or 'unknown'}", "",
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


def main(argv):
    action = argv[0] if argv else ""
    answer = {"ok": True}
    if action == "sample":
        if switched_on():
            collect(argv[1] if len(argv) > 1 else "")
    elif action == "read":
        errors, samples, starts = gathered()
        answer |= {"on": switched_on(), "errors": errors[:200], "day": buckets(samples, 86400, 96), "week": buckets(samples, WEEK, 84),
                   "now": samples[-1] if samples else None, "ready": starts[-1]["ready"] if starts else None}
    elif action == "switch" and argv[1:] in (["on"], ["off"]):
        if argv[1] == "on" and not switched_on():
            collect(keep=False)  # what happened while it was off stays unknown
        write(CONFIG, {"format": 1, "on": argv[1] == "on"})
        answer["on"] = argv[1] == "on"
    elif action == "clear":
        with alone():
            for path in days():
                path.unlink()
    elif action == "report":
        answer["path"] = report()
    elif action == "errors":
        if switched_on():
            collect()
        else:
            print("Diagnostics are off: nothing new is written down.\n")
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
