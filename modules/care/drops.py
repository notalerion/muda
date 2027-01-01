# SPDX-License-Identifier: GPL-3.0-or-later
"""How often a Wi-Fi was lost by itself and came back, and the likeliest reason, from the journal that is there anyway.

A loss is none when it was wanted (sleep, switched off, another network) or when the same network did not come back soon.
New: looked at wavemon and NetworkManager's own tools, which show the signal of now and keep no losses.
Reasons: https://networkmanager.dev/docs/api/latest/nm-dbus-types.html#NMDeviceStateReason and IEEE 802.11, table 9-90.
"""

import json
import re
import time

DAY = 86400
LAST_JOINING_WITHIN = 7 * DAY
BACK_WITHIN = 600
OFTEN = 3
AFTER_SLEEP = 60
SAME_MOMENT = 3
WEAK, WEAK_DBM = 50, -75
LEAVING, IDLE = 3, 4
SLEEP_KEY = "802-11-wireless.powersave"
UNITS = ("_SYSTEMD_UNIT=NetworkManager.service", "+", "_SYSTEMD_UNIT=wpa_supplicant.service", "+", "_TRANSPORT=kernel")
WORTH = r"CTRL-EVENT-(DISCONNECTED|CONNECTED|SIGNAL-CHANGE)|state change: activated ->|-> activated|Activation: starting|connection-update|(suspend|hibernation) exit"


def journal(out, now):
    """[(seconds, text)]; None when this account may not read it."""
    found = []
    for told in out("journalctl", "-q", "--no-pager", "-o", "json", "--output-fields=MESSAGE", f"--since=@{int(now - LAST_JOINING_WITHIN)}", "-g", WORTH, *UNITS, wait=20).splitlines():
        entry = json.loads(told)
        if isinstance(entry.get("MESSAGE"), str):
            found.append((int(entry["__REALTIME_TIMESTAMP"]) / 1e6, re.sub(r"^<\w+>\s+\[[\d.]+\] ", "", entry["MESSAGE"])))
    return found if found or out("journalctl", "-q", "-n", "1", "-o", "cat", UNITS[0]) else None


def event(device, text):
    """(what, value) of one line, None for a line of something else."""
    name = re.escape(device)
    if re.match(r"PM: (suspend|hibernation) exit", text):
        return "awake", ""
    changed = re.match(r'audit: op="connection-update" uuid="([0-9a-f-]+)".*? args="([^"]*)".*result="success"', text)
    if changed:
        return ("changed", changed[1]) if SLEEP_KEY in changed[2] else None
    joins = re.match(rf"device \({name}\): Activation: starting connection .*\(([0-9a-f-]{{36}})\)$", text)
    if joins:
        return "joins", joins[1]
    state = re.match(rf"device \({name}\): state change: (\S+) -> (\S+) \(reason '([^']*)'", text)
    if state:
        if state[2] == "activated":
            return "back", ""
        by_itself = re.match(r"supplicant-|ssid-not-found|ip-|dhcp-", state[3])
        return ("lost", "silent" if state[3] == "ssid-not-found" else "unknown") if by_itself else ("wanted", "")
    signal = re.match(rf"{name}: CTRL-EVENT-SIGNAL-CHANGE .*?signal=(-\d+)", text)
    if signal:
        return "signal", int(signal[1])
    box = re.match(rf"{name}: CTRL-EVENT-CONNECTED - Connection to (\S+)", text)
    if box:
        return "back", box[1]
    cut = re.match(rf"{name}: CTRL-EVENT-DISCONNECTED bssid=\S+ reason=(\d+)( locally_generated=1)?", text)
    if not cut:
        return None
    code, here = int(cut[1]), bool(cut[2])
    if here:
        return None if code == LEAVING else ("lost", "silent" if code == IDLE else "unknown")
    return "lost", "unknown" if code == 0 else "idle" if code == IDLE else "sent"


def history(device, uuid, lines):
    """(losses, changes back to the box it had just left) of this network, each [(seconds, kind)]."""
    losses, jumps = [], []
    on = lost = None
    up, awake, weak_at, boxes = True, 0, 0, []
    for at, text in lines:
        what, value = event(device, text) or ("", "")
        if what == "awake":
            awake = at
        elif what == "changed" and value == uuid:
            losses, jumps = [], []
        elif what == "signal" and value <= WEAK_DBM:
            weak_at = at
        elif what == "signal":
            weak_at = 0
        elif what == "joins":
            on = value
            if not lost:
                up, boxes = False, []
        elif what == "wanted":
            up = False
            if lost and at - lost[0] <= SAME_MOMENT:
                lost = None
        elif what == "lost" and up and not lost and at - awake > AFTER_SLEEP:
            lost = at, "far" if value == "silent" and weak_at else value, on
        elif what == "back":
            if lost and lost[2] in (on, None) and at - lost[0] <= BACK_WITHIN and on in (uuid, None):
                losses.append(lost[:2])
            up, lost = True, None
            if value and (not boxes or boxes[-1][1] != value):
                if len(boxes) > 1 and boxes[-2][1] == value and at - boxes[-1][0] <= BACK_WITHIN and on in (uuid, None):
                    jumps.append((at, "jump"))
                boxes = [*boxes[-1:], (at, value)]
    return losses, jumps


def likeliest(kinds, weak_now, saves):
    """far, sent, asleep or unknown; one that is not behind half of the losses is no answer."""
    def seen(kind):
        if kind in ("silent", "idle") and saves and not weak_now:
            return "asleep"
        return {"silent": "far" if weak_now else "unknown", "idle": "sent"}.get(kind, kind)
    told = [seen(kind) for kind in kinds]
    first = max(("far", "sent", "asleep"), key=told.count)
    return first if told.count(first) * 2 >= len(told) else "unknown"


def card_saves(out, device):
    return out("iw", "dev", device, "get", "power_save").endswith("on")


def seen(out, device, uuid, signal):
    """The step of the repair. signal: of now, in per cent, None when not known."""
    now = time.time()
    lines = journal(out, now)
    if lines is None:
        return {"id": "drops", "state": "note", "detail": "", "fix": "", "why": "closed", "count": 0}
    losses, jumps = ([kind for at, kind in found if at > now - DAY] for found in history(device, uuid, lines))
    if len(losses) < OFTEN:
        often = len(jumps) >= OFTEN
        return {"id": "drops", "state": "bad" if often else "good", "detail": "", "fix": "", "why": "jumps" if often else "", "count": len(jumps if often else losses)}
    why = likeliest(losses, signal is not None and signal < WEAK, card_saves(out, device))
    return {"id": "drops", "state": "bad", "detail": "", "fix": "awake" if why == "asleep" else "", "why": why, "count": len(losses)}


def keep_awake(run, out, uuid):
    """For this network alone; "Keep the card awake" on its page in Settings takes it back. It counts from the next joining on."""
    before = out("nmcli", "-g", SLEEP_KEY, "connection", "show", uuid) or "default"
    done = run("nmcli", "connection", "modify", uuid, SLEEP_KEY, "disable")
    if done[0]:
        return done
    done = run("nmcli", "--wait", "25", "connection", "up", uuid, wait=30)
    if done[0]:
        run("nmcli", "connection", "modify", uuid, SLEEP_KEY, before.split(" ")[0])
        run("nmcli", "--wait", "25", "connection", "up", uuid, wait=30)
    return done
