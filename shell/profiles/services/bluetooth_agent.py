#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# New: looked at bluetoothctl (client/agent.c of BlueZ), which does not say which device a question is about
"""Pairs one device and answers BlueZ meanwhile, only for that one; every other device is refused.

  bluetooth_agent.py PATH        its path at BlueZ. Lines of JSON: { step, code }:
                                 confirm (is this the code there?), type (type this code there), enter (type its code here),
                                 wait (the question is gone), paired, failed. On stdin: yes, no, or the code.
                                 Ends with stdin; BlueZ stops pairing then.

https://github.com/bluez/bluez/blob/5.88/doc/org.bluez.Agent.rst
"""

import json
import re
import sys

import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib  # noqa: E402

PATH = "/org/muda/pairing"
INTERFACE = """<node><interface name="org.bluez.Agent1">
<method name="Release"/><method name="Cancel"/>
<method name="RequestPinCode"><arg type="o" direction="in"/><arg type="s" direction="out"/></method>
<method name="DisplayPinCode"><arg type="o" direction="in"/><arg type="s" direction="in"/></method>
<method name="RequestPasskey"><arg type="o" direction="in"/><arg type="u" direction="out"/></method>
<method name="DisplayPasskey"><arg type="o" direction="in"/><arg type="u" direction="in"/><arg type="q" direction="in"/></method>
<method name="RequestConfirmation"><arg type="o" direction="in"/><arg type="u" direction="in"/></method>
<method name="RequestAuthorization"><arg type="o" direction="in"/></method>
<method name="AuthorizeService"><arg type="o" direction="in"/><arg type="s" direction="in"/></method>
</interface></node>"""
STEPS = {
    "RequestPinCode": lambda *_: ("enter", ""),
    "RequestPasskey": lambda *_: ("enter", ""),
    "DisplayPinCode": lambda _, code: ("type", code),
    "DisplayPasskey": lambda _, code, *typed: ("type", f"{code:06}"),
    "RequestConfirmation": lambda _, code: ("confirm", f"{code:06}"),
    "RequestAuthorization": lambda *_: ("confirm", ""),
    "AuthorizeService": lambda *_: ("confirm", ""),
}


def say(step, code=""):
    print(json.dumps({"step": step, "code": code}), flush=True)


class Agent:
    def __init__(self, device):
        self.device = device
        self.waiting = None

    def called(self, _bus, _sender, _path, _interface, method, arguments, call):
        if method in ("Release", "Cancel"):
            self.waiting = None
            call.return_value(None)
            return say("wait")
        given = arguments.unpack()
        if given[0] != self.device:
            return self.refuse(call)
        if self.waiting:
            self.refuse(self.waiting[1])
            self.waiting = None
        if method.startswith("Display"):
            call.return_value(None)
        else:
            self.waiting = (method, call)
        say(*STEPS[method](*given))

    def refuse(self, call):
        call.return_dbus_error("org.bluez.Error.Rejected", "Refused")

    def answer(self, word):
        if not self.waiting:
            return
        (method, call), self.waiting = self.waiting, None
        if method == "RequestPinCode" and re.fullmatch(r"[0-9A-Za-z]{1,16}", word) and word != "no":
            call.return_value(GLib.Variant("(s)", (word,)))
        elif method == "RequestPasskey" and re.fullmatch(r"[0-9]{1,6}", word):
            call.return_value(GLib.Variant("(u)", (int(word),)))
        elif not method.startswith("Request") or method in ("RequestConfirmation", "RequestAuthorization"):
            call.return_value(None) if word == "yes" else self.refuse(call)
        else:
            self.refuse(call)


def main(device):
    if not re.fullmatch(r"/org/bluez/hci[0-9]+/dev(_[0-9A-F]{2}){6}", device):
        sys.exit(__doc__)
    agent, loop = Agent(device), GLib.MainLoop()
    bus = Gio.bus_get_sync(Gio.BusType.SYSTEM)
    bus.register_object(PATH, Gio.DBusNodeInfo.new_for_xml(INTERFACE).interfaces[0], agent.called, None, None)

    def heard(stream, _condition):
        line = stream.readline()
        if not line:
            loop.quit()
            return False
        agent.answer(line.strip())
        return True

    GLib.io_add_watch(sys.stdin, GLib.PRIORITY_DEFAULT, GLib.IOCondition.IN | GLib.IOCondition.HUP, heard)

    def ended(_bus, result):
        try:
            bus.call_finish(result)
            say("paired")
        except GLib.Error as error:
            print(error.message, file=sys.stderr)
            say("failed")

    def ask(method, signature, *values):
        bus.call_sync("org.bluez", "/org/bluez", "org.bluez.AgentManager1", method, GLib.Variant(signature, values), None, Gio.DBusCallFlags.NONE, 5000, None)

    ask("RegisterAgent", "(os)", PATH, "KeyboardDisplay")
    ask("RequestDefaultAgent", "(o)", PATH)
    bus.call("org.bluez", device, "org.bluez.Device1", "Pair", None, None, Gio.DBusCallFlags.NONE, GLib.MAXINT, None, ended)
    loop.run()


if __name__ == "__main__":
    try:
        main(sys.argv[1])
    except GLib.Error as error:
        sys.exit(error.message)
