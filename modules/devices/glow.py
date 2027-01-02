# SPDX-License-Identifier: GPL-3.0-or-later
"""Draws the effects of effects/ and ~/.config/muda/devices/effects/ for the lights and for the picture on the page.

An effect knows a place (0 to 1), the time, its settings and colours; a driver knows how a picture gets to the device;
only this file knows both. It sleeps while nothing moves. stdin, a line of JSON each:
  { "lights": [{ id, drive, scale, look: { effect, colors, zones, settings, speed } }], "show": page is open,
    "react": { keys, heat }, "again": send everything once more }
  { "bar": 0.4, "color": "#..." }     volume or brightness, for a moment
  { "job": "#..." }                   a job has ended
stdout: { "frame": { id: "rrggbb..." } } while the page is open, { "failed": id, "error" }, { "keys": "why they cannot be read" }
"""

import contextlib
import importlib.util
import json
import os
import pathlib
import re
import select
import struct
import sys
import time

OURS = pathlib.Path(__file__).resolve().parent / "effects"
sys.path.insert(0, str(OURS))

SHOW_FPS, HEAT_SECONDS, HEAT_FROM, HEAT_TO = 20, 3, 40, 95
KEY_GLOW, BAR, JOB = 0.7, 1.6, 2.4  # seconds
SPEEDS = {"low": 0.5, "med": 1, "high": 2}
EVENT = struct.Struct("llHHi")

# A keyboard as most laptops have it: key code of Linux and width, row by row, 15 wide
BOARD = (((1, 1), *((c, 1) for c in range(59, 69)), (87, 1), (88, 1), (99, 1), (111, 1)),
         ((41, 1), *((c, 1) for c in range(2, 14)), (14, 2)),
         ((15, 1.5), *((c, 1) for c in range(16, 28)), (43, 1.5)),
         ((58, 1.75), *((c, 1) for c in range(30, 41)), (28, 2.25)),
         ((42, 2.25), *((c, 1) for c in range(44, 54)), (54, 1.75), (103, 1)),
         ((29, 1.25), (464, 1), (125, 1.25), (56, 1), (57, 5.5), (100, 1), (97, 1), (105, 1), (108, 1), (106, 1)))


def boxes():
    out = {}
    for row, keys in enumerate(BOARD):
        x = 0
        for code, width in keys:
            out[code] = [x / 15, row / len(BOARD), width / 15, 1 / len(BOARD)]
            x += width
    return out


# --- Effects

def effects(theirs):
    """{ id: module }. A broken file is left out with a word on stderr"""
    out = {}
    for folder in (OURS, theirs):
        for path in sorted(folder.glob("*.py")):
            if path.stem == "kit" or not re.fullmatch(r"[a-z0-9-]{1,40}", path.stem):
                continue
            try:
                spec = importlib.util.spec_from_file_location("effect_" + path.stem.replace("-", "_"), path)
                module = importlib.util.module_from_spec(spec)
                spec.loader.exec_module(module)
                colour(module.light(0.5, 0.5, 1.0, usual(module), [(1, 1, 1), (0, 0, 0)]))
                out[path.stem] = module
            except Exception as problem:  # noqa: BLE001  whatever somebody wrote
                print(f"{path}: {problem!r}", file=sys.stderr)
    return out


def usual(module):
    return {k: s["value"] for k, s in getattr(module, "SETTINGS", {}).items()}


def told(name, module):
    """What a page needs to know about it"""
    return {"id": name, "name": str(getattr(module, "NAME", name)), "colors": int(getattr(module, "COLORS", 1)), "wide": bool(getattr(module, "WIDE", False)),
            "usual": list(getattr(module, "USUAL", [])),
            "settings": [{"id": k, "name": s.get("name", k), "min": s.get("min", 0), "max": s.get("max", 1), "value": s["value"],
                          "choices": [{"value": c[0], "name": c[1]} for c in s.get("choices", [])]} for k, s in getattr(module, "SETTINGS", {}).items()]}


TO_LINEAR = tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in (i / 255 for i in range(256)))
TO_SRGB = tuple((12.92 * v if v <= 0.0031308 else 1.055 * v ** (1 / 2.4) - 0.055) * 255 for v in (i / 1024 for i in range(1025)))


def linear(hexed):
    hexed = re.sub(r"^#(..)?(?=.{6}$)", "", str(hexed))
    try:
        return (TO_LINEAR[int(hexed[0:2], 16)], TO_LINEAR[int(hexed[2:4], 16)], TO_LINEAR[int(hexed[4:6], 16)])
    except ValueError:
        return (0.0, 0.0, 0.0)


def colour(value, scale=1.0):
    """0 to 255 each, as a screen has them"""
    r, g, b = value
    ri = 0 if r <= 0.0 else 1024 if r >= 1.0 else int(r * 1024 + 0.5)
    gi = 0 if g <= 0.0 else 1024 if g >= 1.0 else int(g * 1024 + 0.5)
    bi = 0 if b <= 0.0 else 1024 if b >= 1.0 else int(b * 1024 + 0.5)
    return (round(TO_SRGB[ri] * scale), round(TO_SRGB[gi] * scale), round(TO_SRGB[bi] * scale))


# --- Typed keys

class Keys:
    """Only where a key was pressed, never which: the code is turned into a place at once and forgotten"""

    def __init__(self, files, root):
        self.places = {code: (x + w / 2, y + h / 2) for code, (x, y, w, h) in boxes().items()}
        self.open, self.why = {}, "No keyboard was found"
        for path in files.places("/sys/class/input/event*/device/capabilities/key"):
            low = files.text(path).split()[-1:]
            if not low or int(low[0], 16) >> 16 & 0x3FF != 0x3FF:  # Q to P
                continue
            with contextlib.suppress(OSError):
                fd = os.open(f"{root}/dev/input/{path.split('/')[-4]}", os.O_RDONLY | os.O_NONBLOCK)
                self.open[fd] = b""
            if not self.open:
                self.why = "This user may not see that keys are pressed. Members of the group input may; programs of such a user can then read every key"
        self.why = "" if self.open else self.why

    def read(self, fd):
        try:
            data = os.read(fd, EVENT.size * 64)
        except BlockingIOError:
            return []
        except OSError:
            data = b""
        if not data:  # unplugged
            os.close(fd)
            del self.open[fd]
            return []
        return [self.places[code] for *_, kind, code, value in EVENT.iter_unpack(data[:len(data) // EVENT.size * EVENT.size])
                if kind == 1 and value == 1 and code in self.places]

    def close(self):
        for fd in self.open:
            os.close(fd)
        self.open = {}


# --- The engine

class Glow:
    def __init__(self, engine):
        self.engine, self.files = engine, engine.files
        self.effects = effects(engine.THEIRS / "effects")
        self.known, self.lines = {}, {}
        self.wanted, self.shown, self.sent, self.due = [], {}, {}, {}
        self.show, self.react = False, {}
        self.keys, self.heat, self.heat_at = None, None, 0
        self.pressed, self.bar, self.job = [], None, None
        self.start = time.monotonic()

    def tell(self, **what):
        print(json.dumps(what, separators=(",", ":")), flush=True)

    def take(self, said, now):
        if "bar" in said:
            self.bar = (min(1.0, max(0.0, float(said["bar"]))), linear(said.get("color", "#ffffff")), now)
        if "job" in said:
            self.job = (linear(said["job"]), now)
        if said.get("again"):
            self.sent, self.due = {}, {}
        if "lights" not in said:
            return
        before = {w["id"] for w in self.wanted if w.get("drive")}
        self.wanted, self.show, self.react = said["lights"], bool(said.get("show")), said.get("react") or {}
        for name in before - {w["id"] for w in self.wanted if w.get("drive")}:
            self.leave(name)
        if any(w["id"] not in self.known for w in self.wanted):
            self.known = {light["id"]: light for light in self.engine.lights(self.engine.drivers())}
        for want in self.wanted:
            want["base"] = self.prepare(want)
        if self.react.get("keys") and self.keys is None:
            self.keys = Keys(self.files, self.engine.ROOT)
            self.tell(keys=self.keys.why)
        elif not self.react.get("keys") and self.keys is not None:
            self.keys.close()
            self.keys, self.pressed = None, []
        self.shown, self.due = {}, {}

    def leave(self, name):
        self.sent.pop(name, None)
        line = self.lines.pop(name, None)
        if line:
            line.close()

    def prepare(self, want):
        """Everything of one light that does not change with the time"""
        look, light = want["look"], self.known.get(want["id"])
        module = self.effects.get(look.get("effect"))
        if light is None or module is None:
            return None
        settings = usual(module)
        if "speed" in settings and look.get("speed") in SPEEDS:
            settings["speed"] = SPEEDS[look["speed"]]
        settings.update({k: v for k, v in (look.get("settings") or {}).items() if k in settings and type(v) in (int, float, str)})
        colours = [linear(c) for c in look.get("colors") or ["#ffffff"]]
        colours = colours if len(colours) > 1 else [*colours, (0.0, 0.0, 0.0)]
        zones = look.get("zones") or {}
        places = [(p["box"][0] + p["box"][2] / 2, p["box"][1] + p["box"][3] / 2, [linear(zones[p["id"]]), *colours[1:]] if p["id"] in zones else colours)
                  for p in light["places"]] or [(0.5, 0.5, colours)]
        return {"module": module, "settings": settings, "places": places, "still": bool(getattr(module, "STILL", False)),
                "wide": max(0.09, 0.6 * light["places"][0]["box"][2]) if light["places"] else 1}

    def moving(self, now):
        """Something that ends by itself is still to be seen"""
        self.pressed = [p for p in self.pressed if now - p[2] < KEY_GLOW]
        self.bar = self.bar if self.bar and now - self.bar[2] < BAR else None
        self.job = self.job if self.job and now - self.job[1] < JOB else None
        return bool(self.pressed or self.bar or self.job)

    def draw(self, base, now):
        out = []
        run = 0 if base["still"] else now - self.start
        for x, y, colours in base["places"]:
            value = base["module"].light(x, y, run, base["settings"], colours)
            if self.react.get("heat") and self.heat is not None and x <= max(0.05, self.heat):
                value = (self.heat ** 0.7, 0.25 * (1 - self.heat), 1.0 * (1 - self.heat) ** 2)
            for px, py, since in self.pressed:
                near = max(0.0, 1 - ((x - px) ** 2 + ((y - py) * 0.4) ** 2) ** 0.5 / base["wide"] / 1.2) if len(base["places"]) > 1 else 1
                part = near * (1 - (now - since) / KEY_GLOW)
                value = tuple(v + (1 - v) * part for v in value)
            if self.bar:
                level, tint, _ = self.bar
                value = tint if x <= level and level > 0 else tuple(v * 0.08 for v in value)
            if self.job:
                tint, since = self.job
                part = min(1.0, (JOB - now + since) / 0.6) * (0.55 + 0.45 * abs(1 - (now - since) * 1.6 % 2))
                value = tuple(v + (t - v) * part for v, t in zip(value, tint))
            out.append(value)
        return out

    def step(self, now):
        """Draws what is due. How long to sleep, None: until somebody says something"""
        heat = self.react.get("heat") and any(w["base"] for w in self.wanted)
        if heat and now >= self.heat_at:
            degrees = next((t["degrees"] for t in self.engine.fan_speeds()["temps"]), None)
            self.heat = None if degrees is None else round(min(1.0, max(0.0, (degrees - HEAT_FROM) / (HEAT_TO - HEAT_FROM))), 2)
            self.heat_at = now + HEAT_SECONDS
            self.due = {}
        passing, waits, picture = self.moving(now), [], {}
        for want in self.wanted:
            name, base = want["id"], want["base"]
            if not base or not (want.get("drive") or self.show):
                continue
            moves = passing or not base["still"]
            if name not in self.due or now >= self.due[name]:
                try:
                    frame = self.draw(base, now)
                    spec = self.known[name].get("_frames") or {}
                    fps = min(SHOW_FPS, float(spec.get("fps", 10))) if want.get("drive") else SHOW_FPS
                    if want.get("drive"):
                        self.send(want, spec, frame)
                    if self.show:
                        seen = "".join("%02x%02x%02x" % colour(c) for c in frame)
                        if self.shown.get(name) != seen:
                            self.shown[name] = picture[name] = seen
                    self.due[name] = now + 1 / fps if moves else float("inf")
                except Exception as problem:  # noqa: BLE001  an effect somebody wrote, or the device
                    want["base"] = None
                    self.leave(name)
                    self.tell(failed=name, error=str(problem) or repr(problem))
                    continue
            waits.append(self.due[name] - now)
        if picture:
            self.tell(frame=picture)
        if heat:
            waits.append(self.heat_at - now)
        soonest = min(waits, default=float("inf"))
        return None if soonest == float("inf") else max(0.0, soonest)

    def send(self, want, spec, frame):
        name = want["id"]
        scale = min(1.0, max(0.0, float(want.get("scale", 1))))
        out = [colour(c, scale) for c in frame]
        if self.sent.get(name) == out:
            return
        if name not in self.lines:
            way = self.engine.fill(spec, self.known[name]["_words"])
            self.lines[name] = self.engine.backend(way).frames(way)
        self.lines[name].send(out)
        self.sent[name] = out

    def end(self):
        """The desktop is gone: the device keeps a colour that stands still"""
        for want in self.wanted:
            if want["id"] in self.lines:
                still_already = bool(want.get("base") and want["base"].get("still"))
                look = want["look"]
                self.leave(want["id"])
                if still_already:
                    continue
                with contextlib.suppress(Exception):
                    still = {"effect": "static", "color": (look.get("colors") or ["#ffffff"])[0], "zones": look.get("zones"), "level": 100 * float(want.get("scale", 1))}
                    self.engine.set_light(self.engine.find_light(want["id"]), still, keep_level=True)

    def run(self):
        rest = b""
        try:
            while True:
                now = time.monotonic()
                wait = self.step(now)
                watched = [0, *(self.keys.open if self.keys else [])]
                idle = wait is None and self.wanted and not self.show and len(watched) == 1
                ready, _, _ = select.select(watched, [], [], 3.0 if idle else wait)
                if idle and not ready:
                    return
                now = time.monotonic()
                for fd in ready:
                    if fd:
                        places = self.keys.read(fd) if self.keys else []
                        self.pressed = [*self.pressed, *((x, y, now) for x, y in places)][-12:]
                        self.wake(places)
                        continue
                    part = os.read(0, 65536)
                    if not part:
                        return
                    *lines, rest = (rest + part).split(b"\n")
                    for line in filter(None, lines):
                        with contextlib.suppress(ValueError, TypeError, KeyError):
                            self.take(json.loads(line), now)
                            self.wake(True)
        finally:
            self.end()

    def wake(self, why):
        """Draw soon, but not more often than the device may get pictures"""
        if why:
            soon = time.monotonic() + 0.1
            self.due = {name: min(at, soon) for name, at in self.due.items()}
