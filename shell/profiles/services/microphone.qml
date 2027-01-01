// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at the test in sound.qml and at PwNodePeakMonitor of Quickshell, which gives the level.
// Hears oneself before a call (microphone.py). It listens only while a page of a microphone is open.
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import Caelestia.I18n
import Caelestia.Services

Scope {
    id: root

    property var audio: null
    property var cleaner: null
    property string listened: ""
    // "", "speak", "play", or "plain" and "clean" one after the other
    property string stage: ""
    property string error: ""
    readonly property var device: root.audio?.sources.find(d => d.id === root.listened) ?? null
    readonly property bool open: root.device !== null && !SessionManager.locked
    readonly property real level: root.open && !root.device.muted ? Math.min(1, monitor.peak) : 0
    readonly property string stageText: ({ speak: Tr.tr("Speak now..."), play: Tr.tr("Playing..."), plain: Tr.tr("As it comes..."), clean: Tr.tr("Without echo and noise...") })[root.stage] ?? Tr.tr("Start")

    onOpenChanged: {
        if (!root.open)
            root.end();
    }

    function listen(id: string): void {
        if (id === root.listened)
            return;
        root.end();
        root.error = "";
        root.listened = id;
    }

    function end(): void {
        tester.stop();
        root.stage = "";
    }

    function tryout(): void {
        if (!root.open || root.stage !== "")
            return;
        root.error = "";
        root.stage = "speak";
        tester.call([root.listened, ...(root.cleaner?.isOn(root.listened) ? ["clean"] : [])], root.finish, said => root.stage = said.stage ?? root.stage);
    }

    function finish(said: var): void {
        root.stage = "";
        root.error = !said.ok ? said.error : said.heard ? "" : root.device?.muted ? Tr.tr("The microphone is muted.") : Tr.tr("Nothing was heard. Speak closer to it, or turn its volume up.");
    }

    PwNodePeakMonitor {
        id: monitor

        node: root.open ? root.device.modelData : null
        enabled: root.open
    }

    HelperProcess {
        id: tester

        script: "microphone.py"
    }
}
