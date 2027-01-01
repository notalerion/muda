#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Printers, through the programs of CUPS.

  printers.py list             { ok, state, printers: [{ name, title, where, status, reason, blocked, default, jobs: [{ id, user, mine, size, when }] }] }
                               reason: "" or one of REASONS, "unreached", "stopped"; blocked: nothing comes out until somebody does something
                               state: "missing" (no CUPS), "off" (it does not run) or "on"
  printers.py find             { ok, place, asked, found: [{ name, uri, where }] }, printers around that need no driver of their own, each once
                               place: "home", or why the network was not asked: "public", "unknown" (nobody has said), "hidden", "tunnel", "none"
                               asked: with "unknown", the network that `home` is about
  printers.py home ASKED       this network is a home network, if it is still the one in use
  printers.py add NAME URI     { ok, name } sets it up without a driver (IPP Everywhere)
  printers.py remove NAME
  printers.py default NAME     for this user
  printers.py choices NAME     { ok, choices: { sides, colour, paper } }, each { value, can: [value] }; only those with something to choose
                               sides: "one", "long", "short"; colour: "colour", "grey"; paper: its name in CUPS, https://www.cups.org/doc/options.html
  printers.py choose NAME WAY VALUE   for this user, answers as `choices` does
  printers.py region NAME      a new printer begins with the paper of the region, unless a paper was chosen before
  printers.py cancel ID        a job such as Office-12
  printers.py test NAME        prints the test page of CUPS
  printers.py resume NAME      lets a stopped printer go on
  printers.py hold             { ok, held }, and what list says when held: CUPS tells the system bus what happens to printers and jobs, for a week from now
                               https://www.cups.org/doc/spec-ipp.html, notifier: /usr/lib/cups/notifier/dbus

Nothing goes through a shell. CUPS says who may change printers; when it refuses, polkit asks.
"""

import getpass
import glob
import http.client
import json
import os
import re
import shutil
import socket
import struct
import subprocess
import sys
import urllib.parse
from pathlib import Path

sys.path.insert(0, os.environ.get("MUDA_MODULES_ROOT") or str(Path(__file__).resolve().parents[3] / "modules"))
import hooks  # noqa: E402

NAME = re.compile(r"[A-Za-z0-9_][A-Za-z0-9_.-]{0,126}")
URI = re.compile(r"(?:ipps?|dnssd|usb|socket|lpd|https?)://[^\s\x00-\x1f\"'<>\\]{1,500}")
JOB = re.compile(r"[A-Za-z0-9_][A-Za-z0-9_.-]*-\d+")
SOCKET = next((s for s in [os.environ.get("CUPS_SERVER", "")] if s.startswith("/")), "/run/cups/cups.sock")
CREATE, GET, RENEW = 0x0016, 0x0019, 0x001A
OPERATION, END, SUBSCRIPTION = 0x01, 0x03, 0x06
INTEGER, BOOLEAN, OCTETS, NAME_VALUE, KEYWORD, URI_VALUE, CHARSET, LANGUAGE = 0x21, 0x22, 0x30, 0x42, 0x44, 0x45, 0x47, 0x48
WEEK = 7 * 24 * 3600
EVENTS = ["printer-state-changed", "printer-stopped", "printer-added", "printer-deleted", "printer-modified",
          "job-created", "job-state-changed", "job-stopped", "job-completed"]
RECIPIENT, OURS = "dbus://", "muda-2"
# The first that fits is told, https://www.rfc-editor.org/rfc/rfc8011#section-5.4.12
REASONS = [
    ("open", r"(door|cover|interlock)-open"),
    ("jam", r"media-jam"),
    ("paper", r"media-(empty|needed)|input-tray-missing"),
    ("full", r"output-(area-full|tray-missing)"),
    ("ink", r"(toner|marker-supply|developer)-empty"),
    ("waste", r"marker-waste-full"),
    ("unreached", r"offline|shutdown|timed-out"),
    ("program", r"cups-missing-filter"),
    ("inkLow", r"(toner|marker-supply|developer)-low"),
    ("paperLow", r"media-low"),
]
ONLY_LOW = {"inkLow", "paperLow"}
# CUPS gives no keyword for it, only a sentence in the language of the job: https://github.com/OpenPrinting/cups/blob/v2.4.21/backend/ipp.c
UNREACHED = ["The printer is not responding.", "The printer did not respond.", "The printer is unreachable at this time.",
             "The printer may not exist or is unavailable at this time.", "Unable to locate printer.", 'Unable to locate printer \\"%s\\".',
             "The printer configuration is incorrect or the printer no longer exists.", "Waiting for printer to become available."]
WORDS_OF_CUPS = "/usr/share/locale/*/cups_*.po"
KINDS = {"_ipps._tcp": "ipps", "_ipp._tcp": "ipp"}
HOST = re.compile(r"[A-Za-z0-9_-]{1,63}(\.[A-Za-z0-9_-]{1,63})*\.local")
SECURITY = Path("/run/muda-net/status.json")
WAYS = {
    "sides": (["Duplex", "JCLDuplex", "EFDuplex", "KD03Duplex"], {"one": ["None", "False"], "long": ["DuplexNoTumble"], "short": ["DuplexTumble"]}),
    "colour": (["ColorModel"], {"colour": ["RGB", "Color", "CMYK", "DeviceRGB", "AdobeRGB"],
                                "grey": ["Gray", "Grayscale", "DeviceGray", "Gray16", "FastGray", "Black"]}),
    "paper": (["PageSize"], {size: [size] for size in ["A4", "Letter", "A3", "A5", "A6", "B4", "B5", "Legal", "Tabloid", "Executive", "Statement",
                                                       "4x6", "5x7", "EnvDL", "EnvC5", "Env10"]}),
}
# The same said in the words of IPP, which would stand beside ours: https://github.com/OpenPrinting/cups/blob/v2.4.21/cups/ppd-mark.c
SAME = {"sides": ["sides"], "colour": ["print-color-mode"], "paper": ["media", "PageRegion"]}
PAPER_OF_REGION = {("297", "210"): "A4", ("279", "216"): "Letter"}
ENGLISH = {**os.environ, "LC_ALL": "C"}
PAGES = ["/usr/share/cups/data/default-testpage.pdf", "/usr/share/cups/data/testprint"]


def run(*argv, seconds=20, env=ENGLISH):
    try:
        return subprocess.run(argv, capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=seconds, env=env)
    except subprocess.TimeoutExpired:
        raise OSError("The printer service does not answer")


def as_root(*argv):
    """None when the person closed the question."""
    done = run("/usr/bin/pkexec", *argv, seconds=180)
    if done.returncode == 127:
        raise OSError("The password was not accepted, so nothing was changed")
    return None if done.returncode == 126 else done


def must(*argv, seconds=60):
    done = run(*argv, seconds=seconds)
    if done.returncode and re.search(r"forbidden|not authorized|unauthorized|password", done.stderr, re.I) and os.path.exists("/usr/bin/pkexec"):
        # Never a program of the user as root
        done = as_root(f"/usr/bin/{argv[0]}", *argv[1:])
    if done and done.returncode:
        raise OSError(done.stderr.strip().split(": ", 1)[-1] or "That did not work")
    return {"ok": True}


def turn_on():
    done = as_root("/usr/bin/systemctl", "enable", "--now", "cups.socket")
    if done and done.returncode:
        raise OSError(done.stderr.strip() or "That did not work")
    return {"ok": True}


def valid(pattern, text):
    if not pattern.fullmatch(text):
        raise OSError("This name or address cannot be used")
    return text


def reason_of(alerts):
    """(reason, blocked) of keywords such as "media-empty-error toner-low-warning"."""
    told = []
    for keyword in alerts.split():
        what, _, weight = re.fullmatch(r"(.*?)(-(error|warning|report))?", keyword).groups()
        name = next((name for name, pattern in REASONS if re.fullmatch(pattern, what)), None)
        if name:
            told.append((name, name == "unreached" or (name not in ONLY_LOW and weight in (None, "error"))))
    order = [name for name, _ in REASONS]
    return min(told, key=lambda t: (not t[1], order.index(t[0])), default=("", False))


def is_unreached(message):
    def says(sentences):
        return any(re.fullmatch(".*".join(map(re.escape, s.replace('\\"', '"').split("%s"))), message) for s in sentences if s)

    if not message or says(UNREACHED):
        return bool(message)
    ids = "|".join(map(re.escape, UNREACHED))
    for path in glob.glob(WORDS_OF_CUPS):
        with open(path, encoding="utf-8", errors="replace") as words:
            if says(re.findall(rf'^msgid "(?:{ids})"\nmsgstr "(.*)"$', words.read(), re.M)):
                return True
    return False


def listing(running=False):
    if not shutil.which("lpstat") or not shutil.which("lpadmin"):
        return {"ok": True, "state": "missing", "printers": []}
    if not running and "is running" not in run("lpstat", "-r").stdout:
        return {"ok": True, "state": "off", "printers": []}
    printers, last, message = {}, None, False
    me = getpass.getuser()
    for line in run("lpstat", "-l", "-p").stdout.splitlines():
        new = re.match(r"printer (\S+) (.*?)(?:\.  |  |$)", line)
        if new:
            state = "stopped" if "disabled" in new[2] else "printing" if "now printing" in new[2] else "ready"
            last = printers[new[1]] = {"name": new[1], "title": new[1].replace("_", " "), "where": "", "status": state,
                                       "reason": "stopped" if state == "stopped" else "", "blocked": state == "stopped", "default": False, "jobs": []}
            message = True
        elif message:
            message = False
            if last["status"] == "printing" and is_unreached(line.strip()):
                last.update(reason="unreached", blocked=True)
        elif last and line.startswith("\t"):
            key, _, value = line.strip().partition(": ")
            if key == "Description" and value:
                last["title"] = value
            elif key == "Location":
                last["where"] = value
            elif key == "Alerts":
                reason, blocked = reason_of(value)
                if reason and (blocked or not last["blocked"]):
                    last.update(reason=reason, blocked=blocked)
    if not printers:
        return {"ok": True, "state": "on", "printers": []}
    first = re.search(r": (\S+)$", run("lpstat", "-d").stdout.strip())
    if first and first[1] in printers:
        printers[first[1]]["default"] = True
    for line in run("lpstat", "-o").stdout.splitlines():
        job = re.match(r"(\S+)-(\d+)\s+(\S+)\s+(\d+)\s+(.*)$", line)
        if job and job[1] in printers:
            printers[job[1]]["jobs"].append({"id": f"{job[1]}-{job[2]}", "user": job[3], "mine": job[3] == me, "size": int(job[4]), "when": job[5]})
    return {"ok": True, "state": "on", "printers": list(printers.values())}


def in_use():
    lines = (re.fullmatch(r"device for (.+?): (.*)", line) for line in run("lpstat", "-v").stdout.splitlines())
    return dict(line.groups() for line in lines if line)


def reported(*schemes):
    """[{ name, uri, where }] as the programs of CUPS see them."""
    lines = run("lpinfo", "--timeout", "8", *schemes, "-v", seconds=30).stdout.splitlines()
    uris = [line.split(" ", 1)[1] for line in lines if re.match(r"(network|direct) \w+://", line)]
    found = {}
    for uri in filter(URI.fullmatch, uris):
        parts = urllib.parse.urlsplit(uri)
        name = urllib.parse.unquote(parts.netloc).split("._")[0] or parts.netloc
        if parts.scheme == "usb":
            name = urllib.parse.unquote(parts.netloc + " " + parts.path.strip("/"))
        # The same printer often answers in several ways: the first is the best one
        found.setdefault(name, {"name": plain(name), "uri": uri, "where": ""})
    return list(found.values())


def plain(text):
    return re.sub(r"\s+", " ", "".join(c if c.isprintable() else " " for c in text)).strip()[:120]


def unescaped(text):
    raw = re.sub(rb"\\(\d{3}|.)", lambda m: bytes([int(m[1]) % 256]) if len(m[1]) == 3 else m[1], text.encode())
    return plain(raw.decode(errors="replace"))


def in_network(devices):
    found = {}
    for kind, scheme in KINDS.items():
        for line in run("avahi-browse", "--resolve", "--parsable", "--terminate", kind, seconds=30).stdout.splitlines():
            field = line.split(";", 9)
            if field[0] != "=" or len(field) < 10 or field[1] not in devices or not HOST.fullmatch(field[6]):
                continue
            about = dict(unescaped(pair).partition("=")[::2] for pair in re.findall(r'"((?:[^"\\]|\\.)*)"', field[9]))
            path = urllib.parse.quote((about.get("rp") or "ipp/print").lstrip("/"))
            found.setdefault((field[6], path), {"name": unescaped(field[3]), "uri": f"{scheme}://{field[6]}:{int(field[8])}/{path}",
                                                "where": about.get("note") or field[6].removesuffix(".local")})
    return list(found.values())


def connections():
    """[(uuid, device)] of Wi-Fi and cable, never a tunnel."""
    rows = [line.split(":") for line in run("nmcli", "-t", "-f", "UUID,TYPE,DEVICE", "connection", "show", "--active").stdout.splitlines()]
    return [(r[0], r[2]) for r in rows if len(r) == 3 and r[1] in ("802-3-ethernet", "802-11-wireless") and r[2]]


def security():
    said = hooks.read_json(SECURITY)
    try:
        return {**said["state"], "here": said.get("here", said["state"]["trusted"])}
    except (KeyError, TypeError):
        return None


def said_home(uuid):
    """Without the security part the word of the user is kept in the connection: names may be asked for there."""
    return run("nmcli", "-g", "connection.mdns", "connection", "show", uuid).stdout.split(" ")[0].strip() in ("1", "2", "resolve", "yes")


def place():
    """("home", its devices), else why the network is not asked."""
    here, rules = connections(), security()
    if not here:
        return "none", []
    if rules and (rules["killswitch"] or rules["identity"]):
        return "tunnel" if rules["killswitch"] else "hidden", []
    home = [device for uuid, device in here if (rules["home"] and uuid in rules["here"] if rules else said_home(uuid))]
    return ("home" if home else "public" if rules else "unknown"), home


def find():
    where, devices = place()
    if where != "home":
        found = reported("--include-schemes", "usb")
    elif shutil.which("avahi-browse"):
        found = in_network(devices) + reported("--include-schemes", "usb")
    else:
        found = reported("--exclude-schemes", "snmp")
    known = set(in_use().values())
    return {"ok": True, "place": where, "asked": (in_front() or "") if where == "unknown" else "", "found": [one for one in found if one["uri"] not in known]}


def in_front():
    """The connection that leads to the internet: with a cable and Wi-Fi at once only one of them is meant."""
    ways = sorted(json.loads(run("ip", "-j", "route", "show", "default").stdout or "[]"), key=lambda way: way.get("metric", 0))
    cards = {device: uuid for uuid, device in connections()}
    return next((cards[way["dev"]] for way in ways if way.get("dev") in cards), None)


def call_home(asked):
    if security():
        raise OSError("Security says which networks are home")
    uuid = in_front()
    if not uuid:
        raise OSError("This network does not lead to the internet, so it is not clear which one is meant")
    if uuid != asked:
        raise OSError("The network has changed meanwhile. Look again, then choose")
    done = run("nmcli", "connection", "modify", "uuid", uuid, "connection.mdns", "resolve", seconds=180)
    if done.returncode:
        raise OSError(done.stderr.strip() or "That did not work")
    return {"ok": True}


def add(name, uri):
    name = re.sub(r"[^A-Za-z0-9_.-]+", "_", name).strip("_.-")[:100]
    # lpadmin would turn a printer of that name into this one
    taken = in_use()
    if name in taken:
        name = next(f"{name}_{n}" for n in range(2, 1000) if f"{name}_{n}" not in taken)
    if re.fullmatch(r"[A-Za-z0-9.:\[\]-]+", uri): # only an address
        uri = f"ipp://{uri}/ipp/print"
    return {**must("lpadmin", "-p", valid(NAME, name), "-E", "-v", valid(URI, uri), "-m", "everywhere"), "name": name}


def described(name):
    """{ keyword: (the value in use, [values]) } as the printer itself names them, {} without a description."""
    lines = (re.fullmatch(r"(\w+)/.*?:((?: \S+)*)", line) for line in run("lpoptions", "-p", valid(NAME, name), "-l").stdout.splitlines())
    said = {line[1]: line[2].split() for line in lines if line}
    return {keyword: (next((v[1:] for v in values if v.startswith("*")), ""),
                      [v for v in (v.removeprefix("*") for v in values) if re.fullmatch(r"(?!Custom)[A-Za-z0-9][\w.+-]*", v)])
            for keyword, values in said.items()}


def ways_of(options):
    """{ way: (keyword, value in use, { value: its name in this printer }) }"""
    found = {}
    for way, (keywords, meanings) in WAYS.items():
        keyword = next((k for k in keywords if k in options), None)
        if not keyword:
            continue
        now, offered = options[keyword]
        can = {value: next(n for n in names if n in offered) for value, names in meanings.items() if any(n in offered for n in names)}
        value = next((v for v, names in meanings.items() if now in names), now)
        if way == "paper" and value in offered:
            can.setdefault(value, value)
        if len(can) > 1:
            found[way] = (keyword, value, can)
    return found


def choices(name):
    return {"ok": True, "choices": {way: {"value": value, "can": list(can)} for way, (_, value, can) in ways_of(described(name)).items()}}


def choose(name, way, value):
    keyword, _, can = ways_of(described(name)).get(way, ("", "", {}))
    if value not in can:
        raise OSError("This printer does not offer that")
    forget = [part for same in SAME[way] for part in ("-r", same)]
    done = run("lpoptions", "-p", name, *forget, "-o", f"{keyword}={can[value]}")
    said = choices(name)
    if done.returncode or said["choices"].get(way, {}).get("value") != value:
        raise OSError(done.stderr.strip().split(": ", 1)[-1] or "The printer did not take this choice")
    return said


def begin_with_region(name):
    paper = PAPER_OF_REGION.get(tuple(re.findall(r"^(?:height|width)=(\d+)$", run("locale", "-k", "LC_PAPER", env=os.environ).stdout, re.M)))
    chosen = re.search(r"(?:^|\s)(PageSize|PageRegion|media)=", run("lpoptions", "-p", valid(NAME, name)).stdout, re.I)
    _, now, can = ways_of(described(name)).get("paper", ("", "", {}))
    return {"ok": True} if chosen or now == paper or paper not in can else choose(name, "paper", paper)


def test(name):
    page = next((p for p in PAGES if os.path.exists(p)), None)
    if not page:
        raise OSError("CUPS has no test page here")
    return must("lp", "-d", valid(NAME, name), page)


def attribute(tag, name, *values):
    packed = [struct.pack(">i", v) if tag == INTEGER else struct.pack("?", v) if tag == BOOLEAN else v.encode() for v in values]
    return b"".join(struct.pack(">BH", tag, len(n)) + n + struct.pack(">H", len(v)) + v
                    for n, v in zip([name.encode()] + [b""] * len(packed), packed))


def groups(answer):
    """[(tag, { name: first value })] of an answer, https://www.rfc-editor.org/rfc/rfc8010#section-3.1"""
    found, at = [], 8
    while at < len(answer) and answer[at] != END:
        if answer[at] < 0x10:
            found.append((answer[at], {}))
            at += 1
            continue
        named = at + 3 + struct.unpack_from(">H", answer, at + 1)[0]
        ends = named + 2 + struct.unpack_from(">H", answer, named)[0]
        found[-1][1].setdefault(answer[at + 3:named].decode(), answer[named + 2:ends])
        at = ends
    return found


def ipp(operation, *own, subscription=b""):
    """The answer of CUPS, None when it refuses. No program of CUPS makes a subscription."""
    user = getpass.getuser()
    body = (struct.pack(">BBHIB", 2, 0, operation, 1, OPERATION) + attribute(CHARSET, "attributes-charset", "utf-8")
            + attribute(LANGUAGE, "attributes-natural-language", "en") + attribute(URI_VALUE, "printer-uri", "ipp://localhost/")
            + attribute(NAME_VALUE, "requesting-user-name", user) + b"".join(own)
            + (bytes([SUBSCRIPTION]) + subscription if subscription else b"") + bytes([END]))
    link = http.client.HTTPConnection("localhost", timeout=20)
    link.sock = socket.socket(socket.AF_UNIX)
    link.sock.settimeout(20)
    try:
        link.sock.connect(SOCKET)
        link.request("POST", "/", body, {"Content-Type": "application/ipp", "Authorization": f"PeerCred {user}"})
        said = link.getresponse()
        answer = said.read()
    except http.client.HTTPException as error:
        raise OSError("The printer service does not answer") from error
    finally:
        link.close()
    return answer if said.status == 200 and len(answer) >= 8 and struct.unpack(">H", answer[2:4])[0] < 0x0100 else None


def has_printers():
    try:
        return os.path.getsize("/etc/cups/printers.conf") > 0
    except OSError:
        return False


def hold():
    if not os.path.exists(SOCKET) or not has_printers():
        return {"ok": True, "held": False}
    lease = attribute(INTEGER, "notify-lease-duration", WEEK)
    mine = ipp(GET, attribute(BOOLEAN, "my-subscriptions", True), attribute(KEYWORD, "requested-attributes", "notify-subscription-id", "notify-user-data"))
    ours = [one["notify-subscription-id"] for tag, one in groups(mine or b"") if tag == SUBSCRIPTION and one.get("notify-user-data") == OURS.encode()]
    held = any(ipp(RENEW, attribute(INTEGER, "notify-subscription-id", *struct.unpack(">i", one)), subscription=lease) for one in ours) \
        or ipp(CREATE, subscription=attribute(URI_VALUE, "notify-recipient-uri", RECIPIENT) + attribute(KEYWORD, "notify-events", *EVENTS)
               + attribute(OCTETS, "notify-user-data", OURS) + lease) is not None
    return {**(listing(running=True) if held else {}), "ok": True, "held": held}


DO = {
    "list": listing, "find": find, "home": call_home, "add": add, "choices": choices, "choose": choose, "region": begin_with_region, "test": test, "hold": hold, "on": turn_on,
    "remove": lambda name: must("lpadmin", "-x", valid(NAME, name)),
    "default": lambda name: must("lpoptions", "-d", valid(NAME, name)),
    "resume": lambda name: must("cupsenable", valid(NAME, name)),
    "cancel": lambda job: must("cancel", valid(JOB, job)),
}

if __name__ == "__main__":
    hooks.serve(DO)
