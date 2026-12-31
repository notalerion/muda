# SPDX-License-Identifier: GPL-3.0-or-later
# New: tenacity and backoff (PyPI) sleep between two tries; here the event loop asks when the next one is due.
"""Trying again later, each time twice as late; and ending a program that was started."""

import subprocess


class Again:
    def __init__(self, first, most):
        self.first, self.most = first, most
        self.delay, self.due = first, None

    def fail(self, now):
        self.due = now + self.delay
        self.delay = min(self.most, self.delay * 2.0)

    def clear(self):
        self.due, self.delay = None, self.first

    def ready(self, now):
        return self.due is None or now >= self.due

    def left(self, now):
        return None if self.due is None else max(0.0, self.due - now)


def soonest(*seconds):
    return min((s for s in seconds if s is not None), default=None)


def end(proc, wait=2):
    if proc.poll() is None:
        proc.terminate()
        try:
            proc.wait(wait)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()
    if getattr(proc, "stdout", None) is not None:
        proc.stdout.close()
