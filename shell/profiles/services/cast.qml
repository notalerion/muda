// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at scanner.qml (fetched at the first use) and near.qml (a program that is told things while it runs)
// The picture on a television without a cable: hold(true) while a panel is open, press() for its button, start(id), end()
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import Caelestia.Services
import qs.pieces
import qs.utils

Scope {
    id: root

    property string network: ""

    signal asked

    // Getting it: "", "asking", "installing", "ready" or "failed"
    property string step: ""
    property real download: 0
    property var installing: ({ phase: "", progress: -1 })
    // Sending: "", "asking" (a network that is not home), "connecting", "showing"
    property string state: ""
    property string name: ""
    property string error: ""
    // [{ id, name, way }], way: "direct", "miracast" or "chromecast"
    property var found: []
    property string chosen: ""
    readonly property int current: root.choices.findIndex(t => t.id === root.chosen)
    property bool direct: true
    property bool waited: false
    readonly property int readingTime: 500
    property real changedAt: 0
    property int holders: 0

    readonly property bool sending: root.state !== ""
    readonly property bool showing: root.state === "showing"
    readonly property bool busy: root.step === "" || root.step === "installing" || root.state === "connecting" || root.step === "ready" && !root.sending && root.found.length === 0 && !root.waited
    readonly property var choices: root.step === "ready" && !root.sending ? root.found : []

    readonly property string sentence: root.sending ? root.sendingWords : root.step === "ready" ? root.findingWords : root.gettingWords
    readonly property string sendingWords: ({
            asking: Tr.tr("This network is not your home. %1 can only show the picture if the firewall lets it in for some minutes.").arg(root.name),
            connecting: Tr.tr("Connecting to %1. The television may ask whether it is allowed.").arg(root.name),
            showing: Tr.tr("%1 shows your screen").arg(root.name)
        })[root.state] ?? ""
    readonly property string findingWords: root.error !== "" ? root.error : root.found.length > 0 ? "" : !root.waited ? Tr.tr("Looking for televisions...") : root.direct ? Tr.tr("No television found. Check that it is on, that screen mirroring is open on it, or that it is in the same network and Security calls this a home network.") : Tr.tr("No television found. The Wi-Fi of this computer cannot reach one directly: the television has to be in the same network, and Security has to call this a home network.")
    readonly property string gettingWords: ({
            asking: root.download > 0 ? Tr.tr("Needs the program GNOME Network Displays: %1 of libraries from the Store, then it is built here, which takes a minute or two").arg(Size.words(root.download)) : Tr.tr("Needs the program GNOME Network Displays. It is built here, which takes a minute or two"),
            installing: root.installing.phase === "password" ? Tr.tr("Waiting for the password...") : root.installing.phase === "building" ? Tr.tr("Building...") : root.installing.progress >= 0 ? Tr.tr("Installing... %1 %").arg(Math.round(root.installing.progress * 100)) : Tr.tr("Installing..."),
            failed: root.error
        })[root.step] ?? ""
    readonly property string action: root.state === "asking" ? Tr.tr("Let it in") : root.state === "connecting" ? Tr.tr("Cancel") : root.showing ? Tr.tr("End") : root.step === "asking" ? Tr.tr("Install") : root.step === "failed" ? Tr.tr("Try again") : ""

    function hold(on: bool): void {
        root.holders = Math.max(0, root.holders + (on ? 1 : -1));
        if (on)
            root.chosen = "";
        if (on && root.holders === 1 && !root.sending) {
            root.error = "";
            if (root.step !== "installing")
                root.look();
        }
    }

    function look(): void {
        root.step = "";
        helper.call(["look"], said => {
            root.download = said.download ?? 0;
            root.error = said.ok ? "" : said.error;
            root.step = !said.ok ? "failed" : said.ready ? "ready" : "asking";
        }, null);
    }

    function press(): void {
        if (Date.now() - root.changedAt < root.readingTime)
            return;
        if (root.state === "asking")
            program.tell({ do: "yes" });
        else if (root.sending)
            root.end();
        else if (root.step === "asking")
            root.install();
        else if (root.step === "failed")
            root.look();
    }

    function choose(index: int): void {
        root.chosen = root.choices[index]?.id ?? "";
    }

    function pressed(event: var): bool {
        const last = root.choices.length - 1;
        if (event.key === Qt.Key_Down)
            root.choose(Math.min(last, root.current + 1));
        else if (event.key === Qt.Key_Up)
            root.choose(Math.max(0, root.current - 1));
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
            last < 0 ? root.press() : root.current >= 0 ? root.start(root.chosen) : root.choose(0);
        else
            return false;
        return true;
    }

    function install(): void {
        root.installing = { phase: "", progress: -1 };
        root.step = "installing";
        helper.call(["install", `${Paths.modules}/../build/plugins/muda-store`], said => {
            root.error = said.ok ? "" : Tr.tr(said.error) || Tr.tr("It did not work.");
            root.step = said.ok ? "ready" : "failed";
        }, now => {
            if (now.phase !== undefined)
                root.installing = now;
        });
    }

    function start(id: string): void {
        root.error = "";
        program.tell({ do: "start", id: id });
    }

    function end(): void {
        if (root.sending)
            program.tell({ do: "end" });
    }

    function heard(said: var): void {
        if (said.found !== undefined) {
            const known = root.found.map(t => said.found.find(n => n.id === t.id)).filter(Boolean);
            root.found = [...known, ...said.found.filter(n => !known.includes(n))];
            root.direct = said.direct;
            return;
        }
        root.name = said.name;
        root.state = said.state === "failed" ? "" : said.state;
        root.error = said.state !== "failed" ? "" : said.error === "lost" ? Tr.tr("The connection to %1 has ended.").arg(said.name) : said.error;
        if (root.error !== "" && root.holders === 0)
            notices.tell(Tr.tr("Television"), root.error, "video-display", { buttons: [["default", Tr.tr("Open")]], pressed: () => root.asked() });
    }

    onActionChanged: root.changedAt = Date.now()
    onNetworkChanged: {
        if (root.found.find(t => t.name === root.name)?.way !== "direct")
            root.end();
    }

    Connections {
        target: SessionManager

        function onLockedChanged(): void {
            if (SessionManager.locked)
                root.end();
        }
        function onAboutToSleep(): void {
            root.end();
        }
    }

    readonly property bool looking: root.holders > 0
    onLookingChanged: program.tell({ do: "find", on: root.looking })

    Timer {
        interval: 8000
        running: program.running && root.looking
        onRunningChanged: root.waited = false
        onTriggered: root.waited = true
    }

    Process {
        id: program

        function tell(wish: var): void {
            if (program.running)
                program.write(JSON.stringify(wish) + "\n");
        }

        running: root.step === "ready" && (root.looking || root.sending)
        command: ["python3", `${Paths.modules}/cast/cast.py`, "serve"]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => root.heard(JSON.parse(line))
        }
        onStarted: program.tell({ do: "find", on: root.looking })
        onExited: { // qmllint disable signal-handler-parameters
            root.found = [];
            root.state = "";
        }
    }

    Process {
        running: root.showing
        stdinEnabled: true
        command: ["systemd-inhibit", "--no-ask-password", "--what=idle", `--who=${Tr.tr("Television")}`, `--why=${Tr.tr("%1 shows your screen").arg(root.name)}`, "--mode=block", "cat"]
        stderr: SplitParser {
            onRead: line => console.warn(`Television: ${line}`)
        }
    }

    Notices {
        id: notices

        app: Tr.tr("Television")
    }

    HelperProcess {
        id: helper

        script: `file://${Paths.modules}/cast/cast.py`
    }
}
