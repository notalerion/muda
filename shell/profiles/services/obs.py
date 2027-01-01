#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Talks to OBS through its own remote control (obs-websocket 5, part of OBS), on this computer only.
#   obs.py                 stays; orders come in as JSON lines, the state goes out as JSON lines:
#                          { "do": "record" | "stop" | "pause" | "stream" | "replay" | "save" | "camera" }
#                          { "do": "scene", "name": ... }   { "do": "setup" }
#                          each with "folder" and "usual": where our own profile saves, and where while that cannot be used
#   obs.py theme FILE      { "name", "dark", "vars" } on stdin becomes the theme file FILE of OBS
#   obs.py theme-use       chooses that theme; only while OBS is closed
# The port and the password are the ones OBS made. They are read from its file for every connection
# and forgotten: never shown, written, logged or handed to another program.
import base64
import ctypes
import hashlib
import json
import os
import re
import select
import shutil
import socket
import struct
import sys
import time
from pathlib import Path

sys.path.insert(0, os.environ.get("MUDA_MODULES_ROOT") or str(Path(__file__).resolve().parents[3] / "modules"))
import hooks  # noqa: E402

HOME = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "obs-studio"
OURS = "Muda"
THEME_ID = "org.muda.Style"


def say(**state):
    print(json.dumps(state), flush=True)


def running():
    for comm in Path("/proc").glob("[0-9]*/comm"):
        try:
            if comm.read_text().strip() == "obs" and comm.stat().st_uid == os.getuid():
                return True
        except OSError:
            pass
    return False


class Closed(Exception):
    pass


class Refused(Exception):
    pass


class Socket:
    """The little of RFC 6455 that is needed: text messages, one at a time"""

    def __init__(self, port):
        self.raw = socket.create_connection(("127.0.0.1", port), 3)
        self.raw.settimeout(20)
        key = base64.b64encode(os.urandom(16)).decode()
        self.raw.sendall((f"GET / HTTP/1.1\r\nHost: 127.0.0.1:{port}\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
                          f"Sec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\nSec-WebSocket-Protocol: obswebsocket.json\r\n\r\n").encode())
        self.left = b""
        while b"\r\n\r\n" not in self.left:
            self.fill()
        head, self.left = self.left.split(b"\r\n\r\n", 1)
        want = base64.b64encode(hashlib.sha1((key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").encode()).digest())
        if b" 101 " not in head.split(b"\r\n")[0] or want not in head:
            raise Closed

    def fill(self):
        more = self.raw.recv(65536)
        if not more:
            raise Closed
        self.left += more

    def take(self, count):
        while len(self.left) < count:
            self.fill()
        out, self.left = self.left[:count], self.left[count:]
        return out

    def send(self, data, kind=1):
        size = len(data)
        head = bytes([0x80 | kind]) + (bytes([0x80 | size]) if size < 126 else bytes([0xFE]) + struct.pack(">H", size) if size < 65536 else bytes([0xFF]) + struct.pack(">Q", size))
        mask = os.urandom(4)
        self.raw.sendall(head + mask + bytes(b ^ mask[i % 4] for i, b in enumerate(data)))

    def read(self):
        text = b""
        while True:
            first, second = self.take(2)
            size = second & 0x7F
            if size == 126:
                size = struct.unpack(">H", self.take(2))[0]
            elif size == 127:
                size = struct.unpack(">Q", self.take(8))[0]
            if size > 32 << 20:
                raise Closed
            data = self.take(size)
            kind = first & 0x0F
            if kind == 8:
                raise Closed
            if kind == 9:
                self.send(data, 10)
            elif kind in (0, 1, 2):
                text += data
                if first & 0x80:
                    return json.loads(text)


class Obs:
    def __init__(self):
        try:
            own = json.loads((HOME / "plugin_config/obs-websocket/config.json").read_text())
        except (OSError, ValueError):
            raise Refused("disabled")
        if not own.get("server_enabled"):
            raise Refused("disabled")
        self.number = 0
        self.events = []
        self.ws = Socket(int(own.get("server_port", 4455)))
        hello = self.ws.read()["d"]
        # Outputs, scenes, configuration and general
        me = {"rpcVersion": 1, "eventSubscriptions": 1 | 2 | 4 | 64}
        if "authentication" in hello:
            sha = lambda text: base64.b64encode(hashlib.sha256(text.encode()).digest()).decode()
            part = hello["authentication"]
            me["authentication"] = sha(sha(str(own.get("server_password", "")) + part["salt"]) + part["challenge"])
        self.ws.send(json.dumps({"op": 1, "d": me}).encode())
        try:
            if self.ws.read().get("op") != 2:
                raise Refused("password")
        except Closed:
            raise Refused("password") from None

    def ask(self, what, **data):
        self.number += 1
        self.ws.send(json.dumps({"op": 6, "d": {"requestType": what, "requestId": str(self.number), "requestData": data}}).encode())
        while True:
            answer = self.ws.read()
            if answer["op"] == 5:
                self.events.append(answer["d"])
            elif answer["op"] == 7 and answer["d"]["requestId"] == str(self.number):
                status = answer["d"]["requestStatus"]
                return answer["d"].get("responseData") or {} if status["result"] else None

    def state(self):
        record = self.ask("GetRecordStatus") or {}
        stream = self.ask("GetStreamStatus") or {}
        scenes = self.ask("GetSceneList") or {}
        profiles = self.ask("GetProfileList") or {}
        replay = self.ask("GetReplayBufferStatus") or {}
        camera = self.ask("GetVirtualCamStatus") or {}
        say(state="on", recording=bool(record.get("outputActive")), paused=bool(record.get("outputPaused")), recordMs=record.get("outputDuration", 0),
            streaming=bool(stream.get("outputActive")), streamMs=stream.get("outputDuration", 0),
            replay=bool(replay.get("outputActive")),
            camera=bool(camera.get("outputActive")),
            scene=scenes.get("currentProgramSceneName", ""), scenes=[s["sceneName"] for s in reversed(scenes.get("scenes", []))],
            profiles=profiles.get("profiles", []))

    def order(self, order):
        what = order.get("do")
        simple = {"record": "StartRecord", "stop": "StopRecord", "pause": "ToggleRecordPause", "stream": "ToggleStream",
                  "replay": "ToggleReplayBuffer", "save": "SaveReplayBuffer", "camera": "ToggleVirtualCam"}
        if what in ("record", "replay") and (self.ask("GetProfileList") or {}).get("currentProfileName") == OURS:
            self.ask("SetProfileParameter", parameterCategory="AdvOut", parameterName="RecFilePath", parameterValue=self.place(order))
        if what in simple:
            if self.ask(simple[what]) is None:
                say(failed=what)
        elif what == "scene":
            self.ask("SetCurrentProgramScene", sceneName=order["name"])
        elif what == "setup":
            say(setup=self.setup(self.place(order)))

    def place(self, order):
        folder, usual = Path(order["folder"]), Path(order["usual"])
        there = hooks.place(folder, usual, hooks.ROOM_FOR_VIDEO)
        if there != folder:
            say(instead=str(there))
        return str(there)

    def use(self, name):
        # OBS refuses while it records; a scene collection of the same name belongs to it
        self.ask("SetCurrentProfile", profileName=name)
        if name in (self.ask("GetSceneCollectionList") or {}).get("sceneCollections", []):
            self.ask("SetCurrentSceneCollection", sceneCollectionName=name)

    def setup(self, folder):
        """A profile and scenes of ours, made by OBS itself, beside the user's own"""
        before = self.ask("GetProfileList") or {}
        if OURS in before.get("profiles", []):
            self.use(OURS)
            return "there"
        if (self.ask("GetRecordStatus") or {}).get("outputActive") or (self.ask("GetStreamStatus") or {}).get("outputActive"):
            return "busy"
        video = self.ask("GetVideoSettings") or {}
        if self.ask("CreateProfile", profileName=OURS) is None:
            return "failed"
        encoder, settings = best_encoder()
        values = [("Output", "Mode", "Advanced"), ("AdvOut", "RecType", "Standard"), ("AdvOut", "RecFormat2", "hybrid_mp4"),
                  # Track 1 everything, 2 the computer, 3 the microphone
                  ("AdvOut", "RecTracks", "7"), ("AdvOut", "Track2Name", "Computer"), ("AdvOut", "Track3Name", "Microphone"), ("AdvOut", "RecRB", "true"), ("AdvOut", "RecRBTime", "30")]
        if encoder:
            values.append(("AdvOut", "RecEncoder", encoder))
        values.append(("AdvOut", "RecFilePath", folder))
        # Taken over when the profile is loaded again, below. The size is that of the profile in use
        for key, names in (("baseWidth", ("BaseCX", "OutputCX")), ("baseHeight", ("BaseCY", "OutputCY"))):
            values += [("Video", name, str(video[key])) for name in names if key in video]
        values += [("Video", "FPSType", "0"), ("Video", "FPSCommon", "60")]
        for part, name, value in values:
            self.ask("SetProfileParameter", parameterCategory=part, parameterName=name, parameterValue=value)
        made = HOME / "basic/profiles" / OURS
        if encoder and made.is_dir():
            (made / "recordEncoder.json").write_text(json.dumps(settings))
        scenes = (self.ask("GetSceneCollectionList") or {}).get("sceneCollections", [])
        if OURS not in scenes and self.ask("CreateSceneCollection", sceneCollectionName=OURS) is not None:
            kinds = (self.ask("GetInputKindList") or {}).get("inputKinds", [])
            kind = next((k for k in ("pipewire-screen-capture-source", "pipewire-desktop-capture-source") if k in kinds), "")
            scene = (self.ask("GetSceneList") or {}).get("currentProgramSceneName", "")
            if kind and scene:
                self.ask("CreateInput", sceneName=scene, inputName="Screen", inputKind=kind, inputSettings={"ShowCursor": True})
            special = self.ask("GetSpecialInputs") or {}
            for name, track in (("desktop1", 2), ("mic1", 3)):
                if special.get(name):
                    self.ask("SetInputAudioTracks", inputName=special[name], inputAudioTracks={str(n): n in (1, track) for n in range(1, 7)})
        # The encoder's file is read when the profile is loaded
        back = before.get("currentProfileName")
        if back:
            self.ask("SetCurrentProfile", profileName=back)
            self.ask("SetCurrentProfile", profileName=OURS)
        return "made"


def best_encoder():
    """Only one that is sure to work: OBS stops with a question about an encoder it does not have.
    Without one it keeps its own choice, the processor"""
    if Path("/proc/driver/nvidia/version").exists():
        try:
            ctypes.CDLL("libnvidia-encode.so.1")
            return "obs_nvenc_h264_tex", {"rate_control": "CQP", "cqp": 20}
        except OSError:
            pass
    for node in sorted(Path("/dev/dri").glob("renderD*")):
        said = hooks.asked(["vainfo", "--display", "drm", "--device", str(node)], 5)[1]
        if re.search(r"VAProfileH264\w+\s*:\s*VAEntrypointEncSlice", said):
            return "ffmpeg_vaapi_tex", {"rate_control": "CQP", "qp": 20, "vaapi_device": str(node)}
    return "", {}


def orders(rest):
    data = os.read(0, 65536)
    if not data:
        raise SystemExit
    *lines, rest = (rest + data).split(b"\n")
    out = []
    for line in lines:
        try:
            out.append(json.loads(line))
        except ValueError:
            pass
    return out, rest


def stay():
    waiting, rest = [], b""
    asked = 0
    while True:
        try:
            obs = Obs()
        except Refused as why:
            say(state=str(why))
            return
        except (OSError, Closed, ValueError, KeyError):
            # Not there (yet). An order starts it; it gets 40 seconds
            if select.select([0], [], [], 1)[0]:
                new, rest = orders(rest)
                waiting += new
            if not asked and waiting and not running():
                if not shutil.which("obs"):
                    say(state="missing")
                    return
                say(state="start")
                asked = time.monotonic()
            elif not asked:
                if not waiting and not running():
                    say(state="off")
                    return
                asked = time.monotonic()
            elif time.monotonic() - asked > 40:
                say(state="silent")
                return
            continue
        try:
            # It answers before all of it is loaded
            for _ in range(60):
                if obs.ask("GetSceneList") is not None:
                    break
                time.sleep(0.5)
            for order in waiting:
                obs.order(order)
            waiting = []
            obs.state()
            while True:
                ready = [obs.ws] if obs.ws.left else select.select([0, obs.ws.raw], [], [])[0]
                if 0 in ready:
                    new, rest = orders(rest)
                    for order in new:
                        obs.order(order)
                else:
                    event = obs.ws.read()
                    if event.get("op") == 5:
                        obs.events.append(event["d"])
                kinds = {e.get("eventType") for e in obs.events}
                obs.events = []
                for_us = {"RecordStateChanged", "StreamStateChanged", "ReplayBufferStateChanged", "VirtualcamStateChanged", "CurrentProgramSceneChanged",
                          "SceneListChanged", "SceneCreated", "SceneRemoved", "SceneNameChanged", "CurrentProfileChanged", "ProfileListChanged", "CurrentSceneCollectionChanged"}
                if kinds & for_us or 0 in ready:
                    obs.state()
        except (OSError, Closed):
            say(state="off")
            return


def theme(file):
    look = json.load(sys.stdin)
    colour = re.compile(r"#[0-9a-fA-F]{6}")
    lines = [f"    --{name}: {value};" for name, value in look["vars"].items() if re.fullmatch(r"[a-z0-9_]+", name) and (colour.fullmatch(value) or re.fullmatch(r"\d+px", value))]
    base = "com.obsproject.Yami" if look["dark"] else "com.obsproject.Yami.Light"
    text = f"""/* Made by muda from the active style; written again when the style changes */
@OBSThemeMeta {{
    name: 'Muda';
    id: '{THEME_ID}';
    extends: '{base}';
    author: 'muda';
    dark: '{"true" if look["dark"] else "false"}';
}}

@OBSThemeVars {{
""" + "\n".join(lines) + "\n}\n"
    file = Path(file)
    if not file.exists() or file.read_text() != text:
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(text)


def theme_use():
    if running():
        return say(ok=False, error="running")
    file = HOME / "user.ini"
    try:
        text = file.read_text()
    except OSError:
        return say(ok=False, error="first")
    if f"Theme={THEME_ID}" in text:
        return say(ok=True)
    backup = file.with_name("user.ini.before-muda")
    if not backup.exists():
        shutil.copy2(file, backup)
    if re.search(r"(?m)^\[Appearance\]", text):
        head, tail = re.split(r"(?m)^\[Appearance\][^\n]*\n", text, maxsplit=1)
        part, *others = re.split(r"(?m)^(?=\[)", tail, maxsplit=1)
        part = re.sub(r"(?m)^Theme=.*\n?", "", part)
        text = f"{head}[Appearance]\nTheme={THEME_ID}\n{part}{''.join(others)}"
    else:
        text = f"{text.rstrip()}\n\n[Appearance]\nTheme={THEME_ID}\n"
    work = file.with_name("user.ini.part")
    work.write_text(text)
    work.replace(file)
    say(ok=True)


if sys.argv[1:2] == ["theme"]:
    theme(sys.argv[2])
elif sys.argv[1:2] == ["theme-use"]:
    theme_use()
else:
    stay()
