// SPDX-License-Identifier: GPL-3.0-or-later
// OBS as one of the recorders, through its own remote control: obs.py. That runs only while OBS does,
// or when something is asked of it.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.SystemTray
import Quickshell.Wayland
import qs.utils

Scope {
    id: root

    property bool installed: false
    // Where our own profile saves
    property string folder: ""

    // "off", "starting", "on", "silent" (it did not answer), "password" (refused),
    // "disabled" (its remote control is switched off, which only the user can change)
    property string state: "off"
    readonly property bool connected: root.state === "on"
    property var now: ({})
    readonly property bool recording: root.connected && Boolean(root.now.recording)
    readonly property bool paused: root.recording && Boolean(root.now.paused)
    readonly property bool streaming: root.connected && Boolean(root.now.streaming)
    readonly property bool replay: root.connected && Boolean(root.now.replay)
    readonly property bool camera: root.connected && Boolean(root.now.camera)
    readonly property string scene: root.now.scene ?? ""
    readonly property var scenes: root.connected ? root.now.scenes ?? [] : []
    readonly property string profile: root.now.profile ?? ""
    readonly property var profiles: root.connected ? root.now.profiles ?? [] : []
    // "made", "there", "busy" or "failed" after setup()
    property string setupResult: ""
    // An order OBS did not take, such as streaming without an account
    property string failed: ""
    // When the recording began, without its pauses
    property real recordedSince: 0
    property real recordedBefore: 0
    property real streamedSince: 0

    readonly property bool seen: SystemTray.items.values.some(i => /^obs/i.test(i.id)) || ToplevelManager.toplevels.values.some(t => t.appId === "com.obsproject.Studio")

    // What the panels show instead of the buttons; "" when all is well
    readonly property string problem: !root.installed ? "OBS is not installed"
        : root.state === "disabled" ? "Switch on the remote control in OBS: Tools > WebSocket Server Settings"
        : root.state === "password" ? "OBS refused the password of its remote control"
        : root.state === "silent" ? "OBS does not answer" : ""

    function order(what: string, name: string): void {
        if (!root.installed)
            return;
        root.failed = "";
        const line = JSON.stringify({ "do": what, name: name, folder: root.folder });
        if (link.running && root.connected) {
            link.write(line + "\n");
            return;
        }
        root.waiting = [...root.waiting, line];
        if (!link.running)
            link.running = true;
        else
            root.flush();
        root.state = "starting";
    }

    function open(): void {
        AppRun.start(["obs"], "");
    }

    property var waiting: []

    function flush(): void {
        for (const line of root.waiting)
            link.write(line + "\n");
        root.waiting = [];
    }

    onSeenChanged: {
        if (root.seen && !link.running)
            link.running = true;
    }

    Process {
        id: link

        command: ["python3", Qt.resolvedUrl("obs.py").toString().replace(/^file:\/\//, "")]
        stdinEnabled: true
        onStarted: root.flush()
        onExited: { // qmllint disable signal-handler-parameters
            if (root.state === "on" || root.state === "starting")
                root.state = "off";
            root.now = {};
        }
        stdout: SplitParser {
            onRead: text => {
                let said;
                try {
                    said = JSON.parse(text);
                } catch (e) {
                    return;
                }
                if (said.setup) {
                    root.setupResult = said.setup;
                } else if (said.failed) {
                    root.failed = said.failed;
                } else if (said.state === "start") {
                    AppRun.start(["obs", "--minimize-to-tray"], "");
                } else {
                    if (said.state === "on") {
                        root.recordedBefore = said.recordMs;
                        root.recordedSince = Date.now();
                        root.streamedSince = Date.now() - said.streamMs;
                    }
                    root.now = said;
                    root.state = said.state;
                }
            }
        }
    }

    // OBS in the colours of the style: a theme file of ours; which theme it uses is asked first
    property bool themed: false
    property var look: null

    signal themeChosen(ok: bool, error: string)

    readonly property string themeFile: `${Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config"}/obs-studio/themes/Muda.ovt`

    function writeTheme(): void {
        if (!root.themed || !root.look || !root.installed)
            return;
        writer.exec(["sh", "-c", 'printf %s "$3" | python3 "$1" theme "$2"', "sh", Qt.resolvedUrl("obs.py").toString().replace(/^file:\/\//, ""), root.themeFile, JSON.stringify(root.look)]);
    }

    onThemedChanged: root.writeTheme()
    onLookChanged: root.writeTheme()
    onInstalledChanged: root.writeTheme()

    Process {
        id: writer
    }

    // Only on the user's yes
    function chooseTheme(): void {
        root.themed = true;
        chooser.running = true;
    }

    Process {
        id: chooser

        command: ["python3", Qt.resolvedUrl("obs.py").toString().replace(/^file:\/\//, ""), "theme-use"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const said = JSON.parse(text);
                    root.themeChosen(said.ok, said.error ?? "");
                } catch (e) {
                    root.themeChosen(false, "failed");
                }
            }
        }
    }
}
