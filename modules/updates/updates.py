#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Updates of the system, of programs, of firmware and of Muda. What needs the administrator is asked of system/muda-update.

  updates.py status                 what is known now, without the network
  updates.py look                   asks everybody for new versions; writes found.json. A line for each answer: { waits: [who did not answer yet] }
  updates.py run [undo [AT] | back ID | point | muda [alone]]   does it, in the background of the caller; how far: run.json
                                    alone: without a password, so without the copy of Muda for root; stops where the connection costs
  updates.py follow                 goes on with a run whose program ended
  updates.py set KEY VALUE          one setting (JSON)
  updates.py read ID...             these news were read
  updates.py firmware DEVICE        installs the firmware of one device
  updates.py points                 looks for restore points (password)
  updates.py pacnew show|keep|take FILE | bootmenu | prepare
  updates.py history                the last updates of the system
  updates.py muda-back [RELEASE]    goes back to the Muda before
                                    AT, RELEASE: as `status` told them; nothing is done when another update came since
  updates.py check                  whether every part of Muda loads
  updates.py checked                the same after an update, once

Every answer is one line of JSON. An error is a word that the service translates, or the text of the program.
"""

import fcntl
import importlib.machinery
import importlib.util
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import time
from contextlib import contextmanager
from datetime import datetime
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import hooks  # noqa: E402
from flatpak_words import language  # noqa: E402
from metered import metered  # noqa: E402
HERE = Path(__file__).resolve().parent
TREE = HERE.parent.parent
HOME = Path.home()
CONFIG = hooks.Kept(Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config") / "muda" / "updates.json")
STATE = Path(os.environ.get("XDG_STATE_HOME") or HOME / ".local/state") / "muda" / "updates"
CACHE = Path(os.environ.get("XDG_CACHE_HOME") or HOME / ".cache") / "muda" / "updates"
FOUND, RUN, AFTER = STATE / "found.json", STATE / "run.json", STATE / "after"
SYSTEM = HERE / "system" / "muda-update"
OF_ROOT = Path("/usr/lib/muda/current/modules/updates/system/muda-update")
NEWS = "https://archlinux.org/feeds/news/"
LONGEST_LOOK = 1200
START = {"format": 1, "every": 0, "quiet": False, "quietFrom": 9, "quietTo": 18, "pausedUntil": 0, "aur": False, "aurChosen": False, "flatpak": True,
         "point": True, "autoMuda": True, "read": []}
KERNEL = re.compile(r"linux(-(lts|zen|hardened|rt|rt-lts|cachyos.*))?|nvidia.*|amd-ucode|intel-ucode|linux-firmware.*|systemd|glibc|dbus(-broker)?|cryptsetup|btrfs-progs")
DRIVER = re.compile(r"nvidia.*|mesa|lib32-mesa|vulkan-.*|xf86-video.*|.*-ucode|linux-firmware.*|sof-firmware")
DESKTOP = re.compile(r"hyprland|hypr.*|quickshell.*|qt6-.*|mesa|vulkan-.*|wayland|pipewire.*|wireplumber|kwin|xdg-desktop-portal.*")

loader = importlib.machinery.SourceFileLoader("muda_update", str(SYSTEM))
system = importlib.util.module_from_spec(importlib.util.spec_from_loader("muda_update", loader))
loader.exec_module(system)
Problem = system.Problem
RUNNING = set()


def run(*args, wait=60, env=None, still=None):
    try:
        proc = subprocess.Popen(args, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, errors="replace", stdin=subprocess.DEVNULL,
                                start_new_session=True, env={**os.environ, "LC_ALL": "C.UTF-8", "LANGUAGE": "", **(env or {})})
    except FileNotFoundError:
        return 127, "", "missing"
    except OSError as e:
        return 1, "", str(e)
    RUNNING.add(proc)
    try:
        out, err = finished(proc, wait, still)
    except subprocess.TimeoutExpired as e:
        end(proc)
        return 1, "", str(e)
    except Problem:
        end(proc)
        raise
    finally:
        RUNNING.discard(proc)
    return proc.returncode, re.sub(r"\x1b\[[0-9;]*m", "", out).strip(), err.strip()


def finished(proc, wait, still):
    """Its output. `wait` seconds at most, and with `still` = (seconds, measure) only that long without a change of measure()"""
    begun = moved = time.monotonic()
    before = None
    while True:
        left = begun + wait - time.monotonic()
        try:
            return proc.communicate(timeout=max(0, min(left, 2) if still else left))
        except subprocess.TimeoutExpired:
            now = time.monotonic()
            if still and (size := still[1]()) != before:
                before, moved = size, now
            if now >= begun + wait or still and now >= moved + still[0]:
                raise


def end(proc):
    """The program and all it started: one that is left would hold the pipe, and with it us"""
    for sign in (signal.SIGTERM, signal.SIGKILL):
        try:
            os.killpg(proc.pid, sign)
            proc.communicate(timeout=3)
            return
        except subprocess.TimeoutExpired:
            continue
        except OSError:
            return


def leave(*_):
    for proc in list(RUNNING):
        try:
            os.killpg(proc.pid, signal.SIGTERM)
        except OSError:
            pass
    os._exit(0)


def read(path):
    try:
        got = json.loads(Path(path).read_text())
        return got if isinstance(got, dict) else {}
    except (OSError, ValueError):
        return {}


def write(path, data):
    hooks.write(path, json.dumps(data))


def settings():
    mine = CONFIG.read()
    # Only what has the right shape
    s = {**START, **{k: v for k, v in mine.items() if k not in START or type(v) is type(START[k])}}
    return {**s, "aur": s["aur"] and s["aurChosen"]}


def keep(**changed):
    CONFIG.write({**CONFIG.read(), "format": START["format"], **changed})


def aur_waits(found):
    """Until 0.0.10 the switch stood on by itself and was saved so with any other choice: only an "off" was a choice then"""
    mine = CONFIG.read()
    return bool(not mine.get("aurChosen") and mine.get("aur") is not False and helper() and found.get("aur"))


def for_root():
    """The program of the copy that only root can change. The first images have one that cannot renew itself yet"""
    try:
        able = "def renew(" in OF_ROOT.read_text()
    except OSError:
        able = False
    if not able:
        raise Problem("rootcopy")
    return OF_ROOT


def root(*args):
    if not shutil.which("pkexec"):
        raise Problem("polkit")
    code, out, err = run("pkexec", str(for_root()), *args, wait=600)
    if code in (126, 127) and not out:
        raise Problem("cancelled" if code == 126 or "dismissed" in err else "refused", err)
    try:
        said = json.loads(out.splitlines()[-1])
    except (ValueError, IndexError):
        raise Problem("other", err or out) from None
    if not said.pop("ok"):
        raise Problem(said["error"], said.get("detail", ""))
    return said


# --- Looking ---

def helper():
    return next((h for h in ("paru", "yay") if shutil.which(h)), "")


def arrived(base):
    size = 0
    for folder, _, files in os.walk(base):
        for name in files:
            try:
                size += os.stat(os.path.join(folder, name)).st_size
            except OSError:
                pass
    return size


def sweep(base):
    """pacman leaves its folder of half a download when it is ended in the middle: https://gitlab.archlinux.org/pacman/pacman/-/blob/v7.0.0/lib/libalpm/be_sync.c"""
    for left in base.glob("sync/download-*"):
        if time.time() - left.lstat().st_mtime > 2 * LONGEST_LOOK:
            shutil.rmtree(left, ignore_errors=True)


def look_system():
    """(list, trouble): what `pacman -Syu` would do, from a database of its own"""
    if not shutil.which("checkupdates") or not shutil.which("fakeroot"):
        raise Problem("contrib")
    base = CACHE / "pacman"
    base.mkdir(parents=True, exist_ok=True)
    sweep(base)
    code, out, err = run("checkupdates", "--nocolor", wait=LONGEST_LOOK, env={"CHECKUPDATES_DB": str(base)}, still=(60, lambda: arrived(base)))
    if code == 2:
        return [], ""
    if code:
        raise Problem("offline", err[-300:])
    waiting = {m[1]: (m[2], m[3]) for line in out.splitlines() if (m := re.match(r"(\S+) (\S+) -> (\S+)", line))}
    code, plan, err = run("pacman", "-Sup", "--noconfirm", "--dbpath", str(base), "--logfile", "/dev/null", "--print-format", "MUDA %r %n %v %s", wait=60)
    found = []
    for line in plan.splitlines():
        f = line.split()
        if len(f) == 5 and f[0] == "MUDA":
            found.append({"name": f[2], "from": waiting.get(f[2], ("",))[0], "to": f[3], "size": int(f[4]) if f[4].isdigit() else 0, "repo": f[1]})
    if code or not found:
        # It would stop, for example at two packages that exclude each other: said before, not in the middle
        found = [{"name": n, "from": a, "to": b, "size": 0, "repo": ""} for n, (a, b) in waiting.items()]
        return found, "\n".join(x for x in err.splitlines() if x.startswith(("error", "::")))[-500:]
    return found, ""


def look_aur():
    if not helper():
        return []
    code, out, err = run(helper(), "-Qua", wait=90)
    return [{"name": m[1], "from": m[2], "to": m[3]} for line in out.splitlines() if (m := re.match(r"(\S+) (\S+) -> (\S+)(?!.*\[ignored\])", line))]


def look_flatpak():
    if not shutil.which("flatpak"):
        return []
    code, out, err = run("flatpak", "remote-ls", "--updates", "--columns=application,name,version,download-size", wait=90)
    rows = [line.split("\t") for line in out.splitlines() if "\t" in line]
    return [{"id": r[0], "name": (r + [""])[1] or r[0], "to": (r + ["", ""])[2], "text": (r + ["", "", ""])[3].replace("\xa0", " ")} for r in rows if re.fullmatch(r"[\w.-]+", r[0])]


def look_firmware(force=False):
    if not shutil.which("fwupdmgr"):
        return []
    old = read(FOUND)
    if not force and time.time() - old.get("firmwareAt", 0) < 86400 and isinstance(old.get("firmware"), list):
        return old["firmware"]
    run("fwupdmgr", "refresh", "--no-unreported-check", wait=60)
    code, out, err = run("fwupdmgr", "get-updates", "--json", "--no-unreported-check", wait=60)
    try:
        devices = json.loads(out).get("Devices", [])
    except ValueError:
        return []
    found = []
    for d in devices:
        if new := (d.get("Releases") or [None])[0]:
            found.append({"id": str(d.get("DeviceId", "")), "name": str(d.get("Name", "")), "from": str(d.get("Version", "")), "to": str(new.get("Version", "")),
                          "size": int(new.get("Size") or 0), "text": plain(str(new.get("Description") or new.get("Summary") or ""))[:1500],
                          "restart": "needs-reboot" in d.get("Flags", []), "urgent": new.get("Urgency") in ("high", "critical")})
    return found


def plain(text):
    import html
    text = re.sub(r"<li[^>]*>", "\n• ", re.sub(r"</(p|pre|ul|ol|h\d)>|<br\s*/?>", "\n", text))
    return re.sub(r"\n\s*\n\s*(\n\s*)*", "\n\n", html.unescape(re.sub(r"<[^>]+>", "", text))).strip()


def look_news(since):
    """What Arch wrote since the last update. Some of it asks for something by hand"""
    import html
    import urllib.request
    import xml.etree.ElementTree as ET
    from email.utils import parsedate_to_datetime
    try:
        with urllib.request.urlopen(urllib.request.Request(NEWS, headers={"User-Agent": "news-reader"}), timeout=20) as answer:
            items = ET.fromstring(answer.read(3_000_000)).iter("item")
        found = []
        for i in items:
            when = parsedate_to_datetime(i.findtext("pubDate", "")).timestamp()
            if when < since:
                continue
            title, body = i.findtext("title", ""), i.findtext("description", "")
            hand = re.search(r"manual(ly)? intervention|intervention (is )?required|before (upgrading|updating)|--overwrite|pacman -[RSUD]|<code>", title + body, re.I)
            found.append({"id": i.findtext("guid") or title, "at": int(when), "title": html.unescape(title), "text": plain(body)[:6000],
                          "link": i.findtext("link", ""), "hand": bool(hand)})
        return found
    except (OSError, ValueError, TypeError, ET.ParseError) as e:
        raise Problem("news", str(e)) from None


def muda(*args, wait=60, **more):
    return run(str(TREE / "bin/muda"), *args, wait=wait, **more)


def look_muda():
    code, out, err = muda("update", "--look", wait=120)
    try:
        return json.loads(out.splitlines()[-1])
    except (ValueError, IndexError):
        raise Problem("muda", err[-300:]) from None


def last_updates():
    return [t for t in system.transactions(system.tail(system.PACLOG, 8_000_000)) if t["full"] and t["items"]]


def stamp(text):
    try:
        return int(datetime.fromisoformat(text).timestamp())
    except ValueError:
        return 0


def tell_waits(names):
    print(json.dumps({"ok": True, "waits": names}), flush=True)


def look(manual=False):
    from concurrent.futures import ThreadPoolExecutor, as_completed  # here and not above: `status` is asked often and must be quick
    done = last_updates()
    since = max(stamp(done[-1]["at"]) if done else 0, time.time() - 60 * 86400)
    old = read(FOUND)
    jobs = {"system": look_system, "aur": look_aur, "flatpak": look_flatpak, "firmware": lambda: look_firmware(manual), "news": lambda: look_news(since), "muda": look_muda}
    found = {"format": 1, "at": int(time.time()), "firmwareAt": int(time.time()) if manual or time.time() - old.get("firmwareAt", 0) >= 86400 else old.get("firmwareAt", 0), "errors": {}, "trouble": ""}
    waits = list(jobs)
    signal.signal(signal.SIGTERM, leave)
    tell_waits(waits)
    with ThreadPoolExecutor(len(jobs)) as pool:
        asked = {pool.submit(j): n for n, j in jobs.items()}
        for job in as_completed(asked):
            name = asked[job]
            try:
                found[name] = job.result()
            except Problem as e:
                found[name], found["errors"][name] = old.get(name, {} if name == "muda" else []), e.word
            except Exception as e:
                found[name], found["errors"][name] = old.get(name, {} if name == "muda" else []), f"{type(e).__name__}: {e}"
            waits.remove(name)
            if name == "muda" and waits:
                errors = {k: v for k, v in {**old.get("errors", {}), **found["errors"]}.items() if k != "muda" or k in found["errors"]}
                write(FOUND, {**old, "errors": errors, "muda": found["muda"]})
            tell_waits(waits)
    if isinstance(found["system"], tuple):
        found["system"], found["trouble"] = found["system"]
    if "system" in found["errors"]:
        found["at"] = old.get("at", 0) # nothing is known that was not known before
    for p in found["system"]:
        p["kind"] = "kernel" if re.fullmatch(r"linux(-(lts|zen|hardened|rt|rt-lts|cachyos[a-z0-9-]*))?", p["name"]) else "driver" if DRIVER.fullmatch(p["name"]) else "desktop" if DESKTOP.fullmatch(p["name"]) else ""
    found["sizes"] = old.get("sizes", {}) if "system" in found["errors"] else system.update_sizes(CACHE / "pacman") if found["system"] else {}
    found["ignored"] = run("pacman-conf", "IgnorePkg")[1].split()
    write(FOUND, found)
    return {}


# --- What is true now ---

def restart():
    """What was replaced under the running system: "" | "session" | "restart", and because of what"""
    try:
        boot = int(re.search(r"^btime (\d+)", Path("/proc/stat").read_text(), re.M)[1])
    except (OSError, TypeError):
        return {"need": "", "why": []}
    names = {i["name"] for t in system.transactions(system.tail(system.PACLOG, 4_000_000)) if stamp(t["at"]) > boot for i in t["items"]}
    here = Path("/usr/lib/modules") / os.uname().release
    why = sorted(n for n in names if KERNEL.fullmatch(n))
    if Path("/usr/lib/modules").is_dir() and not (here / "kernel").exists() and not (here / "pkgbase").exists():
        why = why or ["linux"]
    if why:
        return {"need": "restart", "why": why[:4]}
    why = sorted(n for n in names if DESKTOP.fullmatch(n))
    return {"need": "session" if why else "", "why": why[:4]}


def pacnews():
    return sorted(os.path.join(d, f) for d, _, files in os.walk("/etc") for f in files if f.endswith(".pacnew"))


def battery_low():
    supplies = Path("/sys/class/power_supply")
    def word(p, name):
        try:
            return (p / name).read_text().strip()
        except OSError:
            return ""
    all_ = list(supplies.iterdir()) if supplies.is_dir() else []
    levels = [int(word(p, "capacity") or 100) for p in all_ if word(p, "type") == "Battery" and word(p, "scope") != "Device"]
    plugged = any(word(p, "online") == "1" for p in all_ if word(p, "type") != "Battery")
    return bool(levels) and max(levels) < 25 and not plugged


def alive(r):
    """The program of this run is still there, not another one with its number"""
    if "ticks" in r:
        return r["ticks"] is not None and hooks.ticks(r.get("pid")) == r["ticks"]
    try:
        return b"updates.py" in Path(f"/proc/{int(r['pid'])}/cmdline").read_bytes()
    except (OSError, KeyError, ValueError):
        return False


def boot_menu():
    """on | off (can be switched on) | limine | "" (this boot loader has none)"""
    for unit in ("limine-snapper-sync.service", "grub-btrfsd.service"):
        code, out, _ = run("systemctl", "is-enabled", unit)
        if out == "enabled":
            return "limine" if unit.startswith("limine") else "on"
        if out == "disabled" and unit.startswith("grub") and shutil.which("grub-mkconfig"):
            return "off"
    return ""


def ways():
    """How this system can go back, as far as a user can see it"""
    place = system.mounts().get("/", ("", "", ""))
    known = read(system.POINTS)
    which = known.get("kind") or ("snapper" if shutil.which("snapper") and any(Path("/etc/snapper/configs").glob("*")) else "timeshift" if system.timeshift_ready() else "none")
    return {"kind": which, "file": place[1], "known": known.get("points", []), "at": known.get("at", 0), "started": system.started_point(),
            "menu": boot_menu(), "canPrepare": which == "none" and place[1] == "btrfs" and bool(shutil.which("snapper")) and not os.path.exists("/.snapshots")}


def flatpak_bytes(text):
    m = re.match(r"([\d.,]+)\s*(bytes?|[kMGT]i?B)", text)
    return int(float(m[1].replace(",", ".")) * 1000 ** ("b", "k", "M", "G", "T").index(m[2][0])) if m else 0


def short_of(s, found, which):
    """{ need, free } of the disk on which the updates that wait do not fit, None when they do"""
    needs = system.update_needs(found.get("sizes") if found.get("system") else {}, which)
    if s["flatpak"]:
        needs.append(("/var/lib/flatpak", sum(flatpak_bytes(f.get("text", "")) for f in found.get("flatpak", []))))
    short = system.lacking(needs)
    return dict(zip(("need", "free"), short)) if short else None


def status():
    if not RUN.exists():
        write(RUN, {}) # there from the start, so that the interface can watch it
    s, found, r = settings(), read(FOUND), read(RUN)
    for n in found.get("news", []):
        n["read"] = n["id"] in s["read"]
    plan = system.undo_plan()
    done = last_updates()
    back = ways()
    code, out, _ = muda("facts")
    return {"settings": s, "found": found, "run": r, "stale": r.get("state") == "working" and not alive(r), "restart": restart(), "pacnew": pacnews(), "ways": back, "short": short_of(s, found, back["kind"]), "aurWaits": aur_waits(found),
            "undo": {"at": stamp(plan["at"]), "count": plan["count"], "missing": plan["missing"]}, "last": stamp(done[-1]["at"]) if done else 0,
            "tools": {"check": bool(shutil.which("checkupdates")), "aur": helper(), "flatpak": bool(shutil.which("flatpak")), "firmware": bool(shutil.which("fwupdmgr")), "pacman": bool(shutil.which("pacman"))},
            "muda": read_line(out), "after": AFTER.exists(), "low": battery_low()}


def read_line(out):
    try:
        return json.loads(out.splitlines()[-1])
    except (ValueError, IndexError):
        return {}


def history():
    return {"items": [{"at": stamp(t["at"]), "count": len(t["items"]), "items": t["items"][:400]} for t in reversed(last_updates()[-12:])]}


# --- Doing it ---

class Run:
    def __init__(self, data):
        self.data = data

    def tell(self, **more):
        self.data.update(more)
        write(RUN, self.data)

    def step(self, name, **more):
        for s in self.data["steps"]:
            if s["name"] == name:
                s.update(more)
        self.tell(step=name)


@contextmanager
def awake():
    """No sleep, also with the lid closed, until this ends: however it does, the pipe closes, cat ends and the hold with it.
    Switching off stays free, for a battery that is empty"""
    try:
        lock = subprocess.Popen(["systemd-inhibit", "--no-ask-password", "--what=sleep:handle-lid-switch", "--who=Muda", "--why=An update is running", "--mode=block", "cat"],
                                stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except OSError:
        lock = None
    try:
        yield
    finally:
        if lock:
            lock.stdin.close()
            lock.wait()


def follow_root(r, verb, *args):
    """Starts the part of the administrator and repeats what it says until it is done"""
    ident = str(r.data["id"])
    if read(system.STATUS).get("id") != ident:
        r.tell(phase="password")
        root("start", verb, ident, *args)
    quiet = 0
    while True:
        said = read(system.STATUS)
        if said.get("mending"):
            r.data["mended"] = True
        r.tell(phase="mend" if said.get("mending") else said.get("step", ""), done=said.get("done", 0), total=said.get("total", 0), name=said.get("name", ""), point=said.get("point", ""))
        if said.get("state") != "working":
            break
        # A service that ended without a last word
        quiet = quiet + 1 if shutil.which("systemctl") and run("systemctl", "is-active", "muda-update.service")[1] not in ("active", "activating") else 0
        if quiet > 5:
            raise Problem("interrupted")
        time.sleep(0.7)
    r.tell(changed=bool(said.get("changed")), kept=said.get("kept", ""), old=said.get("old", ""))
    if said.get("state") != "done":
        raise Problem(said.get("error", "other"), said.get("detail", ""))


def logged(r, *args):
    """A program of the user; its last lines are kept"""
    with open(STATE / "programs.log", "w") as log:
        proc = subprocess.Popen(args, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace", cwd=HOME,
                                env={**os.environ, "LC_ALL": "C.UTF-8"})
        lines = []
        for line in proc.stdout:
            log.write(line)
            line = re.sub(r"\x1b\[[0-9;]*m", "", line).strip()
            lines = [*lines, line][-15:]
            if m := re.match(r"==> Making package: (\S+)", line):
                r.tell(phase="build", name=m[1])
        if proc.wait():
            raise Problem("program", "\n".join(lines)[-700:])


def do_aur(r):
    which = helper()
    extra = ["--skipreview"] if which == "paru" else ["--answerclean", "None", "--answerdiff", "None", "--answeredit", "None"]
    logged(r, which, "-Sua", "--noconfirm", "--sudo", "pkexec", *extra)


def steps_built(log):
    """(done, all) of what is compiled just now, in the words of ninja and cargo; (0, 0) when they do not say. Two may run
    beside each other: the larger one counts"""
    counts = {}
    for line in re.split(r"[\r\n]", log):
        if m := re.match(r"\[(\d+)/(\d+)\] ", line) or re.search(r"Building \[[=> ]*\] (\d+)/(\d+)", line):
            counts[int(m[2])] = int(m[1])
        elif re.match(r"-- Build files have been written|Installed in |\s*Finished ", line):
            counts.clear()
    return max(((done, every) for every, done in counts.items() if done < every), key=lambda c: c[1], default=(0, 0))


def build(r, *verb):
    """bin/muda with a verb that compiles, and how far that is, from the log it writes"""
    begun = time.time()
    releases = Path(os.environ.get("MUDA_SHARE") or Path(os.environ.get("XDG_DATA_HOME") or HOME / ".local/share") / "muda") / "releases"

    def written(log):
        try:
            return log.stat().st_mtime
        except OSError:
            return 0

    def far():
        if r.data["alone"] and r.data["phase"] != "build" and metered():
            raise Problem("metered")
        log = max(releases.glob("*/build/build.log"), key=written, default=None)
        if log and written(log) >= begun:
            done, every = steps_built(system.tail(log, 60_000))
            if (r.data["phase"], r.data["done"], r.data["total"]) != ("build", done, every):
                r.tell(phase="build", done=done, total=every)

    code, out, err = muda(*verb, wait=3600, still=(3600, far), env={"CARGO_TERM_PROGRESS_WHEN": "always", "CARGO_TERM_PROGRESS_WIDTH": "80"})
    return code, re.sub(r"[^\n]*\r", "", err or out)[-600:]


def do_muda(r):
    code, said = build(r, "update", *(["--alone"] if r.data["alone"] else []))
    if code:
        raise Problem("muda", said)


def hand_over(facts):
    """The steps that are left belong to the release that was just made"""
    now = Path(facts.get("path") or TREE)
    if TREE.parent.name != "releases" or now == TREE:
        return
    env = {k: v.replace(str(TREE), str(now)) for k, v in os.environ.items()}
    os.execve(sys.executable, [sys.executable, str(now / "modules/updates/updates.py"), "follow"], env)


def do_fit(r):
    """Muda is built for one Hyprland and one Qt"""
    facts = read_line(muda("facts")[1])
    if facts.get("release") and (facts.get("stale") or facts.get("libs")):
        code, said = build(r, "rebuild")
        if code:
            raise Problem("rebuild", said)


def muda_waits(found):
    new = found.get("muda", {})
    return bool(new.get("new")) and new.get("signed") != "no"


def only_apps(s, found):
    of_system = found.get("system") or "system" in found.get("errors", {}) or s["aur"] and found.get("aur") or muda_waits(found)
    return bool(s["flatpak"] and found.get("flatpak")) and not of_system


def blocked(s, found):
    """A lock of pacman is not looked at here: only root sees whether somebody holds it or a power cut left it, and mends that"""
    if battery_low():
        return "battery"
    if not only_apps(s, found) and any(n["hand"] and n["id"] not in s["read"] for n in found.get("news", [])):
        return "news"
    return ""


def root_follows_user():
    if not OF_ROOT.exists():
        return False
    user_ch = read_line(muda("facts")[1]).get("channel") or "stable"
    if user_ch not in ("beta", "dev"):
        return True
    try:
        root_ch = Path("/usr/lib/muda/channel").read_text().strip()
    except OSError:
        root_ch = "stable"
    return root_ch in ("beta", "dev")


def steps_for(kind, s, found, alone):
    if kind == "muda":
        return ["muda", *(["system"] if not alone and root_follows_user() else [])]
    if kind == "install":
        if only_apps(s, found):
            return ["flatpak"]
        names = [*(["muda"] if muda_waits(found) else []), "system"]
        names += ["aur"] if s["aur"] and helper() and found.get("aur") else []
        names += ["flatpak"] if s["flatpak"] and found.get("flatpak") else []
        return names + ["fit", "check"]
    return ["system", "fit", "check"] if kind == "undo" else ["system"]


@contextmanager
def one_at_a_time():
    """Two that begin in the same moment: the second one sees the first in run.json"""
    STATE.mkdir(parents=True, exist_ok=True)
    with open(STATE / "run.lock", "w") as file:
        fcntl.flock(file, fcntl.LOCK_EX)
        yield


def start(kind="install", more=""):
    with one_at_a_time():
        r = begin(kind, more)
    with awake():
        go(r)


def begin(kind, more):
    old = read(RUN)
    if old.get("state") == "working" and alive(old):
        raise Problem("busy")
    s, found = settings(), read(FOUND)
    if word := blocked(s, found) if kind in ("install", "undo") else "":
        if not (kind == "undo" and word == "news"):
            raise Problem(word)
    if kind == "install" and (short := short_of(s, found, ways()["kind"])):
        raise Problem("space", f"{short['need']} {short['free']}")
    if kind == "undo" and more and more != str(stamp(system.undo_plan()["at"])):
        raise Problem("newer")
    alone = more == "alone"
    r = Run({"format": 1, "id": int(time.time()), "kind": kind, "alone": alone, "back": more, "pid": os.getpid(), "ticks": hooks.ticks(os.getpid()), "state": "working", "error": "", "detail": "", "at": int(time.time()),
             "done": 0, "total": 0, "name": "", "phase": "", "point": "", "changed": False,
             "steps": [{"name": n, "state": "waiting", "error": ""} for n in steps_for(kind, s, found, alone)]})
    r.tell()
    return r


def follow():
    with one_at_a_time():
        r = Run(read(RUN))
        if r.data.get("state") != "working" or r.data.get("pid") != os.getpid() and alive(r.data):
            return
        r.tell(pid=os.getpid(), ticks=hooks.ticks(os.getpid()))
    with awake():
        go(r)


def go(r):
    s = settings()
    kind = r.data["kind"]
    facts = read_line(muda("facts")[1])
    commit = [facts["commit"]] if OF_ROOT.exists() and facts.get("commit") else []
    order = {"install": ["install", *([] if s["point"] else ["no-point"]), *commit], "undo": ["undo"], "back": ["back", r.data["back"]], "point": ["point"],
             "muda": ["renew", *commit]}[kind]
    todo = {"muda": lambda: do_muda(r), "system": lambda: follow_root(r, *order), "aur": lambda: do_aur(r), "flatpak": lambda: logged(r, "env", f"LANGUAGE={language()}", "flatpak", "update", "-y", "--noninteractive"),
            "fit": lambda: do_fit(r), "check": lambda: r.tell(broken=check()["broken"])}
    for step in list(r.data["steps"]):
        if step["state"] in ("done", "failed"):
            continue
        r.tell(done=0, total=0, name="", phase="")
        r.step(step["name"], state="working")
        try:
            todo[step["name"]]()
            r.step(step["name"], state="done")
        except Problem as e:
            if e.word == "metered":
                r.step(step["name"], state="waiting")
                r.tell(state="stopped", error=e.word, ended=int(time.time()))
                return
            r.step(step["name"], state="failed", error=e.word, detail=e.detail)
            if step["name"] == ("muda" if kind == "muda" else "system"):
                if r.data.get("changed"):
                    mark("system")
                r.tell(state="failed", error=e.word, detail=e.detail, ended=int(time.time()))
                return
        if step["name"] in ("muda", "fit"):
            hand_over(read_line(muda("facts")[1]))
    if kind in ("install", "undo", "muda"):
        mark("muda" if kind == "muda" else "system")
        found = read(FOUND)
        for s_ in r.data["steps"]:
            if s_["state"] == "done" and s_["name"] in ("system", "aur", "flatpak"):
                found[s_["name"]] = []
            elif s_["state"] == "done" and s_["name"] == "muda":
                found["muda"] = {**found.get("muda", {}), "new": False}
        if found:
            write(FOUND, {**found, "trouble": ""})
    r.tell(state="done", step="", phase="", name="", ended=int(time.time()))


# --- Does Muda still work ---

def mark(what):
    """The next start of the desktop looks once whether everything loads"""
    STATE.mkdir(parents=True, exist_ok=True)
    AFTER.write_text(what)


def parts():
    base = Path(os.environ.get("MUDA_PROFILES_ROOT") or TREE / "prototype/profiles")
    files = [p for p in sorted(base.glob("slots/*/*/Surface.qml")) if p.parent.name not in ("broken", "stalled")]
    return files + sorted(base.glob("styles/*/settings/Kit.qml")) + sorted(base.glob("styles/*/settings/pages/*Page.qml"))


def check():
    """{ broken: [{ kind, name, text }] }"""
    broken = []
    facts = read_line(muda("facts")[1])
    if facts.get("libs"):
        broken.append({"kind": "libs", "name": " ".join(facts["libs"]), "text": ""})
    if facts.get("safe"):
        broken.append({"kind": "safe", "name": str(facts["safe"]), "text": facts.get("reason", "")})
    engine = TREE / "shell/profiles/modules_engine.py"
    code, out, _ = run("python3", str(engine), "list", "--json", wait=30)
    try:
        said = json.loads(out)
        for m in said["modules"]:
            if m["appliedSource"] and m["state"] != "on":
                broken.append({"kind": "module", "name": m["name"], "text": str(m.get("reason", ""))})
    except (ValueError, KeyError):
        pass
    files = parts()
    if shutil.which("qs") and files and os.environ.get("WAYLAND_DISPLAY"):
        CACHE.mkdir(parents=True, exist_ok=True)
        (CACHE / "parts").write_text("\n".join(map(str, files)))
        built = (TREE / "build/prefix/lib/qt6").resolve()
        modules = ":".join([str(built / "qml-local"), str(built / "qml"), *filter(None, [os.environ.get("QML_IMPORT_PATH")])])
        code, out, err = run("qs", "-p", str(HERE / "look"), wait=120, env={"QML_IMPORT_PATH": modules, "QML2_IMPORT_PATH": modules, "MUDA_PARTS": str(CACHE / "parts"), "QT_QUICK_BACKEND": "software"})
        text = out + "\n" + err
        for m in re.finditer(r"PART-BROKEN (\S+) (.*)", text):
            p = Path(m[1])
            broken.append({"kind": "part", "name": f"{p.parent.parent.name} ({p.parent.name})" if p.name == "Surface.qml" else p.stem, "text": m[2][:300]})
        if "PARTS-LOOKED" not in text:
            broken.append({"kind": "shell", "name": "qs", "text": text.strip()[-300:]})
    write(STATE / "check.json", {"at": int(time.time()), "broken": broken})
    return {"broken": broken}


def checked():
    what = AFTER.read_text().strip() if AFTER.exists() else ""
    said = check() if what else {"broken": []}
    AFTER.unlink(missing_ok=True)
    return {"what": what, **said}


def set_(key, value):
    value = json.loads(value)
    if key not in START or key in ("format", "read", "aurChosen") or type(value) is not type(START[key]):
        raise Problem("verb")
    if key in ("quietFrom", "quietTo") and not 0 <= value <= 23 or key == "every" and value not in (0, 1, 7):
        raise Problem("verb")
    keep(**{key: value}, **({"aurChosen": True} if key == "aur" else {}))
    return {}


def main(args):
    match args:
        case ["status"]:
            return status()
        case ["look", *how]:
            return look("manual" in how)
        case ["channel", which] if which in ("stable", "beta", "dev"):
            code, out, err = muda("channel", which)
            if code:
                raise Problem("muda", (err or out)[-300:])
            fresh = look_muda()
            old = read(FOUND)
            errors = {k: v for k, v in (old.get("errors") or {}).items() if k != "muda"}
            write(FOUND, {**old, "errors": errors, "muda": fresh})
            return {"channel": which, "muda": fresh}
        case ["run", *rest] if rest in ([], ["undo"], ["point"], ["muda"], ["muda", "alone"]) or rest[:1] in (["back"], ["undo"]) and len(rest) == 2:
            return start(*(rest or ["install"]))
        case ["follow"]:
            return follow()
        case ["set", key, value]:
            return set_(key, value)
        case ["read", *ids]:
            s = settings()
            keep(read=[*s["read"], *(i for i in ids if i not in s["read"])][-100:])
        case ["firmware", device] if re.fullmatch(r"[0-9a-f]{40}", device):
            if battery_low():
                raise Problem("battery")
            code, out, err = run("fwupdmgr", "update", device, "--assume-yes", "--no-reboot-check", "--no-unreported-check", wait=1800)
            if code:
                raise Problem("program", (err or out)[-500:])
            found = read(FOUND)
            write(FOUND, {**found, "firmware": [f for f in found.get("firmware", []) if f["id"] != device]})
            return {"restart": next((f["restart"] for f in found.get("firmware", []) if f["id"] == device), False)}
        case ["points" | "bootmenu" | "prepare" as verb]:
            root(verb)
        case ["pacnew", "show" | "keep" | "take" as verb, name]:
            return root("pacnew", verb, name)
        case ["history"]:
            return history()
        case ["muda-back", *seen] if len(seen) < 2:
            if seen and read_line(muda("facts")[1]).get("previous", [])[:1] != seen:
                raise Problem("newer")
            code, out, err = muda("rollback", wait=3600)
            if code:
                raise Problem("muda", (err or out)[-600:])
            found = read(FOUND)
            write(FOUND, {**found, "muda": {**found.get("muda", {}), "new": False}})
        case ["check"]:
            return check()
        case ["checked"]:
            return checked()
        case _:
            print(__doc__.strip(), file=sys.stderr)
            raise Problem("verb")
    return {}


if __name__ == "__main__":
    try:
        print(json.dumps({"ok": True, **(main(sys.argv[1:]) or {})}))
    except Problem as e:
        print(json.dumps({"ok": False, "error": e.word, "detail": e.detail}))
        sys.exit(1)
    except Exception as e:
        print(json.dumps({"ok": False, "error": "other", "detail": f"{type(e).__name__}: {e}"}))
        sys.exit(1)
