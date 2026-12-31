# SPDX-License-Identifier: GPL-3.0-or-later
# From: modules/shared-input/companion.py, its part of this subject
"""Brings lan-mouse back after the portal or the compositor has restarted."""

import json
import os
import re
import socket
import time

import compositor
import config
import waits

EXIT_RE = re.compile(r"\binput (capture|emulation) exited\b")
PORTAL_INIT_RE = re.compile(r"\[input-capture\] init successful|\bStarted Portal service \(Hyprland implementation\)")
EMULATION_BACKEND_RE = re.compile(r"\busing emulation backend:\s*([A-Za-z0-9_-]+)", re.IGNORECASE)
X11_TARGET_RE = re.compile(r"\binput_emulation::x11\b", re.IGNORECASE)
LAN_MOUSE_LIFECYCLE_RE = re.compile(r"\b(?:Starting|Started|Stopping|Stopped)\s+lan-mouse\b", re.IGNORECASE)
REASON_X11_ON_WAYLAND = "x11 emulation backend selected in Wayland session"
ACTIVE_RE = re.compile(r"^\s*(?:id\s+)?(\d+)\b.*\bactive:\s*true\b")
PORTAL_PING_CMD = [
    "busctl",
    "--user",
    "--timeout=5",
    "call",
    "org.freedesktop.portal.Desktop",
    "/org/freedesktop/portal/desktop",
    "org.freedesktop.DBus.Peer",
    "Ping",
]


def _status_socket_path():
    return os.environ.get("SHARED_INPUT_REVIVE_SOCKET") or os.path.join(
        config.runtime_dir(), "lan-mouse-socket.sock"
    )


def disabled_parts(sock_path=None, wait=1.0):
    """Return subset of {'capture', 'emulation'} reported as Disabled on lan-mouse's frontend socket."""
    seen = {}
    buf = b""
    path = sock_path or _status_socket_path()
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
            s.settimeout(wait)
            s.connect(path)
            end = time.monotonic() + wait
            while len(seen) < 2 and time.monotonic() < end:
                chunk = s.recv(65536)
                if not chunk:
                    break
                buf += chunk
                while b"\n" in buf:
                    ln, buf = buf.split(b"\n", 1)
                    try:
                        doc = json.loads(ln)
                    except ValueError:
                        continue
                    if isinstance(doc, dict):
                        for key, part in (("CaptureStatus", "capture"), ("EmulationStatus", "emulation")):
                            if key in doc:
                                seen[part] = doc[key]
    except OSError:
        pass
    return {part for part, val in seen.items() if val == "Disabled"}


class Reviver:
    """Event-driven portal and session-bus recovery for lan-mouse capture/emulation (no sleeping)."""

    def __init__(
        self,
        now=0.0,
        settle=None,
        backoff=None,
        backoff_max=None,
        restart_max=None,
        portal_settle=None,
        pause=None,
        grace=None,
        sh_fn=None,
        disabled_fn=None,
        state_file=None,
        compositor_fn=None,
        wayland_fn=None,
        initial_signature=None,
    ):
        def seconds(given, name, usual):
            return config.env_float("SHARED_INPUT_REVIVE_" + name, usual) if given is None else float(given)

        self.settle = seconds(settle, "SETTLE", 20)
        self.first = seconds(backoff, "BACKOFF", 5)
        self.cap = seconds(backoff_max, "BACKOFF_MAX", 60)
        self.restart_cap = seconds(restart_max, "RESTART_MAX", 300)
        self.portal_settle = seconds(portal_settle, "PORTAL_SETTLE", 3)
        self.pause = seconds(pause, "PAUSE", 1)
        grace = seconds(grace, "GRACE", 10)
        self.startup_check_at = now + grace if grace >= 0 else None

        self.sh_fn = sh_fn or config.ask
        self.disabled_fn = disabled_fn or disabled_parts
        self.state_file = state_file or os.path.join(config.runtime_dir(), "muda-shared-input-revive.json")
        self._explicit_compositor_fn = compositor_fn is not None
        self.compositor_fn = compositor_fn or (lambda: compositor.compositor_status(use_systemctl=False))
        self.wayland_fn = wayland_fn or compositor.is_wayland_session

        self.session_signature = (
            initial_signature
            if initial_signature is not None
            else (os.environ.get("HYPRLAND_INSTANCE_SIGNATURE") or "").strip() or None
        )
        self.pending_signature = None
        self.emulation_backend = None
        self.restart_reasons = set()
        self.session = waits.Again(self.first, self.cap)
        self.compositor_waiting_said = False

        self.pending = {}
        self.revived = {}
        self.parts = waits.Again(self.first, self.cap)
        self.waiting_said = False
        self.last_restart = None
        self.restart_delay = self.first
        self._load_restart_state(now)

        self.cycle = waits.Again(self.first, self.cap)
        self.activate_due = None
        self.deactivated = []
        self.owed = []

    def _healthy_window(self):
        return max(self.restart_cap, self.restart_delay * 2.0)

    def _load_restart_state(self, now):
        doc = config.read_json(self.state_file) or {}
        last, delay = doc.get("last_restart"), doc.get("restart_delay")
        if type(last) not in (int, float) or type(delay) not in (int, float):
            return
        if 0.0 <= now - last < max(self.restart_cap, delay * 2.0):
            self.last_restart = float(last)
            self.restart_delay = min(self.restart_cap, max(self.first, float(delay)))

    def _save_restart_state(self):
        config.write_state(self.state_file, {"last_restart": self.last_restart, "restart_delay": self.restart_delay})

    def portal_ready(self):
        return self.sh_fn(PORTAL_PING_CMD, 5)[0] == 0

    def active_clients(self):
        code, out = self.sh_fn(["lan-mouse", "cli", "list"], 10)
        if code != 0:
            return None
        return [m.group(1) for m in map(ACTIVE_RE.match, out.splitlines()) if m]

    def _compositor_required(self):
        return bool(
            self._explicit_compositor_fn
            or self.restart_reasons
            or self.session_signature
            or self.wayland_fn()
        )

    def request_restart(self, reason, now, new_sig=None):
        if reason not in self.restart_reasons:
            config.log("scheduling %s restart: %s" % (config.LAN_UNIT, reason))
        self.restart_reasons.add(reason)
        if new_sig:
            self.pending_signature = new_sig
        self.session.clear()
        if self.parts.due is None or now < self.parts.due:
            self.parts.clear()
            self.parts.due = now

    def other_session(self, status, now):
        sig = status.get("signature")
        if self.session_signature is None:
            self.session_signature = sig
        if not sig or sig == self.session_signature:
            return False
        self.request_restart("HYPRLAND_INSTANCE_SIGNATURE changed (%s -> %s)" % (self.session_signature, sig), now, new_sig=sig)
        return True

    def check_session(self, now):
        """Check whether HYPRLAND_INSTANCE_SIGNATURE changed or the current compositor socket went away."""
        if not self._compositor_required():
            return False
        status = self.compositor_fn()
        if status.get("ok"):
            self.compositor_waiting_said = False
            self.session.clear()
            return self.other_session(status, now)
        # why: a compositor that starts again answers only moments after its folder is there
        if self.session_signature and not self.restart_reasons and self.session.due is None:
            self.session.fail(now)
        return False

    def line(self, text, now):
        if LAN_MOUSE_LIFECYCLE_RE.search(text):
            self.emulation_backend = None
            self.restart_reasons.discard(REASON_X11_ON_WAYLAND)

        em = EMULATION_BACKEND_RE.search(text)
        backend = em.group(1).lower() if em else ("x11" if X11_TARGET_RE.search(text) else None)
        if backend is not None:
            self.emulation_backend = backend
            if backend == "x11" and self.wayland_fn():
                self.request_restart(REASON_X11_ON_WAYLAND, now)
            elif backend != "x11" and REASON_X11_ON_WAYLAND in self.restart_reasons:
                self.restart_reasons.discard(REASON_X11_ON_WAYLAND)
                if not self.restart_reasons and not self.pending:
                    self.parts.due = None

        m = EXIT_RE.search(text)
        if m:
            self.check_session(now)
            self.exited(m.group(1), now)
        elif PORTAL_INIT_RE.search(text):
            if not self.check_session(now):
                self.portal_restarted(now)

    def portal_restarted(self, now):
        if self.cycle.due is None and self.activate_due is None:
            config.log("portal restarted: active lan-mouse clients will be cycled")
        self.cycle.clear()
        self.cycle.due = now + self.portal_settle

    def exited(self, part, now):
        again = part in self.revived and now - self.revived[part] <= self.settle
        config.log("%s exited%s" % (part, " again right after re-enable" if again else ""))
        self.pending[part] = bool(self.pending.get(part) or again)
        if self.parts.due is None:
            self.parts.clear()
            self.parts.due = now + (self.first if self.pending[part] else 0.0)

    def force_wake(self, now):
        for again in (self.parts, self.cycle, self.session):
            if again.due is not None:
                again.due = now

    def next_deadline(self, now):
        due = waits.soonest(self.startup_check_at, self.activate_due, self.parts.due, self.cycle.due, self.session.due)
        return None if due is None else max(0.0, due - now)

    def tick(self, now):
        if self.session.due is not None and now >= self.session.due:
            self.session.due = None
            self.check_session(now)

        if self.startup_check_at is not None and now >= self.startup_check_at:
            self.startup_check_at = None
            self.check_session(now)
            for part in sorted(self.disabled_fn() - set(self.pending)):
                config.log("%s was already disabled at startup" % part)
                self.exited(part, now)

        if self._tick_parts(now) == "restart":
            if not self.owed and not self.deactivated:
                self.cycle.due = None
                self.activate_due = None
            return "restart"
        self._tick_portal(now)
        return None

    def _do_service_restart(self, now, why_label, comp_status=None):
        if self.last_restart is not None and now - self.last_restart >= self._healthy_window():
            self.last_restart = None
            self.restart_delay = self.first

        if self.last_restart is not None:
            earliest = self.last_restart + self.restart_delay
            if now < earliest:
                self.parts.due = earliest
                return None

        next_delay = self.first if self.last_restart is None else min(self.restart_cap, self.restart_delay * 2.0)
        prev_last, prev_delay = self.last_restart, self.restart_delay
        self.last_restart = now
        self.restart_delay = next_delay
        self._save_restart_state()

        if self.sh_fn(["systemctl", "--user", "--no-block", "restart", config.LAN_UNIT], 10)[0] == 0:
            config.log("restarting %s (%s)" % (config.LAN_UNIT, why_label))
            new_sig = (comp_status or {}).get("signature") or self.pending_signature
            if new_sig:
                self.session_signature = new_sig
            self.pending_signature = None
            self.restart_reasons.clear()
            self.pending = {}
            self.parts.clear()
            self.session.clear()
            return "restart"

        self.last_restart, self.restart_delay = prev_last, prev_delay
        self._save_restart_state()
        self.parts.fail(now)
        return None

    def _tick_parts(self, now):
        if self.parts.due is None or now < self.parts.due:
            return None

        comp_status = None
        if self._compositor_required():
            comp_status = self.compositor_fn()
            if not comp_status.get("ok"):
                if not self.compositor_waiting_said:
                    config.log("compositor socket not answering (%s); waiting before recovery" % comp_status.get("message"))
                    self.compositor_waiting_said = True
                self.parts.fail(now)
                return None
            self.compositor_waiting_said = False
            self.other_session(comp_status, now)

        if self.restart_reasons:
            return self._do_service_restart(now, "; ".join(sorted(self.restart_reasons)), comp_status=comp_status)

        if not self.portal_ready():
            if not self.waiting_said:
                config.log("desktop portal not answering on session bus; backing off")
                self.waiting_said = True
            self.parts.fail(now)
            return None
        self.waiting_said = False
        hard = [p for p, again in self.pending.items() if again]
        if not hard:
            failed = [p for p in sorted(self.pending) if self.sh_fn(["lan-mouse", "cli", "enable-" + p], 10)[0] != 0]
            if not failed:
                for p in self.pending:
                    self.revived[p] = now
                config.log("re-enabled %s" % " and ".join(sorted(self.pending)))
                self.pending = {}
                self.parts.due = None
                return None
            hard = failed
            for p in hard:
                self.pending[p] = True

        return self._do_service_restart(
            now,
            "%s remained down" % (" and ".join(sorted(hard))),
            comp_status=comp_status,
        )

    def _tick_portal(self, now):
        if self.activate_due is not None and now >= self.activate_due:
            self.activate_due = None
            to_activate = list(dict.fromkeys(self.owed + self.deactivated))
            self.deactivated = []
            still = []
            done = []
            for cid in to_activate:
                if self.sh_fn(["lan-mouse", "cli", "activate", cid], 10)[0] == 0:
                    done.append(cid)
                else:
                    still.append(cid)
            self.owed = still
            if done:
                config.log("cycled client(s): %s" % ", ".join(done))
            if self.owed:
                config.log("activate failed for client(s) %s; backing off" % ", ".join(self.owed))
                self.cycle.fail(now)
            return

        if self.cycle.due is None or now < self.cycle.due:
            return
        if self.pending:
            self.cycle.due = now + self.first
            return
        if not self.portal_ready():
            self.cycle.fail(now)
            return

        self.cycle.due = None
        if self.owed and not self.active_clients():
            self.activate_due = now
            self._tick_portal(now)
            return

        deact = []
        for cid in self.active_clients() or []:
            if cid in self.owed:
                continue
            if self.sh_fn(["lan-mouse", "cli", "deactivate", cid], 10)[0] == 0:
                deact.append(cid)
        if deact or self.owed:
            self.deactivated = deact
            self.activate_due = now + (self.pause if deact else 0.0)
            if self.activate_due <= now:
                self._tick_portal(now)
