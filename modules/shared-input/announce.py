# SPDX-License-Identifier: GPL-3.0-or-later
# From: modules/shared-input/companion.py, its part of this subject
"""Says in the network that this computer can be paired."""

import subprocess

import config
import waits

ANNOUNCE_BACKOFF_INITIAL = 5.0
ANNOUNCE_BACKOFF_MAX = 300.0
ANNOUNCE_STABLE_S = 60.0


class Announcer:
    """Keeps avahi-publish running. That it ended is told by SIGCHLD, not looked for."""

    def __init__(self, popen_fn=None, have_fn=None, stable_s=ANNOUNCE_STABLE_S):
        self.popen_fn = popen_fn or subprocess.Popen
        self.have_fn = have_fn or config.have
        self.stable_s = float(stable_s)
        self.proc = self.said = self.since = None
        self.again = waits.Again(ANNOUNCE_BACKOFF_INITIAL, ANNOUNCE_BACKOFF_MAX)

    @staticmethod
    def label_for(fp):
        # why: the name of the computer is not for everybody in the network
        return "muda-" + fp.replace(":", "")[:8]

    def runs(self):
        return self.proc is not None and self.proc.poll() is None

    def sync(self, enabled, port, fp, now):
        want = (self.label_for(fp), int(port), fp) if enabled and fp and self.have_fn("avahi-publish") else None
        if want is None or want != self.said:
            self.stop()
            self.again.clear()
        if want is None:
            return
        if self.proc is not None:
            if now - self.since >= self.stable_s:
                self.again.clear()
            if self.runs():
                return
            self.proc = None
            self.again.fail(now)
        if self.again.ready(now):
            self.spawn(want, now)

    def spawn(self, want, now):
        label, port, fp = self.said = want
        self.again.due = None
        try:
            self.proc = self.popen_fn(
                ["avahi-publish", "-s", label, config.SERVICE_TYPE, str(port), "fp=" + fp, "v=1"],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
            self.since = now
        except OSError:
            self.again.fail(now)

    def next_deadline(self, now):
        return self.again.left(now)

    def stop(self):
        proc, self.proc, self.said = self.proc, None, None
        if proc is not None:
            waits.end(proc)
