// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/osd, where windows and nothing had each their own
// Volume, microphone or brightness just after a change, without a look: which one, on which screen, for how long. The bus can
// hold it open: "osd" open stays, the event "osd.trigger" { kind } shows it once.
import QtQuick
import Quickshell

Scope {
    id: root

    required property var services
    required property var bus
    required property string screenName
    property bool committed: false
    property var kinds: ["volume", "mic", "brightness"]
    property int time: 2000
    property int leaveTime: 0

    property string kind: "volume"
    property bool shown: false
    property bool held: false
    property bool settled: false
    property real brightness: 1
    readonly property bool standing: root.committed && (root.shown || leaving.running)
    readonly property bool muted: Boolean(root.kind === "volume" ? root.services.audio?.muted : root.kind === "mic" && root.services.audio?.micMuted)
    readonly property real value: Math.max(0, Number((root.kind === "brightness" ? root.brightness : root.kind === "mic" ? root.services.audio?.micVolume : root.services.audio?.volume) ?? 0))

    function show(kind: string, hold: bool): void {
        if (!root.committed || (!hold && root.bus.isOpen("quickSettings", root.screenName)))
            return;
        root.kind = root.kinds.includes(kind) ? kind : "volume";
        if (root.kind === "brightness")
            root.brightness = root.services.brightness.levelFor(root.screenName) ?? 1;
        root.held = root.held || hold;
        root.shown = true;
        leaving.stop();
        if (root.held)
            staying.stop();
        else
            staying.restart();
    }

    function leave(): void {
        root.held = false;
        staying.stop();
        if (root.shown && root.leaveTime > 0)
            leaving.restart();
        root.shown = false;
    }

    function heard(kind: string): void {
        if (root.settled && root.kinds.includes(kind) && root.services.displays.shows(root.screenName))
            root.show(kind, false);
    }

    function isHere(screenName: string): bool {
        return screenName === "" || screenName === root.screenName;
    }

    function begin(): void {
        if (root.committed && root.bus.isOpen("osd", root.screenName))
            root.show(root.kind, true);
    }

    Component.onCompleted: root.begin()
    onCommittedChanged: {
        if (root.committed)
            return root.begin();
        root.leave();
        root.settled = false;
    }

    // PipeWire tells the volume it finds at the start as a change
    Timer {
        interval: 1000
        running: root.committed && !root.settled
        onTriggered: root.settled = true
    }

    Timer {
        id: staying

        interval: root.time
        onTriggered: root.leave()
    }

    Timer {
        id: leaving

        interval: root.leaveTime
    }

    Connections {
        target: root.services.audio ?? null

        function onVolumeChanged(): void {
            root.heard("volume");
        }

        function onMutedChanged(): void {
            root.heard("volume");
        }

        function onMicVolumeChanged(): void {
            root.heard("mic");
        }

        function onMicMutedChanged(): void {
            root.heard("mic");
        }
    }

    Connections {
        target: root.services.brightness ?? null

        function onLevelChanged(screenName: string): void {
            if (root.settled && root.isHere(screenName))
                root.show("brightness", false);
        }
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot !== "osd" || !root.isHere(screenName))
                return;
            if (isOpen)
                root.show(root.kind, true);
            else
                root.leave();
        }

        function onEvent(topic: string, screenName: string, payload: var): void {
            if (topic === "osd.trigger" && root.isHere(screenName))
                root.show(String(payload?.kind ?? "volume"), false);
        }
    }
}
