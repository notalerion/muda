#!/usr/bin/env python3
"""Special keys of keyboards, for services.deviceKeys. Every call prints the whole state as JSON.

  keys.py status                      what each key does; also writes the binds and hands them to Hyprland
  keys.py set BOARD CODE JOB          give a key another job, JOB is JSON: { "do": "action", "id": "fans.next" }
  keys.py reset BOARD [CODE]          back to what the driver or the desktop says; without CODE all of the board
  keys.py add BOARD CODE NAME         write a new key into the user's own device.json
  keys.py remove BOARD CODE           take it out again
  keys.py layout BOARD [L[:V]]        a layout for this keyboard alone; without L the one of the system
  keys.py name CODE [KEYBOARD]        one spelling for a pressed key, and the board of a keyboard of Hyprland
  keys.py presets on|off              the jobs that come with the driver of a device

BOARD is "all", a USB number (0b05:19b6) or "name:...". CODE is a key name (XF86Launch1) or code:156, the
kernel's code + 8; both mean the same key. The choices are in STATE/muda/device-keys.json, what keys there
are in the device.json files of modules/devices. keys.lua makes the binds. Nothing here reads a keyboard.
"""
import json
import os
import pathlib
import re
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))
import hooks  # noqa: E402

HERE = pathlib.Path(__file__).resolve().parent
STATE = pathlib.Path(os.environ.get("XDG_STATE_HOME") or pathlib.Path.home() / ".local/state") / "muda"
KEPT = hooks.Kept(STATE / "device-keys.json", private=True)
BINDS = STATE / "device-keys.binds.json"
XKB = pathlib.Path("/usr/share/X11/xkb")

sys.path.insert(0, str(HERE.parent / "devices"))
try:
    import devices
except Exception as error:  # the device layer is missing or broken: the usual keys and the user's own stay
    devices = None
    print(f"device-keys: no device layer: {error}", file=sys.stderr)

TABLE = json.loads((HERE / "actions.json").read_text())
ACTIONS = {a["id"]: a for a in TABLE["actions"]}
SHIPPED = {key: a["id"] for a in TABLE["actions"] for key in [a.get("key") or a.get("shipped"), *a.get("also", [])] if key}
MODS = ("SUPER", "CTRL", "ALT", "SHIFT")


def names():
    """{156: "XF86Launch1"} from xkeyboard-config: the names Hyprland uses"""
    try:
        codes = dict(re.findall(r"<(\w+)>\s*=\s*(\d+);", (XKB / "keycodes/evdev").read_text()))
        section = re.search(r'xkb_symbols "evdev" \{(.*?)\n\};', (XKB / "symbols/inet").read_text(), re.S).group(1)
        found = {int(codes[k]): s for k, s in re.findall(r"key\s*<(\w+)>\s*\{\s*\[\s*(\w+)", section) if k in codes}
    except (OSError, AttributeError):
        found = {}
    return {**found, 107: "Print"}


NAMES = names()


def clean(code):
    """One spelling for a key. ValueError if it is none"""
    *mods, key = [p.strip() for p in str(code).split("+")]
    mods = [m.upper() for m in mods]
    number = re.fullmatch(r"code:(\d{1,3})", key)
    if number:
        key = NAMES.get(int(number.group(1)), key)
    if not re.fullmatch(r"code:\d{1,3}|\w{1,40}", key) or any(m not in MODS for m in mods):
        raise ValueError(f"not a key: {code}")
    return " + ".join([m for m in MODS if m in mods] + [key])


def job(data, deep=True):
    """Only what we know, and nothing else; ValueError for the rest"""
    kind = data.get("do") if isinstance(data, dict) else None
    if kind == "nothing":
        return {"do": kind}
    if kind == "action" and data.get("id") in ACTIONS:
        return {"do": kind, "id": data["id"]}
    if kind == "program" and re.fullmatch(r"[\w.@+ -]{1,200}", str(data.get("app", ""))):
        return {"do": kind, "app": data["app"], "name": str(data.get("name", ""))[:100]}
    if kind == "keys":
        return {"do": kind, "keys": clean(data.get("keys", ""))}
    if kind == "text" and 0 < len(str(data.get("text", ""))) <= 2000:
        return {"do": kind, "text": str(data["text"]).replace("\0", "")}
    if kind == "wait" and not deep:
        return {"do": kind, "ms": max(30, min(5000, int(data.get("ms", 100))))}
    if kind == "macro" and deep and isinstance(data.get("steps"), list) and 0 < len(data["steps"]) <= 20:
        return {"do": kind, "steps": [job(s, False) for s in data["steps"]]}
    raise ValueError("not something a key can do")


def hypr(*args):
    return hooks.asked(["hyprctl", *args], 5)[1]


def kernel_keyboards():
    """{ name as Hyprland writes it: { name, usb, internal } } of all that sends keys, also a mouse or a pad with a few"""
    root = os.environ.get("MUDA_DEVICES_ROOT", "")
    found = {}
    try:
        blocks = pathlib.Path(root + "/proc/bus/input/devices").read_text(errors="replace").split("\n\n")
    except OSError:
        blocks = []
    for block in blocks:
        name = re.search(r'^N: Name="(.*)"$', block, re.M)
        ids = re.search(r"^I: Bus=(\w+) Vendor=(\w+) Product=(\w+)", block, re.M)
        if name and ids and re.search(r"^H: .*\bkbd\b", block, re.M):
            found[re.sub(r"\s", "-", name[1].lower())] = {"name": name[1], "usb": f"{ids[2]}:{ids[3]}", "internal": ids[1] == "0011"}
    return found


def plugged():
    """{ board: { name, internal, names: [as Hyprland calls it] } }: the parts of one keyboard are together"""
    kernel = kernel_keyboards()
    try:
        known = [k["name"] for k in json.loads(hypr("-j", "devices"))["keyboards"]]
    except (ValueError, KeyError):
        known = []
    if os.environ.get("MUDA_DEVICES_ROOT"):  # a made-up computer
        known += [n for n in kernel if n not in known]
    boards = {}
    for name in known:
        # Buttons of the case and keyboards that programs make
        if re.search(r"power-button|sleep-button|lid-switch|video-bus|hotkeys|virtual-keyboard|ydotool|lan-mouse|pc-speaker", name):
            continue
        base = re.sub(r"-\d$", "", name)
        k = kernel.get(name) or kernel.get(base) or {}
        usb = k.get("usb", "")
        board = usb if usb and not usb.startswith("0000") and not k["internal"] else "name:" + base
        b = boards.setdefault(board, {"name": k.get("name") or name, "internal": k.get("internal", False), "names": []})
        b["names"].append(name)
        if len(k.get("name", b["name"])) < len(b["name"]):  # "X" and not "X Consumer Control"
            b["name"] = k["name"]
    return boards


def every_name(board):
    """Hyprland adds -1, -2 when a name is taken, not always the same one"""
    out = []
    for name in board["names"]:
        base = re.sub(r"-\d$", "", name)
        out += [name, base, *(f"{base}-{i}" for i in range(1, 4))]
    return list(dict.fromkeys(out))


def table():
    """What the drivers know: [{ code, name, on, job, place, by, driver }], most specific first"""
    out, seen = [], set()
    for driver in devices.drivers() if devices else []:
        for k in driver["data"].get("keys") or []:
            if isinstance(k, dict) and "code" not in k and k.get("event"):
                continue  # the kernel acts and sends nothing
            try:
                code, on = clean(k["code"]), str(k.get("on") or "")
                also = [clean(other) for other in k.get("also", [])]
                action = {"do": "action", "id": k["action"]} if k.get("action") in ACTIONS else None
                entry = {"code": code, "name": str(k["name"])[:60], "on": on, "job": action, "place": k.get("place", ""),
                         "by": k.get("by", ""), "event": k.get("event", ""), "driver": "" if driver["id"] == "generic" else driver["name"], "own": driver.get("source") == "user"}
            except (KeyError, ValueError, TypeError) as trouble:
                print(f"device-keys: {driver.get('id')}: {trouble}", file=sys.stderr)
                continue
            for one in [entry, *({**entry, "code": other, "same": code} for other in also)]:
                if (one["code"], on) not in seen:
                    seen.add((one["code"], on))
                    out.append(one)
    for code, name in TABLE["usual"]:
        if not any(e["code"] == code for e in out):
            out.append({"code": code, "name": name, "on": "", "job": None, "place": "usual", "by": "", "event": "", "driver": "", "own": False})
    return out


def folded(jobs, same):
    """A key that sends several codes has one job, under its first code"""
    return {**{same[c]: j for c, j in jobs.items() if c in same}, **{c: j for c, j in jobs.items() if c not in same}}


def look():
    kept = {"format": 1, "presets": True, "jobs": {}, "boards": {}, "layouts": {}, **KEPT.read()}
    now = plugged()
    boards = {**{b: {**v, "away": True} for b, v in kept["boards"].items()}, **now}
    known = table()
    same = {e["code"]: e["same"] for e in known if "same" in e}
    presets = kept["presets"]
    # Shortcuts the user moved onto one of these keys
    moved = {}
    shortcuts = hooks.read_json(STATE / "keys.json") or {}
    shortcuts.pop("format", None)
    programs = shortcuts.pop("programs", None)
    started = [(app, about.get("key")) for app, about in programs.items() if isinstance(about, dict)] if isinstance(programs, dict) else []
    for name, key in [*shortcuts.items(), *started]:
        try:
            moved[clean(key)] = name
        except ValueError:
            pass

    def shipped(code):
        return {"do": "action", "id": SHIPPED[code]} if code in SHIPPED else None

    keys, binds, take = [], [], {}
    mine = kept["jobs"] = {board: folded(jobs, same) for board, jobs in kept["jobs"].items() if isinstance(jobs, dict)}
    everywhere = mine.get("all", {})
    codes = dict.fromkeys([e["code"] for e in known] + [c for jobs in mine.values() for c in jobs])
    for code in codes:
        rows = [e for e in known if e["code"] == code]
        first = same.get(code, code)
        general = next((e for e in rows if not e["on"]), None)
        # by board: the user's for it, the user's for all, the driver's for it, the driver's for all, as shipped
        usual = (general["job"] if general and presets else None) or shipped(code)
        base = everywhere.get(first) or usual
        special = {}
        for e in rows:
            if e["on"]:
                special[e["on"]] = everywhere.get(first) or (e["job"] if presets else None) or base
        special |= {b: jobs[first] for b, jobs in mine.items() if b != "all" and first in jobs}
        kernel = any(e["by"] == "kernel" for e in rows)

        for board in ["", *dict.fromkeys([*special, *(e["on"] for e in rows if e["on"])])]:
            if code in same or (board == "" and not general and code not in everywhere):
                continue
            row = next((e for e in rows if e["on"] == board), general) or {}
            does = special.get(board, base) if board else base
            chosen = code in mine.get(board or "all", {})
            keys.append({
                "code": code, "board": board or "all", "name": row.get("name") or code, "place": row.get("place", ""), "by": row.get("by", ""), "event": row.get("event", ""),
                "driver": row.get("driver", ""), "own": row.get("own", False), "job": does, "chosen": chosen,
                "instead": SHIPPED[code] if chosen and code in SHIPPED and does != shipped(code) else "",
                "twin": moved.get(code, "")})

        if kernel:
            continue
        changed = base is not None and base != shipped(code)
        only = {b: j for b, j in special.items() if j and (changed or j != shipped(code)) and j != base and b in boards}
        others = [n for b in only for n in every_name(boards[b])]
        for b, j in only.items():
            binds.append({"key": code, "job": j, "only": every_name(boards[b])})
        if changed:
            binds.append({"key": code, "job": base, **({"except": others} if others else {})})
            take[code] = True
        elif others:
            take[code] = others

    own = [{"name": n, "layout": v["layout"], "variant": v["variant"]}
           for b, v in kept["layouts"].items() if b in boards for n in boards[b]["names"]]
    state = {"ok": True, "presets": presets, "keys": keys, "layouts": kept["layouts"], "ownLayout": [o["name"] for o in own],
             "boards": [{"id": b, "name": v["name"], "internal": v.get("internal", False), "away": v.get("away", False)} for b, v in boards.items()]}
    return kept, boards, state, {"format": 1, "binds": binds, "take": take, "layouts": own}


def done():
    _, _, state, binds = look()
    if (hooks.read_json(BINDS) or {}) != binds:
        hooks.write(BINDS, json.dumps(binds, ensure_ascii=False), private=True)
        hypr("eval", "if MUDA_KEYS then MUDA_KEYS.read() end")
    return state


def keep(change, board):
    kept, boards, _, _ = look()
    if board != "all" and board not in boards:
        raise ValueError("this keyboard is not there")
    change(kept)
    kept["jobs"] = {b: j for b, j in kept["jobs"].items() if j}
    # The names are needed when it is plugged in later
    used = {*kept["jobs"], *kept["layouts"]} - {"all"}
    kept["boards"] = {b: {k: boards[b].get(k) for k in ("name", "internal", "names")} for b in used if b in boards}
    KEPT.write(kept)


def own_key(board, code, name):
    """Into the user's device.json, or out of it when there is no name"""
    if not devices:
        raise ValueError("the device layer is missing")
    _, boards, _, _ = look()
    usb = board.lower() if re.fullmatch(r"[0-9a-fA-F]{4}:[0-9a-fA-F]{4}", board) else ""
    if not usb and board != "all" and not board.startswith("name:"):
        raise ValueError("unknown keyboard")
    if usb:  # its own file, so that it can be given to others
        path = devices.THEIRS / ("keyboard-" + usb.replace(":", "-")) / "device.json"
        data = devices.load(path) if path.exists() else {
            "format": 1, "id": path.parent.name, "name": boards.get(board, {}).get("name", usb), "level": "model", "tried": True, "match": [{"usb": usb}]}
    else:
        path = devices.user_device(create=True)
        data = devices.load(path)
    keys = [k for k in data.get("keys", []) if "code" not in k or clean(k["code"]) != code]
    if name:
        keys.append({"name": name[:60], "code": code, **({"on": usb} if usb else {})})
    devices.save(path, {**data, "keys": keys})


def main(args):
    verb, rest = args[0], args[1:]
    if verb == "set":
        board, code, what = rest[0], clean(rest[1]), job(json.loads(rest[2]))
        letter = re.fullmatch(r"code:(\d+)", code)
        if board == "all" and letter and 9 <= int(letter.group(1)) <= 119:
            raise ValueError("this key is needed for writing: choose one keyboard for it")
        keep(lambda k: k["jobs"].setdefault(board, {}).update({code: what}), board)
    elif verb == "reset":
        keep(lambda k: k["jobs"].get(rest[0], {}).pop(clean(rest[1]), None) if rest[1:] else k["jobs"].pop(rest[0], None), rest[0])
    elif verb == "layout":
        board, text = rest[0], (rest[1:] or [""])[0]
        if text and not re.fullmatch(r"[\w-]+(:[\w-]*)?", text) or board == "all":
            raise ValueError("bad layout")
        layout, _, variant = text.partition(":")
        keep(lambda k: k["layouts"].update({board: {"layout": layout, "variant": variant}}) if text else k["layouts"].pop(board, None), board)
    elif verb == "presets":
        keep(lambda k: k.update(presets=rest[0] == "on"), "all")
    elif verb == "add":
        own_key(rest[0], clean(rest[1]), rest[2].strip() or clean(rest[1]))
    elif verb == "remove":
        own_key(rest[0], clean(rest[1]), "")
        if rest[0] == "all" or rest[0] in look()[1]:
            keep(lambda k: k["jobs"].get(rest[0], {}).pop(clean(rest[1]), None), rest[0])
    elif verb == "name":  # what the window saw: which key is it?
        came = rest[1] if rest[1:] else ""
        board = next((b for b, v in plugged().items() if came in v["names"]), "all")
        return {"ok": True, "code": clean(rest[0]), "board": board}
    elif verb != "status":
        raise ValueError("unknown: " + verb)
    return done()


if __name__ == "__main__":
    try:
        print(json.dumps(main(sys.argv[1:] or ["status"]), ensure_ascii=False))
    except Exception as error:  # the page says it
        print(json.dumps({"ok": False, "error": str(error)}, ensure_ascii=False))
        sys.exit(1)
