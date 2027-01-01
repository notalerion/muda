#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Accounts of this computer, through AccountsService (org.freedesktop.Accounts) and passwd.

  accounts.py list                    { ok, state, me, users, camera, login, fingers, keys }
                                      state: "on" or "missing" (no AccountsService)
                                      users: [{ uid, name, fullName, email, picture, admin, locked, here }]
                                      login: { can, on, why, disk }, automatic sign-in; disk: the system disk asks
                                      for a password at the start
                                      fingers: null without a reader, else the enrolled ones
                                      keys: null when none is plugged in or taught, else { taught: [{ id, name }],
                                      plugged, number: the one plugged in has a number of its own, why }
  accounts.py name UID TEXT           full name
  accounts.py email UID TEXT
  accounts.py picture FILE            the user's own; "" takes it away
  accounts.py type UID NAME admin|standard
  accounts.py remove UID NAME keep|delete  the files of the account; NAME: whom the person was shown, a number is given again
  accounts.py login on|off            sign in without asking after the start
  accounts.py finger add|remove NAME  add prints { stage } for each touch
  accounts.py key add                 reads {"name", "number", "plug"} from stdin; prints { touch } when the key waits for the finger
  accounts.py key remove ID           a security key of the user (modules/accounts/system/key-root)
  accounts.py photo PROGRAM           runs the camera program; { ok, file }: the photo taken with it
  accounts.py password                reads {"old", "new", "disk"} from stdin: the user's own, through passwd; disk: that of
                                      the locked disks too (modules/accounts/system/disk-password)
  accounts.py wallet                  { ok, locked }: did the sign-in leave the saved passwords locked
  accounts.py add                     reads {"name", "fullName", "password", "admin"} from stdin
  accounts.py guest on|off            the account that forgets everything (modules/accounts/system/accounts-root)

Passwords come by stdin and leave by a terminal of our own or by D-Bus: never on a command line,
in a file or in an answer. polkit asks for whatever needs the administrator.
"""

import ctypes
import hashlib
import json
import os
import pathlib
import pty
import pwd
import re
import select
import shutil
import signal
import subprocess
import sys
import termios
import time

BUS = "org.freedesktop.Accounts"
ROOT = "/org/freedesktop/Accounts"
NAME = re.compile(r"[a-z_][a-z0-9_-]{0,30}")
FINGER = re.compile(r"(left|right)-(thumb|(index|middle|ring|little)-finger)")
CAMERAS = ["snapshot", "cheese", "kamoso", "guvcview", "webcamoid"]
# Read after those of KDE and before /etc/sddm.conf
SDDM = "/etc/sddm.conf.d/zz-muda-autologin.conf"
PASSWD = "/usr/bin/passwd"
WAIT = 180  # somebody types a password into polkit
POLICY = pathlib.Path("/etc/muda/accounts.json")
OF_ROOT = pathlib.Path("/usr/lib/muda/current/modules/accounts/system")
ROOT_PART, DISK_PART, KEY_PART = OF_ROOT / "accounts-root", OF_ROOT / "disk-password", OF_ROOT / "key-root"
KEYS = pathlib.Path("/etc/muda/security-keys")
KEY_PART_READY = False
NO_COPY = "The part for the administrator is not on this computer yet. Once, in a terminal: muda root-copy"
# They change the sign-in: False until read by somebody else and used in a virtual machine; ADD_READY is for its `add` and `login`
ROOT_PART_READY = False
ADD_READY = False


def plain(text, limit=200):
    if len(text) > limit or any(ord(c) < 32 or ord(c) == 127 for c in text):
        raise OSError("This text cannot be used")
    return text


def run(*argv, seconds=20, **more):
    try:
        return subprocess.run(argv, capture_output=True, text=True, timeout=seconds,
                              env={**os.environ, "LC_ALL": "C"},
                              **({"stdin": subprocess.DEVNULL} | more if "input" not in more else more))
    except subprocess.TimeoutExpired:
        raise OSError("No answer")
    except FileNotFoundError:
        raise OSError(f"{argv[0]} is missing")


def reason(text):
    if re.search(r"not authorized|NotAuthorized|PermissionDenied|dismissed|AccessDenied|Interactive", text, re.I):
        return "The administrator did not allow it"
    if re.search(r"ServiceUnknown|not provided|not found|No such file|Failed to connect", text, re.I):
        return "The accounts service is missing: accountsservice"
    return text.strip().split("\n")[-1].removeprefix("Call failed: ") or "That did not work"


def bus(*args, seconds=WAIT):
    done = run("busctl", "--system", "--json=short", f"--timeout={seconds}", "--", *args, seconds=seconds + 5)
    if done.returncode:
        raise OSError(reason(done.stderr))
    return json.loads(done.stdout) if done.stdout.strip() else {}


def call(path, member, *args, interface=BUS):
    return bus("call", BUS, path, interface, member, *args).get("data", [None])


def change(uid, member, *args):
    call(f"{ROOT}/User{uid}", member, *args, interface=f"{BUS}.User")
    return {"ok": True}


def signed_in():
    done = run("loginctl", "list-users", "--json=short")
    try:
        return {int(u["uid"]) for u in json.loads(done.stdout)}
    except (ValueError, KeyError, TypeError):
        return None


def facts(path):
    raw = bus("call", BUS, path, "org.freedesktop.DBus.Properties", "GetAll", "s", f"{BUS}.User", seconds=10)["data"][0]
    return {k: v.get("data") for k, v in raw.items()}


def users():
    paths = {*call(ROOT, "ListCachedUsers")[0], call(ROOT, "FindUserById", "x", str(os.getuid()))[0]}
    here = signed_in() or set()
    out = []
    for path in paths:
        try:
            p = facts(path)
        except OSError as e:
            if "Object does not exist" not in str(e):
                raise
            continue
        if p.get("SystemAccount"):
            continue
        uid = int(p["Uid"])
        icon = p.get("IconFile") or ""
        out.append({"uid": uid, "name": p["UserName"], "fullName": p.get("RealName") or "", "email": p.get("Email") or "",
                    "picture": icon if icon and os.access(icon, os.R_OK) else "", "admin": p.get("AccountType") == 1,
                    "locked": bool(p.get("Locked")), "here": uid in here})
    return sorted(out, key=lambda u: (u["name"]))


def other(uid, name, may_lose_admin):
    """An account that may be changed: not the one in use, and never the last administrator."""
    people = users()
    found = next((u for u in people if u["uid"] == int(uid) and u["name"] == name), None)
    if not found:
        raise OSError("This account does not exist")
    if found["uid"] == os.getuid():
        raise OSError("This account is in use")
    if may_lose_admin and not any(u["admin"] and not u["locked"] and u is not found for u in people):
        raise OSError("This is the last administrator")
    return found


def remove(uid, name, delete):
    user = other(uid, name, True)
    here = signed_in()
    if here is None:
        raise OSError("It is not known whether this person is signed in")
    if user["uid"] in here:
        raise OSError("This person is signed in. Sign them out first")
    if delete:
        own_home(user["uid"])
    forget_keys(user["name"])
    call(ROOT, "DeleteUser", "xb", str(user["uid"]), "true" if delete else "false")
    return {"ok": True}


def own_home(uid):
    """AccountsService deletes the home without looking who else uses it."""
    entry = pwd.getpwuid(uid)
    home = os.path.realpath(entry.pw_dir)
    if not os.path.lexists(home):
        return
    shared = any(o.pw_uid != uid and f"{os.path.realpath(o.pw_dir)}/".startswith(f"{home}/") for o in pwd.getpwall())
    if home == "/" or shared or os.lstat(home).st_uid != uid:
        raise OSError("The folder of this account is not only its own. Keep the files")


# ---- Automatic sign-in ----


def manager():
    try:
        return pathlib.Path(os.readlink("/etc/systemd/system/display-manager.service")).stem
    except OSError:
        return ""


def sddm_user():
    """(user, file that says it), read in the order of SDDM: the last one counts."""
    user, where = "", ""
    files = [*sorted(pathlib.Path("/usr/lib/sddm/sddm.conf.d").glob("*")), *sorted(pathlib.Path("/etc/sddm.conf.d").glob("*")),
             pathlib.Path("/etc/sddm.conf")]
    for file in files:
        try:
            lines = file.read_text(errors="replace").splitlines()
        except OSError:
            continue
        section = ""
        for line in map(str.strip, lines):
            if line.startswith("["):
                section = line
            elif section == "[Autologin]" and re.match(r"User\s*=", line):
                user, where = line.split("=", 1)[1].strip(), str(file)
    return user, where


def session_name():
    for name in (os.environ.get("DESKTOP_SESSION", ""), os.environ.get("XDG_SESSION_DESKTOP", ""), "hyprland"):
        name = pathlib.Path(name).name.removesuffix(".desktop")
        if re.fullmatch(r"[A-Za-z0-9_.-]+", name) and os.path.exists(f"/usr/share/wayland-sessions/{name}.desktop"):
            return name
    return ""


def disk_asks():
    """Is the system on a disk that wants a password at the start? A mapper device over LUKS below / says so."""
    try:
        source = run("findmnt", "-nvo", "SOURCE", "/").stdout.strip()
        queue = [pathlib.Path("/sys/class/block", pathlib.Path(source).resolve().name)]
        while queue:
            block = queue.pop()
            if (block / "dm/uuid").is_file() and (block / "dm/uuid").read_text().startswith("CRYPT-LUKS"):
                return True
            queue += (block / "slaves").glob("*")
    except OSError:
        pass
    return False


def login_state(mine, people):
    state = {**login_way(mine), "disk": disk_asks()}
    if people > 1 and not state["on"]:
        state |= {"can": False, "why": "Several people use this computer, so it asks who you are"}
    return state


def login_way(mine):
    kind = manager()
    if kind == "sddm":
        user, where = sddm_user()
        if where == "/etc/sddm.conf":
            return {"can": False, "on": user == mine, "why": "It is set in /etc/sddm.conf"}
        return {"can": bool(session_name()), "on": user == mine, "why": ""}
    if kind == "gdm":
        return {"can": True, "on": bool(facts(f"{ROOT}/User{os.getuid()}").get("AutomaticLogin")), "why": ""}
    return {"can": False, "on": False, "why": ""}


def login(on):
    kind, mine = manager(), pwd.getpwuid(os.getuid()).pw_name
    if kind == "gdm":
        return change(os.getuid(), "SetAutomaticLogin", "b", "true" if on else "false")
    if kind != "sddm":
        raise OSError("The sign-in screen of this computer cannot do that")
    session = session_name()
    if on and not session:
        raise OSError("The session to start was not found")
    if adds_as_root():
        return ask_root("login", "on", session) if on else ask_root("login", "off")
    # An empty user also switches off what another file of that folder says
    text = "# Written by the settings of muda (Accounts, Sign-in options)\n[Autologin]\n"
    text += f"User={mine}\nSession={session}\n" if on else "User=\n"
    done = run("/usr/bin/pkexec", "/usr/bin/install", "-D", "-m", "644", "/dev/stdin", SDDM, input=text, seconds=WAIT)
    if done.returncode:
        raise OSError(reason(done.stderr))
    return {"ok": True}


# ---- Fingerprint ----


def fingers():
    """None without a reader."""
    if not shutil.which("fprintd-list"):
        return None
    done = run("fprintd-list", pwd.getpwuid(os.getuid()).pw_name)
    if done.returncode or re.search(r"No devices", done.stdout + done.stderr, re.I):
        return None
    return [m[0] for m in FINGER.finditer(done.stdout)]


def finger(what, name):
    if not FINGER.fullmatch(name):
        raise OSError("This name cannot be used")
    me = pwd.getpwuid(os.getuid()).pw_name
    if what == "remove":
        done = run("fprintd-delete", me, "-f", name, seconds=WAIT)
        if done.returncode:
            raise OSError(reason(done.stderr or done.stdout))
        return {"ok": True}
    PR_SET_PDEATHSIG = 1
    ctypes.CDLL(None).prctl(PR_SET_PDEATHSIG, signal.SIGTERM, 0, 0, 0)
    proc = subprocess.Popen(["setpriv", "--pdeathsig", "TERM", "fprintd-enroll", "-f", name], stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                            stdin=subprocess.DEVNULL, text=True, env={**os.environ, "LC_ALL": "C"})
    last, touches = "", 0
    for line in proc.stdout:
        last = line.strip()
        if "enroll-stage-passed" in line:
            touches += 1
        if "Enroll result" in line:
            print(json.dumps({"ok": False, "error": "The finger was not learned", "stage": last.split(": ")[-1], "touches": touches}), flush=True)
    if proc.wait() or "enroll-completed" not in last:
        raise OSError("The finger was not learned" if "Enroll result" in last else reason(last))
    return {"ok": True}


# ---- Security keys ----


def plugged_keys():
    found = []
    for device in sorted(pathlib.Path("/sys/class/hidraw").glob("hidraw*")):
        try:
            facts = pathlib.Path(f"/run/udev/data/c{(device / 'dev').read_text().strip()}").read_text()
        except OSError:
            continue
        if "E:ID_FIDO_TOKEN=1" in facts.splitlines():
            found.append(f"/dev/{device.name}")
    return found


def taught_keys(user):
    try:
        handles = [key.split(",")[0] for key in (KEYS / user).read_text().strip().split(":")[1:]]
    except (OSError, ValueError):
        return []
    try:
        names = json.loads((KEYS / f"{user}.names").read_text())
    except (OSError, ValueError):
        names = {}
    ids = [hashlib.sha256(handle.encode()).hexdigest()[:16] for handle in handles]
    return [{"id": i, "name": str(names.get(i, ""))} for i in ids]


def has_number(device):
    return re.search(r"^options:.*\bclientPin\b", run("fido2-token", "-I", device).stdout, re.M) is not None


def keys():
    if not KEY_PART_READY:
        return None
    taught, plugged = taught_keys(pwd.getpwuid(os.getuid()).pw_name), plugged_keys()
    if not taught and not plugged:
        return None
    why = "" if shutil.which("pamu2fcfg") else "The package pam-u2f is missing"
    if not why and not KEY_PART.is_file():
        why = NO_COPY
    plug = (pathlib.Path("/sys/class/hidraw") / pathlib.Path(plugged[0]).name / "device").resolve().name if len(plugged) == 1 else ""
    return {"taught": taught, "plugged": len(plugged), "plug": plug, "number": not why and len(plugged) == 1 and has_number(plugged[0]), "why": why}


def key(*args, **more):
    """Its stdin stays open: when this program is ended, the root part hears it and teaches nothing"""
    proc = subprocess.Popen(["/usr/bin/pkexec", str(KEY_PART), *args], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
                            stdin=subprocess.PIPE, env={**os.environ, "LC_ALL": "C"})
    proc.stdin.write(more.get("input", ""))
    proc.stdin.flush()
    said = {}
    for line in proc.stdout:
        said = json.loads(line)
        if "ok" not in said:
            print(line.strip(), flush=True)
    complaint = proc.stderr.read()
    proc.wait()
    return said if "ok" in said else {"ok": False, "error": reason(complaint)}


def forget_keys(name):
    """An account of the same name would open its lock with them"""
    if (KEYS / name).exists() and not (said := key("forget", name))["ok"]:
        raise OSError(said["error"])


# ---- Pictures ----


def camera():
    if not any(pathlib.Path("/dev").glob("video*")):
        return ""
    return next((c for c in CAMERAS if shutil.which(c)), "")


def photo(program):
    if program not in CAMERAS:
        raise OSError("This program is not known")
    began = time.time()
    subprocess.run([program], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    folder = run("xdg-user-dir", "PICTURES").stdout.strip() if shutil.which("xdg-user-dir") else ""
    home = os.path.expanduser("~")
    folder = pathlib.Path(folder if folder and folder.rstrip("/") != home else f"{home}/Pictures")
    new = [(f.stat().st_mtime, f) for f in folder.rglob("*") if f.suffix.lower() in (".jpg", ".jpeg", ".png", ".webp") and f.is_file()]
    new = [f for f in new if f[0] >= began - 1]
    return {"ok": True, "file": str(max(new)[1]) if new else ""}


def picture(file):
    if file:
        file = os.path.realpath(file)
        if not os.path.isfile(file):
            raise OSError("This file cannot be read")
        # The limit of AccountsService
        if os.path.getsize(file) > 1024 * 1024:
            raise OSError("This picture is too large")
    return change(os.getuid(), "SetIconFile", "s", file)


# ---- Passwords ----


def secret(data, key):
    word = data.get(key)
    if not isinstance(word, str) or len(word) > 500 or any(ord(c) < 32 or ord(c) == 127 for c in word):
        raise OSError("This password cannot be used")
    return word


def refusal(text):
    if re.search(r"BAD PASSWORD: (.+)", text):
        return "This password is too weak: " + re.search(r"BAD PASSWORD: (.+)", text)[1].strip()
    if re.search(r"longer password|too short", text, re.I):
        return "This password is too short"
    if re.search(r"already used|same as the old|has not been changed", text, re.I):
        return "Choose a password you did not use before"
    if re.search(r"locked", text, re.I):
        return "Too many wrong passwords. Try again later"
    return ""


def password():
    data = json.loads(sys.stdin.readline())
    old, new = secret(data, "old"), secret(data, "new")
    if not new:
        raise OSError("Enter a new password")
    if data.get("disk") is True and not DISK_PART.is_file():
        raise OSError(NO_COPY)
    pid, fd = pty.fork()
    if pid == 0:
        try:
            os.execve(PASSWD, ["passwd"], {"PATH": "/usr/bin", "LC_ALL": "C"})
        finally:
            os._exit(127)
    # passwd switches the echo off itself, but not before it runs
    mode = termios.tcgetattr(fd)
    mode[3] &= ~termios.ECHO
    termios.tcsetattr(fd, termios.TCSANOW, mode)
    # What passwd says since its last question; never passed on as a whole
    said, asked, news, status, end = "", False, 0, None, time.monotonic() + 60
    try:
        while time.monotonic() < end:
            if not select.select([fd], [], [], 1)[0]:
                continue
            try:
                part = os.read(fd, 4096)
            except OSError:
                break  # the end of a terminal
            if not part:
                break
            said += part.decode(errors="replace")
            question = said.rstrip(" ").rsplit("\n", 1)[-1]
            if not re.search(r"password:$", question, re.I):
                continue
            if re.search(r"current|\bold\b", question, re.I):
                if asked:
                    raise OSError("The current password is not right")
                asked, word = True, old
            else:
                news += 1
                # new, new again; a third question means the first answer was refused
                if news > 2 or news == 2 and not re.search(r"retype|again|re-enter", question, re.I):
                    raise OSError(refusal(said) or "This password was refused")
                word = new
            said = ""
            os.write(fd, word.encode() + b"\n")
        else:
            raise OSError("No answer")
        status = os.waitstatus_to_exitcode(os.waitpid(pid, 0)[1])
    finally:
        if status is None:
            os.kill(pid, signal.SIGKILL)
            os.waitpid(pid, 0)
        os.close(fd)
    if status:
        raise OSError(refusal(said) or ("The current password is not right" if asked and news == 0 else "This password was refused"))
    return disk_password(old, new) if data.get("disk") is True else {"ok": True}


def disk_password(old, new):
    """The account has the new one already: whatever goes wrong here, both facts are said."""
    try:
        done = run("/usr/bin/pkexec", str(DISK_PART), seconds=WAIT + 300, input=json.dumps({"old": old, "new": new}) + "\n")
        try:
            said = json.loads(done.stdout)
        except ValueError:
            raise OSError("The disk still opens with the old password: its change was not allowed")
        if not said.get("ok"):
            raise OSError(str(said.get("error")))
    except OSError as e:
        return {"ok": True, "disk": str(e)}
    return {"ok": True}


def wallet():
    """PAM started the wallet with the password of the sign-in; if it is still locked, that was another one. Said once."""
    if not os.environ.get("PAM_KWALLET5_LOGIN"):
        return {"ok": True, "locked": False}
    told = pathlib.Path(os.environ.get("XDG_STATE_HOME") or pathlib.Path.home() / ".local/state") / "muda" / "wallet-told"
    done = run("busctl", "--user", "--json=short", "get-property", "org.freedesktop.secrets", "/org/freedesktop/secrets/collection/kdewallet",
               "org.freedesktop.Secret.Collection", "Locked")
    if done.returncode:
        return {"ok": True, "locked": False}
    locked = json.loads(done.stdout).get("data") is True
    news = locked and not told.exists()
    if news:
        told.parent.mkdir(parents=True, exist_ok=True)
        told.touch()
    elif not locked:
        told.unlink(missing_ok=True)
    return {"ok": True, "locked": news}


def hashed(word):
    """As the system itself does it: libxcrypt, its preferred method and a random salt."""
    lib = ctypes.CDLL("libcrypt.so.2")
    lib.crypt_gensalt.restype = lib.crypt.restype = ctypes.c_char_p
    lib.crypt_gensalt.argtypes = [ctypes.c_char_p, ctypes.c_ulong, ctypes.c_char_p, ctypes.c_int]
    lib.crypt.argtypes = [ctypes.c_char_p, ctypes.c_char_p]
    salt = lib.crypt_gensalt(None, 0, None, 0)
    out = lib.crypt(word.encode(), salt) if salt else None
    if not out or out.startswith(b"*") or not out.startswith(b"$"):
        raise OSError("The password could not be stored")
    return out


class Error(ctypes.Structure):
    _fields_ = [("name", ctypes.c_char_p), ("message", ctypes.c_char_p), ("need_free", ctypes.c_int)]


def set_password(path, word):
    """SetPassword over sd-bus, because an argument of busctl can be read by every program."""
    lib = ctypes.CDLL("libsystemd.so.0")
    link, error = ctypes.c_void_p(), Error()
    lib.sd_bus_set_method_call_timeout.argtypes = [ctypes.c_void_p, ctypes.c_uint64]
    lib.sd_bus_call_method.argtypes = [ctypes.c_void_p, *[ctypes.c_char_p] * 4, ctypes.POINTER(Error), ctypes.c_void_p, ctypes.c_char_p]
    if lib.sd_bus_open_system(ctypes.byref(link)) < 0:
        raise OSError("The accounts service is missing: accountsservice")
    lib.sd_bus_set_allow_interactive_authorization(link, 1)
    lib.sd_bus_set_method_call_timeout(link, WAIT * 1000000)
    done = lib.sd_bus_call_method(link, BUS.encode(), path.encode(), f"{BUS}.User".encode(), b"SetPassword", ctypes.byref(error), None,
                                  b"ss", ctypes.c_char_p(hashed(word)), ctypes.c_char_p(b""))
    if done < 0:
        raise OSError(reason((error.name or b"").decode() + " " + (error.message or b"").decode(errors="replace")))


def adds_as_root():
    return ADD_READY and ROOT_PART.is_file() and bool(shutil.which("pkexec"))


def has_account(uid):
    try:
        return bool(pwd.getpwuid(uid))
    except KeyError:
        return False


def kept_folders():
    """Folders of people whose account is gone: a new one could get their number"""
    with os.scandir("/home") as entries:
        return [e.name for e in entries if not has_account(e.stat(follow_symlinks=False).st_uid)]


def make(name, full, word, admin, signin):
    said = ask_root("add", *(["admin"] if admin else []), input=json.dumps({"name": name, "fullName": full, "hash": hashed(word).decode(), "admin": admin, "signin": signin}) + "\n")
    if said.get("ok"):
        try:
            call(ROOT, "FindUserByName", "s", name)
        except OSError:
            pass
    return said


def add():
    data = json.loads(sys.stdin.readline())
    name, full, word = str(data.get("name", "")), plain(str(data.get("fullName", ""))), secret(data, "password")
    if not NAME.fullmatch(name):
        raise OSError("Use small letters, numbers, - and _ for the user name, and start with a letter")
    if ":" in full or "," in full:
        raise OSError("This text cannot be used")
    if not word:
        raise OSError("Enter a password")
    try:
        pwd.getpwnam(name)
        raise OSError("This user name is taken")
    except KeyError:
        pass
    forget_keys(name)
    admin = data.get("admin") is True
    if adds_as_root():
        way = login_way(pwd.getpwuid(os.getuid()).pw_name)
        in_one = way["on"] and way["can"] and manager() == "sddm"
        said = make(name, full, word, admin, in_one)
        return leave_sign_in() if said.get("ok") and way["on"] and not in_one else said
    if ADD_READY and kept_folders():
        raise OSError(NO_COPY)
    path = call(ROOT, "CreateUser", "ssi", name, full, "1" if admin else "0")[0]
    try:
        set_password(path, word)
    except OSError as e:
        raise OSError(f"The account was made, but it has no password and cannot be used yet: {e}")
    return leave_sign_in()


def leave_sign_in():
    """Two people: the start has to ask who it is"""
    try:
        left = login_way(pwd.getpwuid(os.getuid()).pw_name)["on"] and not login(False)["ok"]
    except OSError:
        left = True
    if left:
        return {"ok": True, "left": "The account is ready, but the automatic sign-in may still be on. Turn it off, so that this computer asks who you are"}
    return {"ok": True}


# ---- Guest ----


def special():
    """What accounts-root has written. Everybody may read it."""
    why = ""
    if not ROOT_PART_READY:
        why = "Not switched on yet: this part still has to be tried out"
    elif not ROOT_PART.is_file():
        why = NO_COPY
    elif not shutil.which("pkexec"):
        why = "A part of muda is missing"
    try:
        data = json.loads(POLICY.read_text())
        return {"can": not why, "why": why, "guest": data.get("guest") is not None}
    except (OSError, ValueError, AttributeError):
        return {"can": not why, "why": why, "guest": False}


def as_root(*args):
    state = special()
    if not state["can"]:
        raise OSError(state["why"])
    return ask_root(*args)


def ask_root(*args, **more):
    done = run("/usr/bin/pkexec", str(ROOT_PART), *args, seconds=WAIT, **more)
    try:
        return json.loads(done.stdout)
    except ValueError:
        raise OSError(reason(done.stderr))


# ---- All of it ----


def listing():
    me = pwd.getpwuid(os.getuid())
    out = {"ok": True, "state": "on", "users": [], "camera": camera(), "fingers": fingers(), "keys": keys(), "login": {"can": False, "on": False, "why": "", "disk": False}, "special": special()}
    try:
        out["users"] = users()
        out["login"] = login_state(me.pw_name, len(out["users"]))
    except OSError as e:
        out |= {"state": "missing", "why": str(e)}
    out["me"] = next((u for u in out["users"] if u["uid"] == me.pw_uid), None)
    return out


def main(args):
    match args:
        case ["list"]:
            return listing()
        case ["name", uid, text]:
            if ":" in text or "," in text:
                raise OSError("This text cannot be used")
            return change(int(uid), "SetRealName", "s", plain(text.strip()))
        case ["email", uid, text]:
            if text.strip() and not re.fullmatch(r"[^@\s]+@[^@\s]+", text.strip()):
                raise OSError("This is not an e-mail address")
            return change(int(uid), "SetEmail", "s", plain(text.strip()))
        case ["picture", file]:
            return picture(file)
        case ["type", uid, name, ("admin" | "standard") as kind]:
            return change(other(uid, name, kind == "standard")["uid"], "SetAccountType", "i", "1" if kind == "admin" else "0")
        case ["remove", uid, name, ("keep" | "delete") as files]:
            return remove(uid, name, files == "delete")
        case ["login", ("on" | "off") as how]:
            return login(how == "on")
        case ["finger", ("add" | "remove") as what, name]:
            return finger(what, name)
        case ["key", "add"]:
            return key("add", input=sys.stdin.readline())
        case ["key", "remove", which]:
            return key("remove", which)
        case ["photo", program]:
            return photo(program)
        case ["password"]:
            return password()
        case ["wallet"]:
            return wallet()
        case ["add"]:
            return add()
        case ["guest", ("on" | "off") as how]:
            return as_root("guest", how)
    raise OSError("Unknown request")


if __name__ == "__main__":
    try:
        answer = main(sys.argv[1:])
    except (OSError, ValueError, KeyError, IndexError) as e:
        # A broken answer of another program must not show what was sent to it
        answer = {"ok": False, "error": str(e) if type(e) is OSError else "That did not work"}
    print(json.dumps(answer), flush=True)
