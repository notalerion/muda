#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""The one process beside lan-mouse. It sleeps until something happens.

  companion.py run [--config PATH] [--dry-run]
  companion.py reset                               leave the submap of Hyprland (ExecStopPost, emergency)

channel.py is the clipboard between the computers, alive.py brings lan-mouse back, held.py looks after
keys while the pointer is away, announce.py makes this computer known. Here is only the loop they share:
one journal for alive and held, one list of when somebody wants to be woken, one state file.
"""

import os
import signal
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

EARLY_SIGNALS = {
    signal.SIGHUP: "reload_requested",
    signal.SIGUSR1: "wake_requested",
    signal.SIGUSR2: "reset_requested",
}
EARLY_PENDING = set()


def _catch_early_signals():
    for sig in EARLY_SIGNALS:
        signal.signal(sig, lambda n, _f: EARLY_PENDING.add(n))


# why: loading cryptography takes a moment, and a signal meanwhile would end us
if __name__ == "__main__" and "run" in sys.argv[1:4]:
    _catch_early_signals()

import re  # noqa: E402
import selectors  # noqa: E402
import shlex  # noqa: E402
import socket  # noqa: E402
import subprocess  # noqa: E402
import time  # noqa: E402

import alive  # noqa: E402
import announce  # noqa: E402
import channel  # noqa: E402
import clip  # noqa: E402
import compositor  # noqa: E402
import config  # noqa: E402
import held  # noqa: E402
import units  # noqa: E402
import waits  # noqa: E402

PORTAL_UNIT = "xdg-desktop-portal-hyprland.service"
JOURNAL = ["journalctl", "--user", "-u", config.LAN_UNIT, "-u", PORTAL_UNIT, "-f", "-n0", "-o", "cat"]
JOURNAL_STABLE_S = 30.0


def journal_command():
    other = os.environ.get("SHARED_INPUT_JOURNAL_CMD")
    if other is not None:
        return shlex.split(other) or None
    return JOURNAL if config.have("journalctl") else None


class Journal:
    def __init__(self):
        self.sel = self.proc = None
        self.rest = b""
        self.since = 0.0
        self.again = waits.Again(config.PROBE_INITIAL, config.PROBE_MAX)

    def runs(self):
        return self.proc is not None and self.proc.poll() is None

    def sync(self, cmd, now):
        if not cmd:
            self.close()
            self.again.clear()
        elif self.proc is None and self.again.ready(now):
            self.open(cmd, now)

    def open(self, cmd, now):
        try:
            proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL)
        except OSError as e:
            config.log("cannot start journal watcher (%s); retrying with backoff" % e)
            self.again.fail(now)
            return
        os.set_blocking(proc.stdout.fileno(), False)
        self.proc, self.rest, self.since = proc, b"", now
        self.again.due = None
        self.sel.register(proc.stdout, selectors.EVENT_READ, "journal")

    def close(self):
        if self.proc is None:
            return
        self.sel.unregister(self.proc.stdout)
        waits.end(self.proc)
        self.proc = None

    def read(self, now):
        """The whole lines that have come, None when the journal has ended."""
        if now - self.since >= JOURNAL_STABLE_S:
            self.again.clear()
        try:
            chunk = os.read(self.proc.stdout.fileno(), 65536)
        except OSError:
            chunk = b""
        if not chunk:
            self.close()
            config.log("journal stream ended; reopening in %.1f s" % self.again.delay)
            self.again.fail(now)
            return None
        *lines, self.rest = (self.rest + chunk).split(b"\n")
        return [line.decode("utf-8", "replace") for line in lines]


class Companion:
    def __init__(
        self,
        cfg_path=None,
        pem_path=None,
        runtime_dir=None,
        dry_guard=False,
        read_clipboard_fn=None,
        write_clipboard_fn=None,
        start_watch_fn=None,
        journal_cmd="auto",
        revive_grace=None,
        revive_sh_fn=None,
        guard_sh_fn=None,
        guard_held_fn=None,
        announcer=None,
    ):
        self.cfg_path = cfg_path
        self.rt_dir = runtime_dir or config.runtime_dir()
        self.cfg = config.load_settings(cfg_path)
        self.role = config.effective_role(self.cfg["role"])
        self.journal_cmd = journal_cmd
        self.key = channel.Key(pem_path)
        there = self.compositor()
        signature = there.get("signature") or (os.environ.get("HYPRLAND_INSTANCE_SIGNATURE") or "").strip() or None
        self.channel = channel.Channel(
            self.cfg,
            self.role,
            self.environment(there),
            self.key,
            locked=lambda: clip.is_session_locked(self.rt_dir),
            changed=self.write_status,
            read_fn=read_clipboard_fn,
            write_fn=write_clipboard_fn,
            start_watch_fn=start_watch_fn,
        )
        self.reviver = alive.Reviver(
            now=time.monotonic(),
            grace=revive_grace,
            sh_fn=revive_sh_fn,
            state_file=os.path.join(self.rt_dir, "muda-shared-input-revive.json"),
            compositor_fn=self.compositor if signature or self.on_wayland() else None,
            wayland_fn=self.on_wayland,
            initial_signature=signature,
        )
        self.guard = held.Guard(
            dry=dry_guard, sh_fn=guard_sh_fn, held_fn=guard_held_fn, state_file=os.path.join(self.rt_dir, "shared-input-guard.json")
        )
        self.announcer = announcer or announce.Announcer()
        self.journal = Journal()
        self.sessions_dir = compositor.HyprDirWatcher()
        self.sel = self.wake_r = self.wake_w = None
        self.stopping = self.reload_requested = self.wake_requested = self.reset_requested = False

    def hypr_dir(self):
        return compositor.hypr_runtime_dir(self.rt_dir)

    def compositor(self):
        return compositor.compositor_status(runtime=self.rt_dir, hypr_dir=self.hypr_dir(), use_systemctl=False)

    def environment(self, status):
        return compositor.wayland_env(runtime=self.rt_dir, comp_status=status if status.get("ok") else None)

    def on_wayland(self):
        return compositor.is_wayland_session(runtime=self.rt_dir)

    def guarding(self):
        return config.guard_wanted(self.cfg, self.role)

    def announcing(self):
        return self.cfg["enabled"] and self.cfg["announce"]

    def let_go(self, now):
        if self.guard.captured or self.guard.owed():
            self.guard.reset(now)

    def desired_journal(self):
        if not self.cfg["enabled"]:
            return None
        return journal_command() if self.journal_cmd == "auto" else self.journal_cmd

    def read_past_journal(self, now):
        """What lan-mouse said before we listened: it may have fallen back to X11 already."""
        if not self.cfg["enabled"] or self.journal_cmd != "auto" or not (config.have("systemctl") and config.have("journalctl")):
            return
        code, run = config.run_cmd(["systemctl", "--user", "show", "-p", "InvocationID", "--value", config.LAN_UNIT], 3)
        if code != 0 or not re.fullmatch(r"[0-9a-f]{32}", run.strip()):
            return
        code, said = config.run_cmd(["journalctl", "--user", "_SYSTEMD_USER_INVOCATION_ID=" + run.strip(), "-o", "cat", "--no-pager"], 4)
        for line in said.splitlines() if code == 0 else []:
            self.reviver.line(line, now)

    def feed_journal_lines(self, lines, now):
        if self.key.ident is None and (config.clipboard_wanted(self.cfg) or self.announcing()):
            self.sync(now)
        for line in lines:
            self.reviver.line(line, now)
        if self.guarding():
            self.guard.lines(lines, now)

    def sync(self, now):
        """Everything as the settings want it: started, stopped, or tried again when its time has come."""
        if self.cfg["enabled"]:
            self.sessions_dir.open(self.sel, self.rt_dir, self.hypr_dir())
        else:
            self.sessions_dir.close(self.sel)
        self.journal.sync(self.desired_journal(), now)
        self.channel.sync(now)
        if not self.guarding():
            self.let_go(now)
        known = self.announcing() and self.key.ensure(now)
        self.announcer.sync(known, self.cfg["port"], self.key.ident.fp if known else None, now)
        if not self.announcing() and not config.clipboard_wanted(self.cfg):
            self.key.again.clear()

    def reload_config(self, now=None):
        """The new settings without losing connections or the guard. A file with a mistake changes nothing."""
        try:
            self.cfg = config.load_settings(self.cfg_path)
        except config.Invalid as e:
            config.log("ignoring invalid config on reload: %s" % e)
            return False
        self.role = config.effective_role(self.cfg["role"])
        self.channel.cfg, self.channel.role = self.cfg, self.role
        self.sync(time.monotonic() if now is None else now)
        self.write_status()
        return True

    def write_status(self):
        cfg, chan = self.cfg, self.channel
        sessions = chan.engine.sessions if chan.engine is not None else {}
        doc = {
            "pid": os.getpid(),
            "enabled": cfg["enabled"],
            "role": cfg["role"],
            "effectiveRole": self.role,
            "clipboardBound": chan.sock is not None,
            "clipboardBind": "%s:%d" % chan.bound if chan.bound else None,
            "clipboardError": chan.error,
            "journalRunning": self.journal.runs(),
            "announceRunning": self.announcer.runs(),
            "guardActive": self.guarding() and (self.journal.runs() or self.desired_journal() is None),
            "peers": [
                {"fp": fp, "label": label, "connected": fp in sessions, "addr": sessions[fp].addr[0] if fp in sessions else None}
                for fp, label in config.trusted(cfg).items()
            ],
            "lastIn": chan.last_in,
            "lastOut": chan.last_out,
            "lastFileIn": chan.last_file,
            "pointer": cfg["pointer"],
            "clipboard": cfg["clipboard"],
            "files": cfg["files"],
            "fileReceiveDir": clip.default_receive_dir(cfg),
            "locked": chan.locked(),
        }
        config.write_state(os.path.join(self.rt_dir, "muda-shared-input.json"), doc)

    def setup(self):
        self.sel = self.channel.sel = self.journal.sel = selectors.DefaultSelector()
        self.wake_r, self.wake_w = socket.socketpair()
        self.wake_r.setblocking(False)
        self.wake_w.setblocking(False)
        self.sel.register(self.wake_r, selectors.EVENT_READ, "wake")
        for sig, attr in EARLY_SIGNALS.items():
            if sig in EARLY_PENDING:
                setattr(self, attr, True)
        EARLY_PENDING.clear()

        if self.guarding():
            self.guard.startup_cleanup()
        now = time.monotonic()
        self.sync(now)
        self.read_past_journal(now)
        self.write_status()

    def shutdown(self):
        self.channel.close()
        self.journal.close()
        self.sessions_dir.close(self.sel)
        self.announcer.stop()
        if self.guard.captured or self.guard.owed() or not self.guard.dry:
            self.guard.reset()
        for it in (self.sel, self.wake_r, self.wake_w):
            if it is not None:
                it.close()
        self.sel = self.wake_r = self.wake_w = None

    def next_timeout(self, now):
        """Seconds until somebody wants to be woken, None to sleep until something happens."""
        return waits.soonest(
            self.key.again.left(now),
            self.journal.again.left(now),
            self.channel.next_deadline(now),
            self.reviver.next_deadline(now) if self.cfg["enabled"] else None,
            self.guard.next_deadline(now) if self.guarding() else None,
            self.announcer.next_deadline(now),
        )

    def happened(self, what, now):
        if what == "wake":
            self.wake_r.recv(256)
        elif what == "hypr" and self.sessions_dir.drain():
            self.sessions_dir.refresh(self.rt_dir, self.hypr_dir())
            self.reviver.check_session(now)
        elif what == "udp" and self.channel.sock is not None:
            self.channel.read_socket(now)
        elif what == "clip" and self.channel.watch is not None:
            self.channel.read_watch(now)
        elif what == "journal" and self.journal.proc is not None:
            lines = self.journal.read(now)
            if lines:
                self.feed_journal_lines(lines, now)
            elif lines is None:
                self.let_go(now)
                self.write_status()

    def retries(self):
        return self.key.again, self.channel.again, self.journal.again

    def asked(self, now):
        if self.reset_requested:
            self.reset_requested = False
            self.guard.reset(now)
        if self.reload_requested or self.wake_requested:
            for again in self.retries():
                again.clear()
        if self.reload_requested:
            self.reload_requested = False
            self.reload_config(now)
        if self.wake_requested:
            self.wake_requested = False
            self.sync(now)
            if self.channel.engine is not None:
                self.channel.probe_anew(now)
            self.reviver.force_wake(now)

    def step(self, max_wait=None):
        """One round of the loop."""
        before = set(self.channel.engine.sessions) if self.channel.engine is not None else set()
        for key, _ in self.sel.select(waits.soonest(self.next_timeout(time.monotonic()), max_wait)):
            self.happened(key.data, time.monotonic())
        if self.stopping:
            return
        now = time.monotonic()
        self.asked(now)
        if any(again.due is not None and again.ready(now) for again in self.retries()):
            self.sync(now)
            self.write_status()
        self.channel.tick(now)
        if self.channel.engine is not None and set(self.channel.engine.sessions) != before:
            self.write_status()
        if self.cfg["enabled"] and self.reviver.tick(now) == "restart":
            self.channel.use(self.environment(self.compositor()), now)
            if self.guard.captured:
                self.guard.end(now, "lan-mouse restarted")
        if self.guarding():
            self.guard.tick(now)
        if self.announcing() and self.key.ident is not None:
            self.announcer.sync(True, self.cfg["port"], self.key.ident.fp, now)

    def run(self):
        self.setup()
        prev_wakeup = signal.set_wakeup_fd(self.wake_w.fileno(), warn_on_full_buffer=False)
        wants = {signal.SIGTERM: "stopping", signal.SIGINT: "stopping", **EARLY_SIGNALS}
        handlers = {sig: (lambda *_, attr=attr: setattr(self, attr, True)) for sig, attr in wants.items()}
        handlers[signal.SIGCHLD] = lambda *_: None
        previous = {sig: signal.signal(sig, fn) for sig, fn in handlers.items()}
        config.write_pid()
        try:
            while not self.stopping:
                self.step()
        finally:
            config.clear_pid()
            signal.set_wakeup_fd(prev_wakeup)
            for sig, fn in previous.items():
                signal.signal(sig, fn)
            self.shutdown()
        return 0


def do_reset():
    units.signal_companion(signal.SIGUSR2)
    guard = held.Guard(dry=False)
    guard.reset()
    return 0 if guard.current_submap() != held.SUBMAP else 1


def main(argv=None):
    args = list(sys.argv[1:] if argv is None else argv)
    dry = "--dry-run" in args
    args = [a for a in args if a != "--dry-run"]
    cfg_path = None
    if "--config" in args[:-1]:
        i = args.index("--config")
        cfg_path = args[i + 1]
        del args[i : i + 2]
    if args[:1] == ["reset"]:
        return do_reset()
    if args[:1] != ["run"]:
        print("usage: companion.py run [--config PATH] [--dry-run] | reset", file=sys.stderr)
        return 2
    try:
        there = {"ok": True} if dry else compositor.compositor_status()
        if not there["ok"]:
            config.log("cannot start before compositor socket answers: %s" % there["message"])
            return 1
        return Companion(cfg_path=cfg_path, dry_guard=dry).run()
    except (config.Invalid, RuntimeError, OSError) as e:
        config.log("cannot start: %s" % e)
        return 1


if __name__ == "__main__":
    sys.exit(main())
