#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# New: looked at GNOME Network Displays, whose engine finds and sends (modules/cast/build); this only leads it
"""The picture of this computer on a television without a cable.

  cast.py look             { ok, ready, download }: whether all is there, else the bytes to load, 0: not known
  cast.py install STORE    lines { phase, progress }, then { ok, error }; STORE is build/plugins/muda-store
  cast.py serve            until its input ends. Lines in:
                             { do: "find", on }          look for televisions
                             { do: "start", id }         send to this one
                             { do: "yes" }               the answer to the state "asking"
                             { do: "end" }
                           Lines out:
                             { found: [{ id, name, way }], direct }    way: direct, miracast, chromecast
                             { state, name, error }                    "", asking, connecting, showing, failed
"""

import contextlib
import json
import os
import re
import signal
import subprocess
import sys
from pathlib import Path
from urllib.parse import parse_qs, urlsplit

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent.parent / "shell/profiles/services"))
import store_list  # noqa: E402

LIST = HERE / "programs.json"
WALL, WALL_SAYS = "/usr/local/lib/muda/muda-net", Path("/run/muda-net/status.json")
WAYS = {3: "direct", 4: "miracast", 5: "chromecast"}  # NdSinkProtocol in its nd-sink.h; its D-Bus page says other numbers
BUS = "org.gnome.NetworkDisplays.Manager"
STATE = re.compile(r"NdStream: State changed to ND_SINK_STATE_(\w+)")
NOT_CHOSEN = "Failed to start screencast session"
SOUND = "gnome_network_displays"
ENDS_WITHIN = 4
NOT_HOME, NOT_ALLOWED = 3, (126, 127)


def engine():
    done = store_list.run(str(HERE / "build"), "--there", seconds=30)
    return Path(done.stdout.strip()) if done.returncode == 0 else None


def look():
    said = store_list.look(LIST)
    return {**said, "ready": said["ready"] and engine() is not None}


def install(store):
    if not store_list.look(LIST)["ready"]:
        said = store_list.install(store, LIST)
        if not said["ok"]:
            return said
    print(json.dumps({"phase": "building", "progress": -1}), flush=True)
    done = store_list.run(str(HERE / "build"), seconds=1800)
    return {"ok": done.returncode == 0, "error": (done.stderr.strip().splitlines() or [""])[-1]}


def television(entry):
    asked = parse_qs(urlsplit(entry["uri"]).query)
    way = WAYS.get(entry["protocol"])
    where = "direct" if way == "direct" else asked.get("ip", [""])[0]
    return {"id": entry["uuid"], "name": entry["display-name"], "way": way, "uri": entry["uri"], "where": where}


def televisions(entries):
    return [t for t in map(television, entries) if t["way"] and t["where"]]


def firewall_is_on():
    said = store_list.hooks.read_json(WALL_SAYS) or {}
    return Path(WALL).exists() and bool(said.get("state", {}).get("firewall"))


ENDS_WITH_US = ["setpriv", "--pdeathsig", "TERM"]


def say(**words):
    """Nobody hears it any more when the shell is gone"""
    with contextlib.suppress(BrokenPipeError):
        print(json.dumps(words), flush=True)


class Session:
    def __init__(self, Gio, GLib):
        self.Gio, self.GLib = Gio, GLib
        self.engine = engine()
        self.loop = GLib.MainLoop()
        self.daemon = self.stream = self.chosen = self.proxy = None
        self.found, self.wanted, self.opened, self.turn = [], False, False, 0
        self.usual_sound = ""

    def run(self):
        for number in (signal.SIGTERM, signal.SIGINT):
            self.GLib.unix_signal_add(self.GLib.PRIORITY_DEFAULT, number, self.leave)
        self.lines(sys.stdin.fileno(), self.hear, self.leave)
        self.loop.run()

    def lines(self, fd, each, ended):
        rest = bytearray()

        def ready(_fd, _why):
            got = os.read(fd, 65536)
            if not got:
                ended()
                return False
            rest.extend(got)
            *whole, last = bytes(rest).split(b"\n")
            rest[:] = last
            for line in whole:
                each(line.decode(errors="replace"))
            return True

        self.GLib.unix_fd_add_full(self.GLib.PRIORITY_DEFAULT, fd, self.GLib.IOCondition.IN | self.GLib.IOCondition.HUP, ready)

    def hear(self, line):
        wish = json.loads(line)
        do = {"find": lambda: self.find(bool(wish.get("on"))), "start": lambda: self.start(wish.get("id")),
              "yes": lambda: self.open_wall("cast-anyway"), "end": self.end}.get(wish.get("do"))
        if do:
            do()

    def leave(self):
        self.wanted = False
        try:
            self.end()
        finally:
            self.stop_daemon()
            self.loop.quit()
        return False

    def find(self, on):
        self.wanted = on
        if on and self.daemon is None:
            self.daemon = subprocess.Popen([*ENDS_WITH_US, self.engine / "gnome-network-displays-daemon"], stdin=subprocess.DEVNULL,
                                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            self.watch = self.Gio.bus_watch_name(self.Gio.BusType.SESSION, BUS, self.Gio.BusNameWatcherFlags.NONE, self.appeared, None)
        elif not on and self.chosen is None:
            self.stop_daemon()

    def appeared(self, bus, name, _owner):
        self.proxy = self.Gio.DBusProxy.new_sync(bus, self.Gio.DBusProxyFlags.NONE, None, name, "/org/gnome/NetworkDisplays/Manager", BUS, None)
        self.proxy.connect("g-properties-changed", lambda *_: self.tell())
        self.tell()

    def tell(self):
        value = self.proxy.get_cached_property("Displays") if self.proxy else None
        self.found = televisions(value.unpack() if value else [])
        say(found=[{k: t[k] for k in ("id", "name", "way")} for t in self.found], direct=self.has_direct())

    def has_direct(self):
        kinds = store_list.run("nmcli", "-t", "-f", "TYPE", "device", seconds=10).stdout.splitlines()
        return "wifi-p2p" in kinds

    def stop_daemon(self):
        if self.daemon is None:
            return
        self.Gio.bus_unwatch_name(self.watch)
        self.proxy = None
        self.daemon.terminate()
        self.reap(self.daemon)
        self.daemon = None

    def reap(self, process):
        try:
            process.wait(ENDS_WITHIN)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait()

    def start(self, ident):
        chosen = next((t for t in self.found if t["id"] == ident), None)
        if chosen is None or self.chosen is not None:
            return
        self.chosen = chosen
        self.turn += 1
        self.state("connecting")
        if firewall_is_on():
            self.open_wall("cast")
        else:
            self.send()

    def open_wall(self, verb):
        if self.chosen is None or self.stream is not None:
            return
        turn = self.turn

        def answered(process, result):
            _, _, words = process.communicate_utf8_finish(result)
            code = process.get_exit_status() if process.get_if_exited() else -1
            if code == 0:
                self.opened = True
            if turn != self.turn or self.chosen is None:
                self.close_wall()
            elif code == 0:
                self.send()
            elif code == NOT_HOME and verb == "cast":
                self.state("asking")
            elif code in NOT_ALLOWED:
                self.done()
            else:
                self.done((words or "").strip())

        flags = self.Gio.SubprocessFlags.STDERR_PIPE | self.Gio.SubprocessFlags.STDOUT_SILENCE
        asked = self.Gio.Subprocess.new(["pkexec", WALL, verb, self.chosen["where"]], flags)
        asked.communicate_utf8_async(None, None, answered)

    def close_wall(self):
        if self.opened:
            self.opened = False
            subprocess.run(["pkexec", WALL, "cast-close"], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=60)

    def send(self):
        self.state("connecting")
        self.usual_sound = store_list.run("pactl", "get-default-sink", seconds=5).stdout.strip()
        stream = subprocess.Popen([*ENDS_WITH_US, self.engine / "gnome-network-displays-stream", self.chosen["uri"]], stdin=subprocess.DEVNULL,
                                  stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env={**os.environ, "G_MESSAGES_DEBUG": "all", "LC_ALL": "C.UTF-8"})
        self.stream, self.why = stream, ""
        self.lines(stream.stdout.fileno(), self.streamed, lambda: self.stream_ended(stream))

    def streamed(self, line):
        state = STATE.search(line)
        if state and state[1] == "STREAMING":
            self.showing()
        elif state and state[1] == "ERROR":
            self.why = "lost"
        elif NOT_CHOSEN in line:
            self.why = "nothing"

    def showing(self):
        self.state("showing")
        if self.chosen["way"] != "direct":
            self.close_wall()
        for sink in self.sounds():
            store_list.run("pactl", "set-default-sink", sink, seconds=5)
        if not self.wanted:
            self.stop_daemon()

    def sounds(self):
        rows = (line.split("\t") for line in store_list.run("pactl", "list", "short", "sinks", seconds=5).stdout.splitlines())
        return [r[1] for r in rows if len(r) > 1 and r[1].startswith(SOUND)]

    def stream_ended(self, stream):
        if self.stream is stream:
            self.done({"": "lost", "nothing": ""}.get(self.why, self.why))

    def end(self):
        if self.chosen is not None:
            self.done()

    def done(self, error=""):
        self.turn += 1
        name, self.chosen = self.chosen["name"], None
        stream, self.stream = self.stream, None
        if stream is not None:
            stream.terminate()
            self.reap(stream)
            self.quiet()
        self.close_wall()
        say(state="failed" if error else "", name=name, error=error)
        if not self.wanted:
            self.stop_daemon()

    def quiet(self):
        """Its sound goes with it; after a kill it would stay"""
        for line in store_list.run("pactl", "list", "short", "modules", seconds=5).stdout.splitlines():
            if f"sink_name={SOUND}" in line:
                store_list.run("pactl", "unload-module", line.split("\t")[0], seconds=5)
        if self.usual_sound:
            store_list.run("pactl", "set-default-sink", self.usual_sound, seconds=5)

    def state(self, word):
        say(state=word, name=self.chosen["name"], error="")


def serve():
    import gi
    gi.require_version("Gio", "2.0")
    from gi.repository import Gio, GLib
    Session(Gio, GLib).run()


if __name__ == "__main__":
    if sys.argv[1:] == ["serve"]:
        serve()
        sys.exit()
    store_list.hooks.serve({"look": look, "install": install})
