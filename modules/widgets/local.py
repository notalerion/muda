# SPDX-License-Identifier: GPL-3.0-or-later
"""What this computer itself knows, for widgets.py: agents, repositories, broken services, and GitHub through the `gh` that is signed in."""

import json
import os
import re
import subprocess
import sys
from datetime import date, datetime, timedelta
from pathlib import Path

HOME = Path.home()
NAME = re.compile(r"[A-Za-z0-9-]{1,39}")


class Problem(Exception):
    pass


def run(*command, seconds=20, **more):
    try:
        done = subprocess.run(command, capture_output=True, text=True, timeout=seconds, stdin=subprocess.DEVNULL, env={**os.environ, **more})
    except FileNotFoundError as e:
        raise Problem(f"{command[0]} is not installed") from e
    except subprocess.TimeoutExpired as e:
        raise Problem("No answer in time") from e
    return done.returncode, done.stdout, done.stderr


# --- GitHub ---

def ask_github(query, **values):
    code, out, err = run("gh", "api", "graphql", "-f", f"query={query}", *(x for k, v in values.items() for x in ("-f", f"{k}={v}")))
    if code != 0:
        if "auth login" in err or "401" in err:
            raise Problem("Sign in once with: gh auth login")
        raise Problem("This user is not known" if "Could not resolve" in err else "No answer from github.com")
    return json.loads(out)["data"]


def github(user):
    """The last 53 weeks, one number a day, oldest first; the first day is a Sunday"""
    if user and not NAME.fullmatch(user):
        raise Problem("This user is not known")
    part = "{login contributionsCollection{contributionCalendar{totalContributions weeks{contributionDays{date contributionCount}}}}}"
    said = ask_github(f"query($u:String!){{who:user(login:$u){part}}}", u=user) if user else ask_github(f"{{who:viewer{part}}}")
    year = said["who"]["contributionsCollection"]["contributionCalendar"]
    days = [d for w in year["weeks"] for d in w["contributionDays"]]
    return {"user": said["who"]["login"], "total": year["totalContributions"], "first": days[0]["date"], "days": [d["contributionCount"] for d in days]}


def tune(levels):
    """A year as a music box plays it: 53 letters a day of the week, "a" for silence to "k" for loud, monday lowest"""
    if not re.fullmatch(r"[a-k]{371}", levels):
        raise Problem("This is not a year")
    import array
    import math
    import tempfile
    import wave
    rate, step = 22050, 0.17
    sound = array.array("f", bytes(4 * int(rate * (53 * step + 1.4))))
    for day, tone in enumerate((261.6, 293.7, 329.6, 392.0, 440.0, 523.3, 587.3)):
        # A tooth of steel: the tone, a high one that dies at once, and the click
        long_ = int(rate * 1.2)
        ring = [math.exp(-4.2 * i / rate) * math.sin(6.28319 * 2 * tone * i / rate) + 0.35 * math.exp(-13 * i / rate) * math.sin(6.28319 * 10.8 * tone * i / rate) for i in range(long_)]
        for week in range(53):
            loud = (ord(levels[week * 7 + day]) - 97) / 10
            if loud:
                at = int(rate * step * week) + day * 90
                for i in range(min(long_, len(sound) - at)):
                    sound[at + i] += loud * ring[i]
    top = max(1.0, max(map(abs, sound)))
    with tempfile.NamedTemporaryFile(suffix=".wav") as file:
        with wave.open(file, "wb") as out:
            out.setnchannels(1)
            out.setsampwidth(2)
            out.setframerate(rate)
            out.writeframes(array.array("h", (int(15000 * v / top) for v in sound)).tobytes())
        file.flush()
        run("pw-play", "--volume", "0.5", file.name, seconds=30)
    return {}


def reviews():
    said = ask_github('{search(query:"is:pr is:open review-requested:@me archived:false",type:ISSUE,first:5){nodes{... on PullRequest{title url}}}}')
    return {"list": [n for n in said["search"]["nodes"] if n]}


# --- Agents: what Claude Code writes down about each of its sessions ---

def agents():
    out = []
    for file in HOME.glob(".claude*/sessions/*.json"):
        try:
            a = json.loads(file.read_text())
            pid = int(a["pid"])
            if not Path(f"/proc/{pid}").exists():
                continue
            out.append({"pid": pid, "name": Path(a.get("cwd") or "/").name or "/", "state": {"busy": "works", "waiting": "waits"}.get(a.get("status"), "rests"),
                        "since": int(a.get("statusUpdatedAt") or 0), "pane": str(a.get("tmux") or ""), "why": str(a.get("waitingFor") or "")[:80]})
        except (OSError, ValueError, KeyError, TypeError):
            continue
    return {"list": sorted(out, key=lambda a: ({"waits": 0, "works": 1}.get(a["state"], 2), a["since"]))}


def parents(pid):
    while pid > 1:
        yield pid
        try:
            pid = int(Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()[1])
        except (OSError, ValueError, IndexError):
            return


def show(pid, pane):
    """Brings the terminal of an agent to the front, in tmux too"""
    pids = [int(pid)]
    if m := re.fullmatch(r"(.*):(@\d+)\.(%\d+)", pane):
        run("tmux", "select-window", "-t", m[2])
        run("tmux", "select-pane", "-t", m[3])
        clients = [line.split(" ", 2) for line in run("tmux", "list-clients", "-F", "#{client_pid} #{client_name} #{session_name}")[1].splitlines()]
        if not clients:
            raise Problem("No terminal shows it")
        here = next((c for c in clients if c[2] == m[1]), clients[0])
        run("tmux", "switch-client", "-c", here[1], "-t", m[3])
        pids = [int(here[0])]
    try:
        windows = {w["pid"]: w["address"] for w in json.loads(run("hyprctl", "clients", "-j")[1])}
    except ValueError as e:
        raise Problem("No terminal shows it") from e
    for p in pids:
        for q in parents(p):
            if q in windows:
                run("hyprctl", "dispatch", f'hl.dsp.focus({{ window = "address:{windows[q]}" }})')
                return {}
    raise Problem("No terminal shows it")


# --- Repositories ---

def ask_git(folder, *args):
    quiet = ("-c", "core.fsmonitor=false", "-c", "log.showSignature=false")
    return run("git", "--no-optional-locks", *quiet, "-C", str(folder), *args, GIT_NO_LAZY_FETCH="1")


def git(folder, *args):
    return ask_git(folder, *args)[1]


def has_own_filters(repo):
    code, names, *_ = ask_git(repo, "config", "--show-scope", "--name-only", "--get-regexp", r"^filter\.")
    return code not in (0, 1) or any(line.split("\t")[0] in ("local", "worktree") for line in names.splitlines())


def repositories(folder):
    """Under a folder, two deep; without one, those in the folders of the home directory"""
    top = Path(folder).expanduser() if folder else HOME
    if not top.is_dir():
        raise Problem("This folder is not there")
    found = [p.parent for way in ("*/.git", "*/*/.git") for p in top.glob(way) if not any(x.startswith(".") for x in p.relative_to(top).parts[:-1])]
    return ([top] if (top / ".git").exists() else []) + sorted(found)[:200]


def each(work, folder):
    from concurrent.futures import ThreadPoolExecutor
    with ThreadPoolExecutor(6) as pool:
        return list(pool.map(work, repositories(folder)))


def unsaved(folder):
    def look(repo):
        files, ahead, oldest = 0, 0, 0
        said = "" if has_own_filters(repo) else git(repo, "status", "--porcelain=v2", "--branch", "--ignore-submodules=all", "-z")
        for line in said.split("\0"):
            if line.startswith("# branch.ab"):
                ahead = int(line.split()[2])
            elif line[:2] in ("1 ", "2 ", "u ", "? "):
                files += 1
                name = line[2:] if line[0] == "?" else line.split(" ", {"1": 8, "2": 9, "u": 10}[line[0]])[-1]
                try:
                    at = (repo / name).lstat().st_mtime
                    oldest = min(oldest or at, at)
                except OSError:
                    pass
        return {"name": repo.name, "path": str(repo), "files": files, "ahead": ahead, "since": int(oldest * 1000)}
    bad = [r for r in each(look, folder) if r["files"] or r["ahead"]]
    bad.sort(key=lambda r: (r["files"] == 0, -r["files"], -r["ahead"]))
    return {"list": bad[:7], "more": max(0, len(bad) - 7)}


def commits(folder, count):
    """Own commits of the last days: {"2026-01-31": [24 numbers]}"""
    first = date.today() - timedelta(days=min(60, int(count)) - 1)
    def look(repo):
        me = git(repo, "config", "user.email").strip()
        if not me:
            return []
        return git(repo, "log", "--all", "--no-merges", "--fixed-strings", f"--author={me}", f"--since={first} 00:00", "--format=%at").split()
    days = {}
    for t in {t for times in each(look, folder) for t in times}: # a second copy of a repository counts once
        at = datetime.fromtimestamp(int(t))
        if at.date() >= first:
            days.setdefault(str(at.date()), [0] * 24)[at.hour] += 1
    return {"days": days}


# --- Services ---

def failed():
    names = []
    # Programs started from a menu and helpers of one moment are no services of the user
    passing = re.compile(r"app-|run-|.*@.*[0-9a-f]{8}|.*@\d+-\d+")
    for whose in ("--system", "--user"):
        try:
            names += [u["unit"] for u in json.loads(run("systemctl", whose, "--failed", "--output=json")[1] or "[]") if not passing.match(u["unit"])]
        except ValueError:
            continue
    return {"list": names}


def services():
    """Opens the app of the services"""
    subprocess.Popen([str(Path(__file__).resolve().parent.parent / "services/open")], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    return {}


WAYS = {"services": (services, 0), "github": (github, 1), "reviews": (reviews, 0), "agents": (agents, 0), "show": (show, 2), "tune": (tune, 1), "unsaved": (unsaved, 1), "commits": (commits, 2), "failed": (failed, 0)}


def main(args):
    way, count = WAYS[args[0]]
    if len(args) != count + 1:
        sys.exit(f"{args[0]}: {count} values")
    try:
        said = {"ok": True, **way(*args[1:])}
    except Problem as e:
        said = {"ok": False, "error": str(e)}
    except Exception as e:  # an answer in a form nobody thought of
        print(f"widgets: {type(e).__name__}: {e}", file=sys.stderr)
        said = {"ok": False, "error": "The answer cannot be read"}
    print(json.dumps(said))
    sys.exit()
