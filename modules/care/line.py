# SPDX-License-Identifier: GPL-3.0-or-later
"""Who makes the internet slow: the Wi-Fi, this computer, the way to the router, or what lies behind it.

seen() asks the kernel, NetworkManager and the router, no address outside. measure() loads, and only after a press.
New: looked at nethogs, which needs root, and librespeed-cli and speedtest-cli, a package each for one download.
"""

import json
import re
import socket
import statistics
import time
import urllib.request
from pathlib import Path

WEAK = 50
HEAVY, SOME = 2_000_000, 300_000
PINGS, LOST, LATE = 20, 3, 30
FAST_BAND = 4900
SERVER = "speed.cloudflare.com"
MOST = 25_000_000
LONGEST = 8


def fields(line):
    return [part.replace("\\:", ":") for part in re.split(r"(?<!\\):", line)]


def row(name, state, detail="", fix="", act=""):
    return {"id": name, "state": state, "detail": detail, "fix": "" if state == "good" else fix, "act": "" if state == "good" else act}


def networks(out, device):
    lines = out("nmcli", "-t", "-f", "ACTIVE,FREQ,SIGNAL,BSSID,SSID", "device", "wifi", "list", "ifname", device, wait=20).splitlines()
    rows = [fields(line) for line in lines]
    return [{"active": r[0] == "yes", "mhz": int(r[1].split()[0]), "signal": int(r[2]), "bssid": r[3], "ssid": r[4]} for r in rows if len(r) == 5 and r[1] and r[2]]


def faster(near):
    """The same network on a fast band, strong enough to be worth the change."""
    now = next((n for n in near if n["active"]), None)
    if not now or not now["ssid"] or now["mhz"] > FAST_BAND:
        return None
    return max((n for n in near if n["ssid"] == now["ssid"] and n["mhz"] > FAST_BAND and n["signal"] >= WEAK), key=lambda n: n["signal"], default=None)


def profile(out, device):
    return out("nmcli", "-g", "GENERAL.CON-UUID", "device", "show", device)


def held(out, uuid):
    """The user, or a repair for old equipment, chose the band or the box."""
    return bool(out("nmcli", "-g", "802-11-wireless.band,802-11-wireless.bssid", "connection", "show", uuid).strip())


def wifi_rows(out, device):
    near = networks(out, device)
    now = next((n for n in near if n["active"]), None)
    if not now:
        return []
    band = "2.4 GHz" if now["mhz"] < FAST_BAND else "5 GHz" if now["mhz"] < 5925 else "6 GHz"
    speed = out("nmcli", "-g", "CAPABILITIES.SPEED", "device", "show", device).replace("Mb/s", "Mbit/s")
    known = ", ".join(x for x in (f"{now['signal']} %", band, speed) if x and x != "unknown")
    rows = [row("signal", "good" if now["signal"] >= WEAK else "bad", known)]
    if faster(near):
        rows.append(row("band", "bad", fix="" if held(out, profile(out, device)) else "band"))
    return rows


def join_faster(run, out, device):
    better, uuid = faster(networks(out, device)), profile(out, device)
    if not better or not uuid:
        return 1, "", ""
    done = run("nmcli", "--wait", "25", "connection", "up", uuid, "ap", better["bssid"], wait=30)
    if done[0]:
        run("nmcli", "--wait", "25", "connection", "up", uuid, wait=30)
    return done[0], "", ""


def card_bytes(device):
    return [int(Path(f"/sys/class/net/{device}/statistics/{way}_bytes").read_text()) for way in ("rx", "tx")]


def flows(out):
    """{ socket: (program, received, sent) } of TCP; "" for a program of somebody else."""
    found = {}
    for line in out("ss", "-HOtinpe", "state", "established").splitlines():
        ino, parts = re.search(r"\bino:(\d+)", line), line.split()
        if not ino or re.match(r"127\.|\[::1\]|\[::ffff:127\.", parts[3]):
            continue
        name = re.search(r'users:\(\("([^"]+)"', line)
        got, sent = (re.search(rf"\b{key}:(\d+)", line) for key in ("bytes_received", "bytes_acked"))
        found[ino[1]] = (name[1] if name else "", int(got[1]) if got else 0, int(sent[1]) if sent else 0)
    return found


def most(before, after, way):
    sums = {}
    for ino, now in after.items():
        sums[now[0]] = sums.get(now[0], 0) + max(0, now[way] - before.get(ino, ("", 0, 0))[way])
    return max(sums.items(), key=lambda s: s[1], default=("", 0))


def load_row(name, total, top, seconds):
    rate = total / seconds
    if rate < SOME:
        return row(name, "good")
    who = f"{top[0]}: " if top[0] and top[1] >= total / 2 else ""
    return row(name, "bad" if rate >= HEAVY else "note", f"{who}{rate / 1e6:.1f} MB/s", act="tasks")


def way_row(answers):
    """None when the router answers no such question: many do not, and that is no fault."""
    if not answers:
        return None
    middle, lost = statistics.median(answers), PINGS - len(answers)
    slow = lost >= LOST or middle >= LATE
    return row("way", "bad" if slow else "good", f"{middle:.0f} ms" + (f", {lost}/{PINGS}" if lost else ""))


def watched(out, device, router):
    flown, counted, began = flows(out), card_bytes(device), time.monotonic()
    told = out("ping", "-n", "-c", str(PINGS), "-i", "0.2", "-W", "1", "-I", device, router, wait=12)
    time.sleep(max(0, 3 - (time.monotonic() - began)))
    seconds = time.monotonic() - began
    total = [now - then for now, then in zip(card_bytes(device), counted)]
    after = flows(out)
    loads = [load_row(name, total[i], most(flown, after, i + 1), seconds) for i, name in enumerate(("loads", "sends"))]
    return loads, way_row([float(t) for t in re.findall(r"time=([\d.]+)", told)])


def tunnel(out, device):
    """The name of the VPN that carries the traffic. The kernel is asked for the way, nothing is sent."""
    try:
        way = json.loads(out("ip", "-j", "route", "get", "9.9.9.9"))[0]["dev"]
    except (ValueError, KeyError, IndexError):
        return ""
    if way == device or not Path(f"/sys/class/net/{way}/tun_flags").exists() and "wireguard" not in out("ip", "-d", "link", "show", way):
        return ""
    active = [fields(line) for line in out("nmcli", "-t", "-f", "NAME,TYPE,DEVICE", "connection", "show", "--active").splitlines()]
    return next((a[0] for a in active if len(a) == 3 and (a[2] == way or a[1] == "vpn")), way)


def in_order(rows):
    """Only the likeliest is called the cause, the others are worth knowing."""
    first = next((r for r in rows if r["state"] == "bad"), None)
    told = [{**r, "state": "note"} if r["state"] == "bad" and r is not first else r for r in rows]
    return sorted(told, key=lambda r: ("bad", "note", "good").index(r["state"]))


def seen(out, device, kind, router, counts):
    loads, way = watched(out, device, router)
    rows = (wifi_rows(out, device) if kind == "wifi" else []) + loads + ([way] if way else [])
    if not any(r["state"] == "bad" for r in rows):
        vpn = tunnel(out, device)
        beyond = row("vpn", "note", vpn, act="measure") if vpn else row("line", "note", way["detail"] if way else "", act="measure")
        rows.append({**beyond, "costs": counts})
    return in_order(rows)


def answer_time():
    began = time.monotonic()
    with socket.create_connection((SERVER, 443), 4):
        return (time.monotonic() - began) * 1000


def measure():
    """At most MOST bytes and LONGEST seconds. "> " when it was over before a fast line is at full speed."""
    try:
        answer_time()
        late = min(answer_time() for _ in range(3))
        ask = urllib.request.Request(f"https://speed.cloudflare.com/__down?bytes={MOST}", headers={"User-Agent": "Muda"})
        with urllib.request.urlopen(ask, timeout=6) as answer:
            answer.read(1)
            began, got = time.monotonic(), 0
            while time.monotonic() - began < LONGEST and (part := answer.read1(1 << 16)):
                got += len(part)
        seconds = max(time.monotonic() - began, 0.001)
    except OSError:
        return 1, "", ""
    if got < 100_000:
        return 1, "", ""
    at_least = "> " if seconds < 1 else ""
    return 0, "", f"{at_least}{got * 8 / seconds / 1e6:.0f} Mbit/s, {late:.0f} ms"
