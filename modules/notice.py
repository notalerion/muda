# SPDX-License-Identifier: GPL-3.0-or-later
# From: modules/filetools/filetools.py
"""One notification for work in the background, with how far it is and buttons. Taken in as hooks.py is."""
import json
import re
import subprocess
import threading
import time


def notifications(method, *values):
    return subprocess.run(["gdbus", "call", "--session", "--dest", "org.freedesktop.Notifications", "--object-path", "/org/freedesktop/Notifications",
                           "--method", f"org.freedesktop.Notifications.{method}", *values], capture_output=True, text=True).stdout


class Notice:
    """One notification from the start to the end, with buttons"""

    def __init__(self, app, title, icon):
        self.app = app
        self.title, self.icon, self.id, self.last = title, icon, 0, 0.0
        self.monitor = None
        self.quiet = False  # swiped away by the user: silent until the end
        self.lock = threading.Lock()

    def send(self, title, text, actions=(), timeout=-1):
        quote = lambda s: json.dumps(str(s), ensure_ascii=False)
        safe = text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
        words = [w for a in actions for w in a]
        said = notifications("Notify", quote(self.app), str(self.id), quote(self.icon), quote(title), quote(safe),
                             "[" + ", ".join(map(quote, words)) + "]" if words else "@as []", "@a{sv} {}", f"int32 {timeout}")
        found = re.search(r"uint32 (\d+)", said)
        if found:
            self.id = int(found[1])

    def listen(self, heard):
        """heard(action) for the buttons of this notification; heard("") when it goes away"""
        self.monitor = subprocess.Popen(["gdbus", "monitor", "--session", "--dest", "org.freedesktop.Notifications"], stdout=subprocess.PIPE, text=True)

        def read():
            for line in self.monitor.stdout:
                found = re.search(r"\.(ActionInvoked|NotificationClosed) \(uint32 (\d+), (?:'([^']*)')?", line)
                if found and int(found[2]) == self.id:
                    self.quiet |= "uint32 2)" in line.rsplit(",", 1)[-1]  # reason 2: closed by the user
                    heard(found[3] or "")
        threading.Thread(target=read, daemon=True).start()

    def progress(self, share, text=""):
        with self.lock:
            now = time.monotonic()
            if self.quiet or now - self.last < 1:
                return
            self.last = now
        part = f"{int(share * 100)} %" if share is not None else ""
        self.send(self.title, " · ".join(p for p in (part, text) if p), [("stop", "Stop")])
