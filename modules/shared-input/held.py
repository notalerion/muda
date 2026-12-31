# SPDX-License-Identifier: GPL-3.0-or-later
# From: modules/shared-input/companion.py, its part of this subject
"""While the pointer is on the other computer: held keys are let go and our shortcuts rest."""

import array
import fcntl
import glob
import json
import os
import re
import time

import config

SUBMAP = "sharedinput"
BEGIN_RE = re.compile(
    r"lan_mouse::service\]\s+entering client\s+\d+(?:\s+\.\.\.|\s+\([^\n)]*\)\s+at\s+(?:left|right|top|bottom))\s*$"
)
END_RE = re.compile(
    r"lan_mouse::capture\]\s+sending Leave event to client\s+\d+\s*$|lan_mouse::capture\]\s+releasing capture:\s+.+$"
)
PORTAL_BEGIN_RE = re.compile(r"\[input-capture\] activate, activationId\b")
PORTAL_END_RE = re.compile(r"\[input-capture\] (New Release request|New Disable request|Session \S+ destroyed)")
PORTAL_ANY_RE = re.compile(r"\[input-capture\]")
LM_PORTAL_START_RE = re.compile(r"using capture backend: input-capture-portal")
LAYER_RE = re.compile(r"input_capture::layer_shell|using capture backend: layer-shell")
ENTERED_RE = re.compile(r"lan_mouse::emulation\]\s+releasing capture: .*entered this device")
BARRIERS_RE = re.compile(r"\[input-capture\] New SetPointerBarriers request")
BARRIER_RE = re.compile(r"forwarding barrier \d+ as logical coords \[(\d+), (\d+)\] \[(\d+), (\d+)\]")
SLEEP_JUMP = 5.0
KEY_MAX = 0x2FF
COOLDOWN = 1.5
DEBOUNCE = 0.4
EDGE = 3
MARGIN = 24
NUDGE_DELAY = 0.1
MOVED = 40


def lua_string(value):
    """Escape a string literal safely for Hyprland's Lua dispatch parser."""
    out = ['"']
    for ch in str(value):
        code = ord(ch)
        if code < 32 or ch in ('"', "\\"):
            out.append("\\%03d" % code)
        else:
            out.append(ch)
    out.append('"')
    return "".join(out)


def codes_in_bitmap(buf):
    """Extract depressed keyboard evdev codes (1..0xff, excluding mouse BTN_* >= 0x100) from EVIOCGKEY bytes."""
    return [c for c in range(1, 0x100) if (c // 8) < len(buf) and (buf[c // 8] & (1 << (c % 8)))]


def held_codes():
    """Return sorted evdev keycodes currently held on local keyboards (or from SHARED_INPUT_GUARD_HELD in tests)."""
    fake = os.environ.get("SHARED_INPUT_GUARD_HELD")
    if fake:
        try:
            with open(fake, "r", encoding="utf-8") as f:
                return sorted({int(x) for x in f.read().split() if x.isdigit() and 1 <= int(x) < 0x100})
        except OSError:
            return []
    size = KEY_MAX // 8 + 1
    req = (2 << 30) | (size << 16) | (ord("E") << 8) | 0x18  # EVIOCGKEY(len)
    held = set()
    devs = sorted(set(glob.glob("/dev/input/by-path/*-kbd") + glob.glob("/dev/input/by-id/*-kbd")))
    for dev in devs:
        try:
            fd = os.open(dev, os.O_RDONLY | os.O_NONBLOCK)
        except OSError:
            continue
        try:
            buf = array.array("B", [0] * size)
            fcntl.ioctl(fd, req, buf, True)
            held.update(codes_in_bitmap(buf))
        except OSError:
            pass
        finally:
            os.close(fd)
    return sorted(held)


def u32_to_i32(val):
    v = int(val)
    return v - (1 << 32) if v >= (1 << 31) else v


def parse_monitors_json(raw_text):
    """Parse `hyprctl monitors -j` into logical (x, y, w, h) tuples, ignoring null/disabled/invalid outputs."""
    try:
        items = json.loads(raw_text)
    except (ValueError, TypeError):
        return []
    if not isinstance(items, list):
        return []
    out = []
    for m in items:
        if not isinstance(m, dict) or m.get("disabled") is True:
            continue
        try:
            sc = float(m.get("scale") or 1.0)
            if sc <= 0:
                sc = 1.0
            w = float(m["width"]) / sc
            h = float(m["height"]) / sc
            if w <= 0 or h <= 0:
                continue
            if int(m.get("transform") or 0) % 2:
                w, h = h, w
            out.append((float(m["x"]), float(m["y"]), w, h))
        except (KeyError, TypeError, ValueError):
            continue
    return out


def nudge_target(pos, barriers, mons, edge=EDGE, margin=MARGIN):
    """Compute an inward cursor position when parked on a portal barrier, clamped to the containing monitor."""
    if pos is None or not mons or not barriers:
        return None
    px, py = pos
    mon = next(((x, y, w, h) for x, y, w, h in mons if x <= px < x + w and y <= py < y + h), None)
    if mon is None:
        return None
    mx, my, mw, mh = mon
    cx, cy = mx + mw / 2.0, my + mh / 2.0
    max_x = max(int(mx), int(mx + mw - 1))
    max_y = max(int(my), int(my + mh - 1))
    for x1, y1, x2, y2 in barriers:
        if y1 == y2 and min(x1, x2) <= px <= max(x1, x2) and abs(py - y1) <= edge:
            ty = int(y1 + (margin if cy > y1 else -margin))
            tx = min(max(int(px), int(mx)), max_x)
            ty = min(max(ty, int(my)), max_y)
            return (tx, ty)
        if x1 == x2 and min(y1, y2) <= py <= max(y1, y2) and abs(px - x1) <= edge:
            tx = int(x1 + (margin if cx > x1 else -margin))
            tx = min(max(tx, int(mx)), max_x)
            ty = min(max(int(py), int(my)), max_y)
            return (tx, ty)
    return None


def boot_ahead():
    shift = 0.0
    shift_file = os.environ.get("SHARED_INPUT_GUARD_SLEEP_SHIFT")
    if shift_file:
        try:
            with open(shift_file, "r", encoding="utf-8") as fh:
                shift = float(fh.read().strip() or 0.0)
        except (OSError, ValueError):
            pass
    return time.clock_gettime(time.CLOCK_BOOTTIME) + shift - time.monotonic()


class Guard:
    """Event-driven input-capture guard: releases locally held keys on crossing and isolates Hyprland binds."""

    def __init__(self, dry=False, sh_fn=None, held_fn=None, boot_ahead_fn=None, state_file=None):
        self.dry = bool(dry or os.environ.get("SHARED_INPUT_GUARD_DRY_RUN") == "1")
        self.sh_fn = sh_fn or config.ask
        self.held_fn = held_fn or held_codes
        self.boot_ahead_fn = boot_ahead_fn or boot_ahead
        self.state_file = state_file or config.guard_state_path()
        self.reassert_interval = config.env_float("SHARED_INPUT_GUARD_REASSERT", 2.0)
        self.max_capture_s = config.env_float("SHARED_INPUT_GUARD_MAX_CAPTURE", 1800.0)

        self.captured = False
        self.prev_submap = None
        self.restore_target = "reset"
        self.since = None
        self.began = None
        self.last_reassert = 0.0
        self.lm_pid = None
        self.leave_pending = False
        self.cursor = None
        self.portal = False
        self.entered = None
        self.pending = None
        self.nudge_at = None
        self.barriers = []
        self.bounces = 0
        self.ahead_baseline = self.boot_ahead_fn()

    def current_submap(self):
        code, out = self.sh_fn(["hyprctl", "submap"], 3)
        return out.strip() if code == 0 else None

    def dispatch_submap(self, name):
        code, _ = self.sh_fn(["hyprctl", "dispatch", "hl.dsp.submap(%s)" % lua_string(name)], 3)
        return code == 0

    def cursor_pos(self):
        code, out = self.sh_fn(["hyprctl", "cursorpos"], 3)
        if code != 0:
            return None
        m = re.match(r"\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)", out)
        return (float(m.group(1)), float(m.group(2))) if m else None

    def monitors(self):
        code, out = self.sh_fn(["hyprctl", "monitors", "-j"], 3)
        return parse_monitors_json(out) if code == 0 else []

    def lan_mouse_pid(self):
        code, out = self.sh_fn(["systemctl", "--user", "show", "-p", "MainPID", "--value", config.LAN_UNIT], 3)
        if code != 0:
            return None
        try:
            return int(out.strip())
        except ValueError:
            return None

    def release_held(self):
        count = 0
        for code in self.held_fn():
            expr = 'hl.dsp.send_key_state({ mods = "", key = "code:%d", state = "up" })' % (code + 8)
            rc, _ = self.sh_fn(["hyprctl", "dispatch", expr], 3)
            if rc == 0:
                count += 1
        return count

    def record(self, submap=None):
        inside = SUBMAP if self.captured and not self.dry else None
        doc = {
            "captured": self.captured,
            "submap": inside if submap is None else submap,
            "since": self.since if self.captured else None,
            "dryRun": self.dry,
        }
        config.write_state(self.state_file, doc)

    def startup_cleanup(self):
        if not self.dry and self.current_submap() == SUBMAP:
            config.log("stale sharedinput submap at startup: resetting")
            self.prev_submap = None
            self.leave("startup reset")
        self.record()

    def owed(self):
        return (not self.captured) and self.leave_pending

    def next_deadline(self, now):
        """Seconds until next active guard check, or None when idle and not captured."""
        dues = []
        if self.pending is not None:
            dues.append(self.pending - now)
        if self.nudge_at is not None:
            dues.append(self.nudge_at - now)
        if self.captured or self.owed():
            dues.append(self.last_reassert + self.reassert_interval - now)
        return max(0.0, min(dues)) if dues else None

    def _enter_submap(self):
        if not self.dispatch_submap(SUBMAP) or self.current_submap() != SUBMAP:
            config.log("could not confirm sharedinput submap; will retry while captured")
            return False
        return True

    def begin(self, now):
        if self.captured:
            return
        self.captured = True
        self.since = int(time.time())
        self.began = now
        self.last_reassert = now
        self.leave_pending = False
        self.cursor = None
        self.ahead_baseline = self.boot_ahead_fn()
        if self.dry:
            config.log("capture begin (dry-run)")
            self.record()
            return
        released = self.release_held()
        self.lm_pid = self.lan_mouse_pid()
        sm = self.current_submap()
        self.prev_submap = None if sm in (None, "", "default", SUBMAP) else sm
        self._enter_submap()
        config.log("capture begin: submap %s%s" % (SUBMAP, (", released %d held key(s)" % released) if released else ""))
        self.record()

    def end(self, now, why="capture end"):
        self.pending = None
        if not self.captured:
            if self.owed():
                self.retry_leave(now)
            return
        self.captured = False
        self.last_reassert = now
        self.leave(why)

    def leave(self, why):
        if self.dry:
            config.log("%s (dry-run)" % why)
            self.record()
            return
        self.restore_target = self.prev_submap if self.prev_submap else "reset"
        self.prev_submap = None
        self.leave_pending = True
        self.retry_leave(time.monotonic())
        config.log("%s: submap %s%s" % (why, self.restore_target, " (retrying)" if self.leave_pending else ""))

    def retry_leave(self, now):
        self.last_reassert = now
        if self.dry:
            self.leave_pending = False
            self.record()
            return
        sm = self.current_submap()
        if sm == SUBMAP:
            self.dispatch_submap(self.restore_target)
            sm = self.current_submap()
        self.leave_pending = sm is None or sm == SUBMAP
        self.record(submap=sm or "")

    def _capture_started(self, now):
        self.nudge_at = None
        if self.entered is not None and now - self.entered < COOLDOWN and not self.captured:
            if self.pending is None:
                self.pending = now + DEBOUNCE
            return
        self.begin(now)

    def _capture_ended(self, now, why, force=False, nudge=True):
        was = self.captured
        if self.pending is not None:
            self.pending = None
            self.bounces += 1
            was = True
        self.end(now, why)
        if nudge and (was or force):
            self.nudge_at = now + NUDGE_DELAY

    def lines(self, texts, now):
        """Process a batch of journal lines; burst portal activate/release pairs collapse to their final state."""
        portal_pending = None
        portal_count = 0

        def flush_portal():
            nonlocal portal_pending, portal_count
            if portal_pending is None:
                return
            is_begin, count = portal_pending, portal_count
            portal_pending, portal_count = None, 0
            if is_begin:
                self._capture_started(now)
            else:
                self._capture_ended(now, "portal released capture", nudge=(count == 1))

        for text in texts:
            if PORTAL_BEGIN_RE.search(text) or PORTAL_END_RE.search(text):
                self.portal = True
                portal_pending = bool(PORTAL_BEGIN_RE.search(text))
                portal_count += 1
                continue
            flush_portal()
            self._single_line(text, now)
        flush_portal()

    def _single_line(self, text, now):
        if BARRIERS_RE.search(text):
            self.barriers = []
            return
        m = BARRIER_RE.search(text)
        if m:
            self.barriers.append(tuple(u32_to_i32(v) for v in m.groups()))
            return
        if ENTERED_RE.search(text):
            self.entered = now
            self._capture_ended(now, "remote peer entered this device", force=True)
        elif LM_PORTAL_START_RE.search(text) or LAYER_RE.search(text):
            self.portal = False
        elif PORTAL_ANY_RE.search(text):
            self.portal = True
        elif BEGIN_RE.search(text):
            if not self.portal:
                self._capture_started(now)
        elif END_RE.search(text):
            self._capture_ended(now, "capture end")

    def _nudge_cursor(self):
        if self.dry or not self.barriers:
            return
        target = nudge_target(self.cursor_pos(), self.barriers, self.monitors())
        if target is None:
            return
        self.sh_fn(["hyprctl", "dispatch", "hl.dsp.cursor.move({ x = %d, y = %d })" % target], 3)

    def _check_alive(self, now):
        if not self.captured:
            return False
        now_ahead = self.boot_ahead_fn()
        if now_ahead - self.ahead_baseline > SLEEP_JUMP:
            self.ahead_baseline = now_ahead
            self.end(now, "system resumed from suspend")
            return True
        self.ahead_baseline = now_ahead
        if self.began is not None and now - self.began >= self.max_capture_s:
            self.end(now, "capture duration cap reached")
            return True
        if self.dry:
            return False
        pid = self.lan_mouse_pid()
        if pid == 0:
            self.end(now, "lan-mouse stopped")
            return True
        if pid is not None and self.lm_pid and pid != self.lm_pid:
            self.end(now, "lan-mouse restarted")
            return True
        pos = self.cursor_pos()
        if (
            pos is not None
            and self.cursor is not None
            and max(abs(pos[0] - self.cursor[0]), abs(pos[1] - self.cursor[1])) > MOVED
        ):
            self.end(now, "local pointer moved while captured")
            return True
        if pos is not None:
            self.cursor = pos
        return False

    def tick(self, now):
        if self.pending is not None and now >= self.pending:
            self.pending = None
            self.begin(now)
        if self.nudge_at is not None and now >= self.nudge_at and not self.captured and self.pending is None:
            self.nudge_at = None
            self._nudge_cursor()
        if self.captured and now - self.last_reassert >= self.reassert_interval:
            self.last_reassert = now
            if not self._check_alive(now) and not self.dry and self.captured:
                sm = self.current_submap()
                if sm is not None and sm != SUBMAP:
                    self.prev_submap = None if sm in ("", "default") else sm
                    self._enter_submap()
                self.record()
        elif self.owed() and now - self.last_reassert >= self.reassert_interval:
            self.retry_leave(now)

    def reset(self, now=None):
        now = time.monotonic() if now is None else now
        self.pending = None
        self.nudge_at = None
        if self.captured:
            self.end(now, "reset requested")
        elif not self.dry:
            sm = self.current_submap()
            for _ in range(3):
                if sm != SUBMAP:
                    break
                self.dispatch_submap("reset")
                sm = self.current_submap()
            self.leave_pending = False
            self.record(submap=None if sm in (None, SUBMAP) else sm)
        else:
            self.leave_pending = False
            self.record(submap=None)
