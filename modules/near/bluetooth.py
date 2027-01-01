#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# New: looked at blueman (blueman/plugins/applet/TransferService.py, GPL-3.0), which takes files of trusted devices without a question
"""Files that come by Bluetooth (Object Push), through an obexd of its own that ends with this program.

  bluetooth.py FOLDER

Runs until its stdin closes. Wishes on stdin and events on stdout as in nearby.py:
  {"do": "answer", "id": ID, "yes": true, "all": true}   all: also what follows in the same connection
  {"do": "cancel", "id": ID}
Events: ask, asked, job, error.

obexd offers here nothing but Object Push, or a trusted device could also read and write by OBEX FTP without a question.
It writes into a closed folder inside FOLDER; a file leaves it whole, under a name of ours. obexd takes any answer but
Rejected as a yes, also none after 60 s: https://github.com/bluez/bluez/blob/5.88/obexd/src/manager.c#L597
"""

import json
import os
import secrets
import shutil
import signal
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Literal

import nearby
import phone
from gi.repository import Gio, GLib

NAME, ROOT = phone.OBEX, "/org/bluez/obex"
TRANSFER, SESSION = f"{NAME}.Transfer1", f"{NAME}.Session1"
OBJECTS = "org.freedesktop.DBus.ObjectManager"
DBUS = ("/org/freedesktop/DBus", "org.freedesktop.DBus")
UNIT = "obex.service"
AGENT = "/org/muda/receive"
INTERFACE = """<node><interface name="org.bluez.obex.Agent1">
<method name="Release"/><method name="Cancel"/>
<method name="AuthorizePush"><arg type="o" direction="in"/><arg type="s" direction="out"/></method>
</interface></node>"""
WAIT_YES = 50
QUIET = 2
SPARE = 64 * 1024 * 1024


class Batch(nearby.Job):
    """The files of one connection that are told together."""

    def __init__(self, name):
        super().__init__(f"in-bt-{secrets.token_hex(6)}", "in", name, 0, 0)
        self.saved = []


@dataclass
class File:
    name: str
    size: int
    staged: Path
    seen: int = 0


@dataclass
class Link:
    follows: Literal["ask", "all", "no"] = "ask"
    batch: Batch | None = None
    taking: File | None = None
    quiet: int = 0
    word: str = "lost"


@dataclass
class Question:
    call: Gio.DBusMethodInvocation
    link: Link
    device: str
    file: File
    timer: int = 0
    id: str = field(default_factory=lambda: secrets.token_hex(4))


class Receiver:
    def __init__(self, folder, loop):
        self.folder, self.loop = folder, loop
        self.staging = folder / ".muda-bluetooth"
        self.session, self.system = phone.Bus(), phone.Bus(Gio.BusType.SYSTEM)
        self.child = self.owner = self.question = None
        self.links = {}

    def start(self):
        self.folder.mkdir(parents=True, exist_ok=True)
        if self.staging.exists():
            shutil.rmtree(self.staging)
        self.staging.mkdir(mode=0o700)
        bus = self.session.bus
        bus.register_object(AGENT, Gio.DBusNodeInfo.new_for_xml(INTERFACE).interfaces[0], self.called, None, None)
        listen = lambda interface, member, heard: bus.signal_subscribe(NAME, interface, member, None, None, Gio.DBusSignalFlags.NONE, heard)
        listen(phone.PROPS, "PropertiesChanged", self.changed)
        listen(OBJECTS, "InterfacesRemoved", self.removed)
        Gio.bus_watch_name_on_connection(bus, NAME, Gio.BusNameWatcherFlags.NONE, self.appeared, self.vanished)

    def vanished(self, *_):
        self.owner = None
        if self.child:
            return
        # obexd compares the root with the real path of each file: https://github.com/bluez/bluez/blob/5.88/obexd/plugins/filesystem.c#L87
        self.child = subprocess.Popen(["setpriv", "--pdeathsig", "TERM", *phone.PUSH_ONLY, f"--root={self.staging.resolve()}"],
                                      stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        GLib.child_watch_add(GLib.PRIORITY_DEFAULT, self.child.pid, self.died)

    def died(self, *_):
        nearby.say("error", word="receive")
        self.loop.quit()

    def appeared(self, _bus, _name, owner):
        pid = self.session.call(*DBUS, "GetConnectionUnixProcessID", GLib.Variant("(s)", (owner,)), DBUS[1])[0]
        if self.child and pid == self.child.pid:
            self.owner = owner
            self.session.call(ROOT, f"{NAME}.AgentManager1", "RegisterAgent", GLib.Variant("(o)", (AGENT,)), NAME)
        else:
            self.make_room(pid)

    def make_room(self, pid):
        """One of the system stays for ever; it goes once nothing is on its way. That of phone.py ends by itself."""
        if self.is_sending() or self.is_of_sending(pid):
            return
        unit = subprocess.run(["systemctl", "--user", "show", "--property=MainPID", "--value", UNIT], capture_output=True, text=True, check=False).stdout.strip()
        if unit != str(pid):
            nearby.say("error", word="taken")
            return
        subprocess.run(["systemctl", "--user", "stop", UNIT], check=False)

    def is_of_sending(self, pid):
        try:
            return Path(f"/proc/{pid}/cmdline").read_text().split("\0")[:-1] == phone.PUSH_ONLY
        except OSError:
            return True

    def is_sending(self):
        try:
            return any(SESSION in parts for parts in self.session.call("/", OBJECTS, "GetManagedObjects", name=NAME)[0].values())
        except phone.Problem:
            return False

    def called(self, _bus, sender, _path, _interface, method, args, call):
        if sender != self.owner:
            return self.refuse(call)
        if method == "AuthorizePush":
            return self.ask(args.unpack()[0], call)
        call.return_value(None)
        if method == "Cancel":
            self.answer(False)

    def refuse(self, call):
        call.return_dbus_error(f"{NAME}.Error.Rejected", "Refused")

    def device(self, address):
        """The name of a paired device; "" for every other."""
        for parts in self.system.call("/", OBJECTS, "GetManagedObjects", name="org.bluez")[0].values():
            d = parts.get("org.bluez.Device1", {})
            if d.get("Address", "").upper() == address.upper() and d.get("Paired") and d.get("Bonded") and not d.get("Blocked"):
                return nearby.clean(d.get("Alias"), 40) or address
        return ""

    def ask(self, path, call):
        link = self.links.setdefault(path, Link())
        try:
            asked = self.session.call(path, phone.PROPS, "GetAll", GLib.Variant("(s)", (TRANSFER,)), NAME)[0]
            address = self.session.call(asked["Session"], phone.PROPS, "Get", GLib.Variant("(ss)", (SESSION, "Destination")), NAME)[0]
            device = self.device(address)
            free = shutil.disk_usage(self.staging).free
        except (phone.Problem, KeyError, OSError):
            return self.refuse(call)
        could_tell_a_cut_file = "Size" in asked
        if link.follows == "no" or not device or not could_tell_a_cut_file:
            return self.refuse(call)
        file = File(nearby.safe_parts(asked.get("Name") or "")[-1], asked["Size"], self.staging / secrets.token_hex(12))
        if free < file.size + SPARE:
            self.refuse(call)
            return Batch(device).tell("error", word="space")
        if link.follows == "all":
            return self.accept(link, device, file, call)
        self.answer(False)
        q = self.question = Question(call, link, device, file)
        q.timer = GLib.timeout_add_seconds(WAIT_YES, self.unanswered)
        nearby.say("ask", id=q.id, name=device, type="phone", known=True, files=1, size=file.size, names=[file.name], text=None)

    def unanswered(self):
        self.question.timer = 0
        self.answer(False)
        return GLib.SOURCE_REMOVE

    def answer(self, yes, follows=False):
        q, self.question = self.question, None
        if not q:
            return
        if q.timer:
            GLib.source_remove(q.timer)
        nearby.say("asked", id=q.id)
        q.link.follows = "no" if not yes else "all" if follows else "ask"
        if yes:
            self.accept(q.link, q.device, q.file, q.call)
        else:
            self.refuse(q.call)

    def accept(self, link, device, file, call):
        self.hush(link)
        link.batch = link.batch or Batch(device)
        link.batch.files += 1
        link.batch.total += file.size
        link.taking = file
        call.return_value(GLib.Variant("(s)", (str(file.staged),)))
        link.batch.tell("moving")

    def changed(self, _bus, _sender, path, _interface, _signal, args):
        interface, new, _ = args.unpack()
        link = self.links.get(path)
        if interface != TRANSFER or not link:
            return
        if link.taking and "Transferred" in new:
            if new["Transferred"] > link.taking.size:
                return self.stop(path)
            link.batch.count(new["Transferred"] - link.taking.seen)
            link.taking.seen = new["Transferred"]
        status = new.get("Status")
        if status == "active" and not link.taking:
            self.stop(path)
        elif status == "complete" and link.taking:
            self.keep(link)
        elif status == "error" and link.taking:
            self.close(link)

    def keep(self, link):
        file, link.taking = link.taking, None
        try:
            if file.staged.stat().st_size != file.size:
                raise OSError("not whole")
            path = nearby.free_name(self.folder, file.name, nearby.claim)
            os.replace(file.staged, path)
        except OSError:
            file.staged.unlink(missing_ok=True)
            return self.close(link)
        link.batch.saved.append(path)
        link.quiet = GLib.timeout_add_seconds(QUIET, self.rested, link)

    def rested(self, link):
        link.quiet = 0
        self.close(link)
        return GLib.SOURCE_REMOVE

    def hush(self, link):
        if link.quiet:
            GLib.source_remove(link.quiet)
            link.quiet = 0

    def close(self, link):
        """Tells what has arrived; what did not is only told when nothing did."""
        self.hush(link)
        batch, link.batch, link.taking = link.batch, None, None
        if not batch:
            return
        if batch.saved:
            batch.files = len(batch.saved)
            batch.tell("done", path=str(batch.saved[-1]), folder=str(self.folder))
        else:
            batch.tell("error", word=link.word)

    def removed(self, _bus, _sender, _path, _interface, _signal, args):
        path, gone = args.unpack()
        if self.owner is None and SESSION in gone:
            holder = self.session.call(*DBUS, "GetConnectionUnixProcessID", GLib.Variant("(s)", (NAME,)), DBUS[1])[0]
            return self.make_room(holder)
        if TRANSFER not in gone or path not in self.links:
            return
        link = self.links.pop(path)
        if self.question and self.question.link is link:
            self.answer(False)
        self.close(link)
        if not self.links:
            for left in self.staging.iterdir():
                left.unlink()

    def stop(self, path):
        try:
            self.session.call(path, TRANSFER, "Cancel", name=NAME)
        except phone.Problem:
            pass  # it has ended by itself

    def cancel(self, job):
        for path, link in self.links.items():
            if link.batch and link.batch.id == job:
                link.follows, link.word = "no", "cancelled"
                self.stop(path)

    def obey(self, wish):
        if wish.get("do") == "cancel":
            self.cancel(wish.get("id"))
        elif wish.get("do") == "answer" and self.question and wish.get("id") == self.question.id:
            self.answer(wish.get("yes") is True, wish.get("all") is True)

    def end(self):
        self.answer(False)
        for link in self.links.values():
            self.close(link)
        if self.child:
            self.child.terminate()
            self.child.wait()
        if self.staging.is_dir():
            shutil.rmtree(self.staging)


def main(folder):
    if not os.path.exists(phone.OBEXD):
        nearby.say("error", word="missing:bluez-obex")
        return 1
    loop = GLib.MainLoop()
    signal.signal(signal.SIGTERM, lambda *_: loop.quit())
    receiver = Receiver(Path(folder), loop)

    def heard(stream, _condition):
        line = stream.readline()
        if not line:
            loop.quit()
            return False
        receiver.obey(json.loads(line))
        return True

    unbuffered = os.fdopen(sys.stdin.fileno(), "rb", buffering=0, closefd=False)
    GLib.io_add_watch(unbuffered.fileno(), GLib.PRIORITY_DEFAULT, GLib.IOCondition.IN | GLib.IOCondition.HUP, lambda _, condition: heard(unbuffered, condition))
    try:
        receiver.start()
        loop.run()
    except (OSError, phone.Problem) as e:
        print(e, file=sys.stderr)
        nearby.say("error", word="receive")
        return 1
    finally:
        receiver.end()
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]) if len(sys.argv) == 2 else __doc__)
