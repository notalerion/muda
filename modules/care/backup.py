#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Backups with restic (BSD licence, package restic): where, when, what, and getting files back.

  backup.py status             { ok, tool, share, wishes, where, last, test, disks, folders, late, doubt, waits }
  backup.py setup              JSON on stdin { target, password, secret }: looks, connects, creates if there is nothing: { ok, existing }
  backup.py set KEY VALUE      on | every (hour, day, week) | keep (month, year, years, all)
  backup.py skip KIND on|off   games, machines, code, downloads
  backup.py folder add|remove PATH
  backup.py whole on|off       the whole home folder, or Documents, Pictures and so on one by one
  backup.py pattern add|remove TEXT
  backup.py mine FOLDER...     its files went away on purpose: old copies are thinned again
  backup.py told               the question about it was shown
  backup.py run | stop         a line of progress goes to RUNTIME/backup.json, the result to STATE/backup.json
  backup.py list               { ok, copies: [{ id, time, files, size, added }] }, newest first
  backup.py versions PATH      { ok, path, folder, now, versions: [{ copy, time, size }] }
  backup.py browse COPY PATH   { ok, path, entries: [{ name, folder, size, time }] }
  backup.py restore COPY PATH here|beside|look    { ok, path }: nothing that is there is overwritten
  backup.py test               reads back a part of the data and one whole file
  backup.py forget             forgets place and password; the copies stay where they are

target: { kind: "disk", uuid, name } | { kind: "folder", path } | { kind: "server", user, host, port, path } | { kind: "share", user, host, share, path }
Passwords come on stdin and go to restic in its environment, never as an argument. They lie in the keyring, or, where none answers,
in a file that only the user can read. A run never creates a backup: a disk that is not there is "away", and an empty
mount folder is not filled by mistake.
STATE/folders.json { counts: { FOLDER: files }, doubt: [{ folder, was, now }], told, emptied: [FOLDER] }: a folder that lost nearly all of
its files is in doubt, and while one is, no old copy is thinned.
"""

import contextlib
import hashlib
import json
import os
import random
import re
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import time
from datetime import datetime
from pathlib import Path

from clean import storage
from metered import metered
from common import HOME, RUNTIME, STATE, XDG, Problem, hooks, lock, read, tell, wish, wishes, write

TAG = "muda"
LAST, TEST, PROGRESS = STATE / "backup.json", STATE / "test.json", RUNTIME / "backup.json"
LOOKS = storage.CACHE / "muda" / "care" / "look"
KNOWN = hooks.Kept(STATE / "folders.json", private=True)
SMALL = 200
SECRETS = hooks.Kept(STATE / "secrets", private=True)
HOST = re.sub(r"[^\w.-]", "-", socket.gethostname()) or "computer"
MACHINE = Path("/etc/machine-id")
NETWORK = ("nfs", "nfs4", "cifs", "smb3", "9p", "fuse.sshfs", "fuse.rclone", "fuse.davfs", "davfs", "fuse.gvfsd-fuse", "fuse.kio-fuse")
LOOK_AGAIN = 30
WAIT = {"hour": 3600, "day": 86400, "week": 7 * 86400}
KEEP = {"month": ("--keep-hourly", "24", "--keep-daily", "30"),
        "year": ("--keep-hourly", "24", "--keep-daily", "30", "--keep-monthly", "12"),
        "years": ("--keep-hourly", "24", "--keep-daily", "30", "--keep-monthly", "12", "--keep-yearly", "3"),
        "all": ()}
# Made again by programs, or never of use on another computer
ALWAYS = [f"{HOME}/.cache", f"{XDG['DATA']}/Trash", f"{HOME}/.var/app/*/cache", f"{XDG['DATA']}/baloo", f"{XDG['STATE']}/muda/care", f"{XDG['STATE']}/muda/battery-use.json", f"{XDG['STATE']}/muda/good/battery-use.json", f"{XDG['STATE']}/muda/data-use.json", f"{XDG['STATE']}/muda/good/data-use.json", f"{XDG['DATA']}/muda/releases",
          f"{XDG['DATA']}/muda/src", "*.part", "*.crdownload", ".~lock.*#"]
SKIP = {"games": [f"{XDG['DATA']}/Steam", f"{HOME}/.steam", f"{HOME}/Games", f"{XDG['DATA']}/lutris", f"{HOME}/.var/app/com.valvesoftware.Steam"],
        "machines": ["*.qcow2", "*.vdi", "*.vmdk", "*.iso", f"{XDG['DATA']}/libvirt/images", f"{XDG['DATA']}/containers", f"{HOME}/VirtualBox VMs"],
        "code": ["node_modules", "__pycache__", ".venv", ".gradle", ".cargo/registry", ".rustup/toolchains", ".npm/_cacache"],
        "downloads": []}


def own_tags():
    """Computers may share name, place and password, and accounts a computer: each thins only its own copies."""
    if not MACHINE.is_file():
        return TAG
    return f"{TAG},from-{hashlib.sha256(f'muda-backup {MACHINE.read_text().strip()} {os.getuid()}'.encode()).hexdigest()[:12]}"


# --- Passwords ---

def keep_secret(name, word):
    if shutil.which("secret-tool"):
        with contextlib.suppress(OSError, subprocess.TimeoutExpired):
            done = subprocess.run(["secret-tool", "store", "--label", f"Muda backup ({name})", "service", "muda-care", "name", name], input=word, text=True, capture_output=True, timeout=60)
            if done.returncode == 0 and secret(name) == word:
                SECRETS.write({k: v for k, v in SECRETS.read().items() if k != name})
                return
    SECRETS.write({**SECRETS.read(), name: word})


def secret(name):
    # The file first: it only has what the keyring did not take
    if word := SECRETS.read().get(name):
        return word
    if shutil.which("secret-tool"):
        with contextlib.suppress(OSError, subprocess.TimeoutExpired):
            return subprocess.run(["secret-tool", "lookup", "service", "muda-care", "name", name], capture_output=True, text=True, timeout=60).stdout.rstrip("\n")
    return ""


def drop_secrets():
    SECRETS.forget()
    if shutil.which("secret-tool"):
        with contextlib.suppress(OSError, subprocess.TimeoutExpired):
            subprocess.run(["secret-tool", "clear", "service", "muda-care"], capture_output=True, timeout=30)


# --- Where ---

def partitions():
    done = subprocess.run(["lsblk", "-JbpO"], capture_output=True, text=True)
    todo = [(d, d) for d in json.loads(done.stdout or "{}").get("blockdevices", [])]
    while todo:
        part, disk = todo.pop(0)
        todo += [(c, disk) for c in part.get("children", [])]
        yield part, disk


def disks():
    """Volumes a backup can go to: not those of the running system."""
    found = []
    for p, disk in partitions():
        mounts = [m for m in p.get("mountpoints") or [] if m]
        if not p.get("uuid") or p.get("ro") or p.get("fstype") not in ("ext4", "btrfs", "xfs", "f2fs", "exfat", "vfat", "ntfs", "ext3", "bcachefs"):
            continue
        if any(m in ("/", "/home", "/boot", "/efi", "/boot/efi", "/var", "/usr") for m in mounts) or int(p["size"]) < 4 << 30:
            continue
        found.append({"uuid": p["uuid"], "name": p.get("label") or (disk.get("model") or "").strip() or p["name"], "size": int(p["size"]), "free": int(p.get("fsavail") or 0),
                      "mount": mounts[0] if mounts else "", "removable": bool(disk.get("hotplug") or disk.get("rm") or disk.get("tran") == "usb"), "device": p["name"]})
    return sorted(found, key=lambda d: (not d["removable"], -d["size"]))


def mounted(uuid):
    disk = next((d for d in disks() if d["uuid"] == uuid), None)
    if not disk:
        raise Problem("away")
    if not disk["mount"]:
        done = subprocess.run(["udisksctl", "mount", "--no-user-interaction", "-b", disk["device"]], capture_output=True, text=True, timeout=60)
        disk = next((d for d in disks() if d["uuid"] == uuid), disk)
        if not disk["mount"]:
            raise Problem(done.stderr.strip() or "away")
    return Path(disk["mount"])


def address(target, new=False, share=None):
    """What restic calls the place, and what it needs for it."""
    kind = target.get("kind")
    if kind in ("disk", "folder"):
        place = mounted(target["uuid"]) / "Muda Backup" / target.get("host", HOST) if kind == "disk" else Path(target["path"])
        if new:
            try:
                place.mkdir(parents=True, exist_ok=True)
                with tempfile.TemporaryFile(dir=place):
                    pass
            except OSError as error:
                raise Problem("write") from error
        elif not (place / "config").exists():
            raise Problem("away")
        return str(place), [], {}
    if kind == "server":
        who = f"{target['user']}@" if target.get("user") else ""
        port = f":{int(target['port'])}" if target.get("port") else ""
        path = target.get("path") or f"muda-backup/{HOST}"
        # A path that starts with / is from the root of the server, else from the user's folder
        return f"sftp://{who}{target['host']}{port}/{path}", ["-o", "sftp.args=-o BatchMode=yes -o ConnectTimeout=15 -o StrictHostKeyChecking=accept-new"], {}
    if kind == "share":
        if not shutil.which("rclone"):
            raise Problem("rclone")
        share = secret("share") if share is None else share
        hidden = subprocess.run(["rclone", "obscure", "-"], input=share, capture_output=True, text=True).stdout.strip() if share else ""
        path = "/".join(p.strip("/") for p in (target["share"], target.get("path") or f"Muda Backup/{HOST}"))
        return f"rclone::smb:{path}", [], {"RCLONE_SMB_HOST": target["host"], "RCLONE_SMB_USER": target.get("user") or "guest", "RCLONE_SMB_PASS": hidden}
    raise Problem("none")


def checked(target):
    """Only what we know, and nothing that could be an option of another program."""
    kind = target.get("kind")
    word = {"host": r"[A-Za-z0-9][A-Za-z0-9.:-]*", "user": r"[A-Za-z0-9_][A-Za-z0-9_.@ -]*", "uuid": r"[A-Za-z0-9-]+", "port": r"\d{1,5}"}
    fields = {"disk": ("uuid", "name", "host"), "folder": ("path",), "server": ("user", "host", "port", "path"), "share": ("user", "host", "share", "path")}.get(kind)
    if not fields:
        raise Problem("none")
    got = {"kind": kind, **{f: str(target.get(f) or "").strip() for f in fields}}
    for name, rule in word.items():
        if got.get(name) and not re.fullmatch(rule, got[name]):
            raise Problem("address")
    if any(re.search(r"[\x00-\x1f]", v) for v in got.values()) or not got.get({"disk": "uuid", "folder": "path"}.get(kind, "host")) or kind == "share" and not got["share"]:
        raise Problem("address")
    if kind == "folder" and not os.path.isabs(got["path"]):
        raise Problem("address")
    if kind == "disk":
        got["host"] = HOST
    return got


# --- restic ---

class Restic:
    def __init__(self, target=None, new=False, word=None, share=None):
        if not shutil.which("restic"):
            raise Problem("restic")
        target = target or wishes()["backup"]["target"]
        if not target:
            raise Problem("none")
        place, self.options, more = address(target, new, share)
        word = word if word is not None else secret("backup")
        if not word:
            raise Problem("secret")
        self.env = {**os.environ, **more, "RESTIC_REPOSITORY": place, "RESTIC_PASSWORD": word, "RESTIC_PROGRESS_FPS": "1", "LC_ALL": "C.UTF-8", "LANGUAGE": ""}

    def lines(self, *args, fine=(0,)):
        """What it says, as it comes. It never goes on without us: whoever stops listening ends it."""
        with tempfile.TemporaryFile() as bad:
            proc = subprocess.Popen(["nice", "-n", "15", "restic", "--retry-lock", "5m", *self.options, *args], env=self.env, stdout=subprocess.PIPE, stderr=bad, stdin=subprocess.DEVNULL)
            try:
                yield from proc.stdout
                self.status = proc.wait()
            finally:
                if proc.poll() is None:
                    proc.send_signal(signal.SIGINT)
                    try:
                        proc.wait(timeout=10)
                    except subprocess.TimeoutExpired:
                        proc.kill()
                        proc.wait()
            bad.seek(0)
            self.complaints = bad.read().decode(errors="replace")
        if self.status not in fine:
            raise Problem(reason(self.status, self.complaints))

    def objects(self, *args, fine=(0,)):
        for line in self.lines(*args, fine=fine):
            with contextlib.suppress(ValueError):
                yield json.loads(line)

    def body(self, *args):
        return b"".join(self.lines(*args))

    def run(self, *args):
        return self.body(*args).decode(errors="surrogateescape")


def reason(status, text):
    """restic 0.17 and newer say what it is by number."""
    if status in (10, 11, 12):
        return {10: "gone", 11: "locked", 12: "password"}[status]
    last = text.strip().split("\n")
    with contextlib.suppress(ValueError, AttributeError):
        last = [json.loads(last[-1]).get("message", "")]
    text = " ".join(last)
    for words, word in (("Permission denied (", "ssh"), ("Host key verification failed", "hostkey"), ("Connection refused", "reach"), ("Could not resolve", "reach"),
                        ("timed out", "reach"), ("No route to host", "reach"), ("no such host", "reach"), ("no space left", "full"), ("wrong password", "password")):
        if words.lower() in text.lower():
            return word
    return text.removeprefix("Fatal: ")[:300] or "failed"


def holds_copies(tool):
    try:
        tool.run("cat", "config", "--json")
        return True
    except Problem as error:
        if str(error) != "gone":
            raise
        return False


@contextlib.contextmanager
def without_a_run():
    """A run that still goes would write its result for the place of before."""
    stop()
    with lock("backup", True):
        yield


def setup():
    ask = json.loads(sys.stdin.read())
    target, word = checked(ask["target"]), str(ask.get("password") or "")
    if len(word) < 8 or "\n" in word:
        raise Problem("short")
    if target["kind"] == "folder" and not os.path.isdir(target["path"]):
        raise Problem("nofolder")
    share = str(ask.get("secret") or "")
    tool = Restic(target, True, word, share)
    existing = holds_copies(tool)
    # Something that is no backup lies there: a folder of its own inside
    if not existing and target["kind"] == "folder" and any(Path(target["path"]).iterdir()):
        target["path"] = str(Path(target["path"]) / "Muda Backup" / HOST)
        tool = Restic(target, True, word, share)
        existing = holds_copies(tool)
    if not existing:
        tool.run("init", "--json")
    with without_a_run():
        if target["kind"] == "share":
            keep_secret("share", share)
        keep_secret("backup", word)
        TEST.unlink(missing_ok=True)
        LAST.unlink(missing_ok=True)
        KNOWN.forget()
        wish("backup", target=target, on=True)
    return {"ok": True, "existing": existing}


# --- A run ---

def outs():
    plan = wishes()["backup"]
    found = [*ALWAYS, *plan["patterns"]]
    for kind in plan["skip"]:
        found += SKIP.get(kind, [])
    if "downloads" in plan["skip"]:
        folder = hooks.user_folder("DOWNLOAD", "Downloads")
        if folder:
            found.append(str(folder))
    target = plan["target"] or {}
    if target.get("kind") == "folder":
        found.append(target["path"])
    return found


def is_within(path, folder):
    return path == folder or path.startswith(folder.rstrip("/") + "/")


def points(table, field):
    """The mount points of a table of the kernel or of fstab, where a space is written \\040."""
    try:
        lines = Path(table).read_text(errors="surrogateescape").splitlines()
    except OSError:
        return set()
    found = (line.split() for line in lines if not line.lstrip().startswith("#"))
    return {os.path.normpath(re.sub(r"\\([0-7]{3})", lambda m: chr(int(m[1], 8)), words[field])) for words in found if len(words) > field and words[field].startswith("/")}


def is_empty(folder):
    try:
        with os.scandir(folder) as inside:
            return next(inside, None) is None
    except OSError:
        return True


def without_disk(folder, planned, mounted_now):
    """An empty folder where a disk of fstab belongs that is not there."""
    real = os.path.realpath(folder)
    return any(is_within(real, p) for p in planned - mounted_now) and is_empty(folder)


def before_counts(tool, folders):
    """How many files of these the last copy of this computer has."""
    own = ("--tag", own_tags(), "--host", HOST)
    counts = dict.fromkeys(folders, 0)
    if folders and json.loads(tool.run("snapshots", "--json", "--latest", "1", *own) or "[]"):
        for node in tool.objects("ls", "--json", "--recursive", "latest", *own, *folders):
            if node.get("type") == "file":
                count(counts, node["path"])
    return counts


def count(counts, path):
    for folder in counts:
        if is_within(path, folder):
            counts[folder] += 1


def judged(known, counts, chosen):
    """What is known after a copy. A folder in doubt keeps the number of before until somebody answers or half of it is back;
    one that was not looked at stays in doubt as long as it is chosen."""
    before = known.get("counts", {})
    doubted = {d["folder"] for d in known.get("doubt", [])}
    doubt = [d for d in known.get("doubt", []) if d["folder"] not in counts and any(is_within(d["folder"], f) for f in chosen)]
    for folder, now in counts.items():
        was = before.get(folder, 0)
        gone = now * 2 < was if folder in doubted else now * 10 < was
        if gone and not (was <= SMALL and folder in known.get("emptied", [])):
            doubt.append({"folder": folder, "was": was, "now": now})
    names = {d["folder"] for d in doubt}
    return {**known, "counts": {**before, **{f: n for f, n in counts.items() if f not in names}}, "doubt": doubt, "told": bool(known.get("told")) and names <= doubted}


def mine(*folders):
    with lock("folders", True):
        known = KNOWN.read()
        answered = [d for d in known.get("doubt", []) if d["folder"] in folders]
        small = {d["folder"] for d in answered if d["was"] <= SMALL}
        KNOWN.write({**known, "counts": {**known.get("counts", {}), **{d["folder"]: d["now"] for d in answered}}, "doubt": [d for d in known.get("doubt", []) if d not in answered],
                     "emptied": sorted({*known.get("emptied", []), *small})})
    return {"ok": True}


def told():
    with lock("folders", True):
        KNOWN.write({**KNOWN.read(), "told": True})
    return {"ok": True}


def over_a_network(target):
    if target["kind"] != "folder":
        return target["kind"] in ("server", "share")
    kinds = hooks.asked(["findmnt", "-n", "-o", "FSTYPE", "-T", target["path"]], 5)[1].split()
    return not kinds or not set(NETWORK).isdisjoint(kinds)


def waits():
    """Nothing large by itself over a connection that counts what it loads."""
    plan = wishes()["backup"]
    return bool(plan["on"] and plan["target"]) and metered() and over_a_network(plan["target"])


def run(alone=False):
    plan = wishes()["backup"]
    with lock("backup") as mine:
        if not mine:
            raise Problem("busy")
        began = time.time()

        def end(*_):
            signal.signal(signal.SIGTERM, signal.SIG_IGN)
            raise Problem("stopped")

        def tell_progress(**how_far):
            write(PROGRESS, {"running": True, "pid": os.getpid(), "started": began, **how_far})

        prev_sigterm = signal.signal(signal.SIGTERM, end)
        before = read(LAST, {})
        try:
            tell_progress(part=0)
            planned, mounted_now = points("/etc/fstab", 1), points("/proc/self/mountinfo", 4)
            folders = [f for f in plan["folders"] if os.path.isdir(f) and not without_disk(f, planned, mounted_now)]
            if not folders:
                raise Problem("folders")
            missing = [f for f in plan["folders"] if f not in folders and f in before.get("folders", [])]
            tool = Restic()
            # Only locks that nobody holds any more
            tool.run("unlock")
            own = {path for kind, path in storage.user_folders().items() if kind not in plan["skip"]}
            inside = {p for p in planned | own if any(is_within(p, f) for f in folders)}
            asked = {d["folder"] for d in KNOWN.read().get("doubt", []) if any(is_within(d["folder"], f) for f in folders)}
            counts = dict.fromkeys([*folders, *sorted((inside | asked) - {*folders})], 0)
            with lock("folders", True):
                known = KNOWN.read()
                fresh = [f for f in counts if f not in known.get("counts", {})]
                if fresh:
                    KNOWN.write({**known, "counts": {**known.get("counts", {}), **before_counts(tool, fresh)}})
            total = {}
            with tempfile.NamedTemporaryFile("w", suffix=".txt") as leave:
                leave.write("\n".join(outs()))
                leave.flush()
                # 3: a copy was made, some files could not be read
                with contextlib.closing(tool.objects("backup", "--json", "--verbose=2", "--tag", own_tags(), "--host", HOST, "--exclude-caches", "--exclude-file", leave.name, "--", *folders, fine=(0, 3))) as news:
                    looked = time.monotonic()
                    for said in news:
                        if alone and time.monotonic() - looked > LOOK_AGAIN:
                            looked = time.monotonic()
                            if waits():
                                raise Problem("metered")
                        if said.get("message_type") == "status":
                            tell_progress(part=said.get("percent_done", 0), left=said.get("seconds_remaining", 0), files=said.get("files_done", 0), size=said.get("bytes_done", 0))
                        elif said.get("message_type") == "verbose_status" and said["item"] and not said["item"].endswith("/"):
                            count(counts, said["item"])
                        elif said.get("message_type") == "summary":
                            total = said
            with lock("folders", True):
                KNOWN.write(judged(KNOWN.read(), counts, plan["folders"]))
                doubt = KNOWN.read()["doubt"]
            skipped = len(re.findall(r'"message_type":"error"', tool.complaints)) if tool.status == 3 else 0
            write(LAST, {"time": time.time(), "tried": time.time(), "first": before.get("first", began), "error": "", "files": total.get("total_files_processed", 0),
                         "size": total.get("total_bytes_processed", 0), "added": total.get("data_added_packed", 0), "skipped": skipped, "pruned": before.get("pruned", began),
                         "folders": [*folders, *missing], "missing": missing})
            if not missing and not doubt:
                tidy(tool, plan)
            elif missing and missing != before.get("missing"):
                tell("A folder is missing in the backup", f"{', '.join(missing)}: it is not there. Its older copies are kept.", "dialog-warning")
        except Problem as error:
            stopped = str(error) in ("stopped", "metered")
            write(LAST, {**before, "since": before.get("since", began), "tried": time.time(), "error": before.get("error", "") if stopped else str(error)})
            raise
        finally:
            signal.signal(signal.SIGTERM, prev_sigterm)
            PROGRESS.unlink(missing_ok=True)
    return {"ok": True}


def tidy(tool, plan):
    """Old copies go after each run, their data once a week: that part is slow."""
    keep = KEEP.get(plan["keep"], ())
    if not keep:
        return
    last = read(LAST, {})
    heavy = time.time() - last.get("pruned", 0) > 7 * 86400
    try:
        tool.run("forget", "--tag", own_tags(), "--host", HOST, "--group-by", "host,tags", *keep, *(["--prune"] if heavy else []))
        if heavy:
            write(LAST, {**last, "pruned": time.time()})
    except Problem as error:
        # The copy itself is there; the next run tries again
        write(LAST, {**last, "tidy": str(error)})


def stop():
    pid = read(PROGRESS, {}).get("pid", 0)
    with contextlib.suppress(OSError):
        if pid and re.search(rb"(backup|care)\.py", Path(f"/proc/{pid}/cmdline").read_bytes()):
            os.kill(pid, signal.SIGTERM)
    return {"ok": True}


def on_battery():
    supplies = []
    for folder in Path("/sys/class/power_supply").glob("*"):
        with contextlib.suppress(OSError):
            if (folder / "type").read_text().strip() == "Battery" and not ((folder / "scope").exists() and (folder / "scope").read_text().strip() == "Device"):
                supplies.append((folder / "status").read_text().strip())
    return "Discharging" in supplies


def due():
    forget_looks()
    plan = wishes()["backup"]
    if not plan["on"] or not plan["target"] or waits():
        return
    last = read(LAST, {})
    # A few minutes early is right: the clock itself is not exact
    if time.time() - last.get("time", 0) > WAIT.get(plan["every"], 86400) - 900 and not on_battery():
        try:
            run(alone=True)
        except Problem as error:
            if str(error) in ("busy", "stopped", "metered"):
                return
            complain(str(error))
            return
    if time.time() - read(TEST, {}).get("time", last.get("first", 0)) > 30 * 86400 and read(LAST, {}).get("time") and not on_battery():
        with contextlib.suppress(Problem):
            if not test()["good"]:
                tell("The backup could not be read back", "Open Settings, Backup, to see what is wrong.", "dialog-warning")


def complain(word):
    """Once for each week without a copy; a place that is away for a day is nothing to tell."""
    last = read(LAST, {})
    if time.time() - max(last.get("time", 0), last.get("told", 0)) > 7 * 86400 and (last.get("time") or word not in ("away", "reach")):
        write(LAST, {**last, "told": time.time()})
        tell("No backup for a while", "The backup place is not there." if word in ("away", "reach") else "The last backup did not work. Settings, Backup, says why.", "dialog-warning")


# --- Getting files back ---

def stamp(text):
    return datetime.fromisoformat(re.sub(r"(\.\d{6})\d*", r"\1", text).replace("Z", "+00:00")).timestamp()


def copies(tool):
    found = json.loads(tool.run("snapshots", "--json", "--tag", TAG) or "[]") or []
    return sorted(({"id": s["short_id"], "time": stamp(s["time"]), "host": s.get("hostname", ""), "folders": s["paths"], "files": s.get("summary", {}).get("total_files_processed", 0),
                    "size": s.get("summary", {}).get("total_bytes_processed", 0), "added": s.get("summary", {}).get("data_added_packed", 0)} for s in found), key=lambda s: -s["time"])


def plain(path):
    """A name with * or [ is a name, not a pattern."""
    return re.sub(r"([\\*?\[\]])", r"\\\1", path)


def versions(path):
    path = os.path.abspath(os.path.expanduser(path))
    here = os.lstat(path) if os.path.lexists(path) else None
    tool = Restic()
    known = {s["id"]: s for s in copies(tool)}
    folder = bool(here and os.path.isdir(path) and not os.path.islink(path))
    found = []
    if folder:
        inside = [s for s in known.values() if any(path == f or path.startswith(f.rstrip("/") + "/") for f in s["folders"])]
        found = [{"copy": s["id"], "time": s["time"], "size": -1} for s in inside]
    else:
        for hit in json.loads(tool.run("find", "--json", "--tag", TAG, plain(path)) or "[]") or []:
            for m in hit["matches"]:
                if m["path"] == path and hit["snapshot"][:8] in known:
                    folder |= m["type"] == "dir"
                    found.append({"copy": hit["snapshot"][:8], "time": stamp(m["mtime"]) if m["type"] != "dir" else known[hit["snapshot"][:8]]["time"], "size": m.get("size", -1)})
        # The same version in many copies is one version, from the newest of them
        single = {}
        for v in sorted(found, key=lambda v: -known[v["copy"]]["time"]):
            single.setdefault((v["time"], v["size"]), v)
        found = sorted(single.values(), key=lambda v: -v["time"])
    now = {"time": here.st_mtime, "size": -1 if folder else here.st_size} if here else None
    for v in found:
        v["same"] = bool(now and not folder and abs(v["time"] - now["time"]) < 1 and v["size"] == now["size"])
    return {"ok": True, "path": path, "folder": folder, "now": now, "versions": found}


def browse(copy, path):
    path = os.path.abspath(path)
    entries = []
    for node in Restic().objects("ls", "--json", copy_id(copy), path):
        if node.get("struct_type") == "node" and node["path"] != path and os.path.dirname(node["path"]) == path:
            entries.append({"name": node["name"], "path": node["path"], "folder": node["type"] == "dir", "size": node.get("size", -1), "time": stamp(node["mtime"])})
    return {"ok": True, "copy": copy, "path": path, "entries": sorted(entries, key=lambda e: (not e["folder"], e["name"].lower()))}


def copy_id(text):
    if not re.fullmatch(r"[0-9a-f]{8,64}|latest", text):
        raise Problem("value")
    return text


def set_aside(old, path, words):
    """Renames to a free name, never over another: "Letter (from 2026-12-29 18.40).odt"."""
    folder = os.path.isdir(old) and not os.path.islink(old)
    end = "" if folder else hooks.ending(path.name)
    return hooks.first_free(path.with_name(f"{path.name.removesuffix(end)} ({words}){end}"), lambda free: hooks.move(old, free), folder=folder)


def forget_looks():
    for old in (storage.CACHE / "muda").glob("*/look/.muda-*"):
        with contextlib.suppress(OSError):
            if old.stat().st_mtime < time.time() - 86400:
                shutil.rmtree(old, ignore_errors=True)


def restore(copy, path, how):
    path = os.path.abspath(path)
    name, parent = os.path.basename(path), os.path.dirname(path)
    if not name or how not in ("here", "beside", "look"):
        raise Problem("value")
    tool = Restic()
    when = next((c["time"] for c in copies(tool) if c["id"] == copy_id(copy)[:8]), time.time())
    if how == "look":
        forget_looks()
    base = LOOKS if how == "look" else Path(parent)
    base.mkdir(parents=True, exist_ok=True)
    # On the same disk, so that the last step is only a new name
    folder = Path(tempfile.mkdtemp(prefix=".muda-restore-", dir=base))
    shown = False
    try:
        tool.run("restore", f"{copy}:{parent}", "--include", f"/{plain(name)}", "--target", str(folder))
        got = folder / name
        if not os.path.lexists(got):
            raise Problem("notthere")
        day = datetime.fromtimestamp(when).strftime("%Y-%m-%d %H.%M")
        if how == "look":
            if got.is_file() and not got.is_symlink():
                got.chmod(0o400)
            shown = True
            return {"ok": True, "path": str(got)}
        goal = Path(path)
        if how == "beside":
            return {"ok": True, "path": str(set_aside(got, goal, f"from {day}"))}
        present = set_aside(goal, goal, f"before {datetime.now().strftime('%Y-%m-%d %H.%M')}") if os.path.lexists(goal) else None
        try:
            hooks.move(got, goal)
        except OSError:
            if present:
                hooks.move(present, goal)
            raise
        return {"ok": True, "path": str(goal)}
    except OSError as error:
        raise Problem("write") from error
    finally:
        if not shown:
            shutil.rmtree(folder, ignore_errors=True)


def test():
    tool = Restic()
    with lock("backup") as mine:
        if not mine:
            raise Problem("busy")
        said = {"time": time.time(), "good": False, "file": "", "error": ""}
        try:
            tool.run("check", "--read-data-subset=2%")
            own = json.loads(tool.run("snapshots", "--json", "--tag", own_tags(), "--host", HOST) or "[]")
            newest = ("latest", "--tag", own_tags() if own else TAG, "--host", HOST)
            # One of many, each with the same chance, without a list of all of them
            pick, seen = None, 0
            for node in tool.objects("ls", "--json", "--recursive", *newest):
                if node.get("type") == "file" and 0 < node.get("size", 0) < 50 << 20:
                    seen += 1
                    if random.randrange(seen) == 0:
                        pick = node
            if pick:
                said["file"] = pick["path"]
                try:
                    body = tool.body("dump", *newest, "--", pick["path"])
                except Problem:
                    body = b""
                if len(body) != pick["size"]:
                    raise Problem("unreadable")
                with contextlib.suppress(OSError):
                    info = os.stat(pick["path"])
                    if info.st_size == pick["size"] and abs(info.st_mtime - stamp(pick["mtime"])) < 0.001:
                        if hashlib.sha256(Path(pick["path"]).read_bytes()).digest() != hashlib.sha256(body).digest():
                            raise Problem("different")
            said["good"] = True
        except Problem as error:
            said["error"] = str(error)
            if said["error"] in ("reach", "away", "locked"):
                raise
        write(TEST, said)
    return {"ok": True, **said}


# --- Wishes ---

def change(key, value):
    allowed = {"on": ("on", "off"), "every": tuple(WAIT), "keep": tuple(KEEP)}
    if value not in allowed.get(key, ()):
        raise Problem("value")
    wish("backup", **{key: value == "on" if key == "on" else value})
    return {"ok": True}


def skip(kind, how):
    if kind not in SKIP:
        raise Problem("value")
    now = [k for k in wishes()["backup"]["skip"] if k != kind]
    wish("backup", skip=[*now, kind] if how == "on" else now)
    return {"ok": True}


def entry(key, how, text):
    if key == "folders":
        text = os.path.abspath(os.path.expanduser(text))
        if how == "add" and not os.path.isdir(text):
            raise Problem("nofolder")
    text = text.strip()
    if not text or "\n" in text:
        raise Problem("value")
    now = [t for t in wishes()["backup"][key] if t != text]
    if key == "folders" and how == "add":
        # The home folder holds the others already
        now = [t for t in now if not t.startswith(text.rstrip("/") + "/")]
        if any(text.startswith(t.rstrip("/") + "/") for t in now):
            return {"ok": True}
    wish("backup", **{key: [*now, text] if how == "add" else now})
    return {"ok": True}


def whole(how):
    now = [f for f in wishes()["backup"]["folders"] if not f.startswith(f"{HOME}/") and f != str(HOME)]
    wish("backup", folders=[str(HOME), *now] if how == "on" else [*storage.user_folders().values(), *now])
    return {"ok": True}


def forget():
    with without_a_run():
        drop_secrets()
        for file in (LAST, TEST):
            file.unlink(missing_ok=True)
        KNOWN.forget()
        wish("backup", target=None, on=False)
    return {"ok": True}


def status():
    RUNTIME.mkdir(parents=True, exist_ok=True)
    plan, last = wishes()["backup"], read(LAST, {})
    now = read(PROGRESS, {})
    if now and not os.path.exists(f"/proc/{now.get('pid', 0)}"):  # it was killed
        PROGRESS.unlink(missing_ok=True)
    waited = time.time() - (last.get("time") or last.get("since") or last.get("tried") or time.time())
    late = bool(plan["on"] and plan["target"] and waited > max(7 * 86400, 2 * WAIT.get(plan["every"], 86400)))
    return {"ok": True, "tool": shutil.which("restic") is not None, "share": shutil.which("rclone") is not None, "wishes": plan, "last": last, "test": read(TEST, {}), "late": late, "waits": waits(),
            "doubt": [d for d in KNOWN.read().get("doubt", []) if any(is_within(d["folder"], f) for f in plan["folders"])],
            "home": str(HOME), "folders": storage.user_folders(), "keyring": not SECRETS.read(), "disks": disks() if shutil.which("lsblk") else []}


COMMANDS = {"status": status, "setup": setup, "set": change, "skip": skip, "folder": lambda how, path: entry("folders", how, path), "whole": whole, "pattern": lambda how, text: entry("patterns", how, text),
            "mine": mine, "told": told, "run": run, "stop": stop, "list": lambda: {"ok": True, "copies": copies(Restic())}, "versions": versions, "browse": browse, "restore": restore, "test": test, "forget": forget}

if __name__ == "__main__":
    os.umask(0o077)
    try:
        answer = COMMANDS[sys.argv[1]](*sys.argv[2:])
    except (Problem, OSError, ValueError, KeyError, TypeError, IndexError, subprocess.SubprocessError) as problem:
        answer = {"ok": False, "error": str(problem)}
    print(json.dumps(answer))
