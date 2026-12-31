// SPDX-License-Identifier: GPL-3.0-or-later
// "What is new": one card, once, after the first sign-in on a new version, and again from Settings, Updates.
// The words are data of the release, shell/assets/whats-new.json; docs/WHATS-NEW.md says how they are written.
// Same file in shell/profiles/services and prototype/profiles/services.
// New: looked at firstStart.qml (its window waits for answers) and the notice of updates.qml (one line, one button).
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    required property var firstStart
    property bool locked: false
    property var occupied: () => false
    // { page: name => ..., program: role => ..., report: () => ... }: what the buttons may open
    property var ways: ({})

    property bool open: false
    property bool asked: false
    property var release: null
    property int seen: -1

    readonly property var points: (root.release?.points ?? []).filter(p => p.title && root.ways[root.wayOf(p)]).slice(0, 3)
    readonly property bool available: root.points.length > 0
    readonly property bool unseen: root.firstStart.read && root.seen >= 0 && root.available && root.release.number > root.seen
    readonly property bool freshComputer: root.firstStart.stored.wanted === true

    function wayOf(point: var): string {
        return String(point.open ?? "").split(":")[0];
    }

    function show(): void {
        root.asked = true;
        root.open = root.available;
    }

    function comeByItself(): void {
        root.asked = false;
        root.open = true;
        root.remember();
    }

    function close(): void {
        root.open = false;
    }

    function follow(point: var): void {
        root.close();
        root.ways[root.wayOf(point)](String(point.open).split(":")[1] ?? "");
    }

    function remember(): void {
        root.seen = root.release.number;
        seenFile.setText(JSON.stringify({ version: 1, seen: root.seen }));
    }

    function parsed(text: string): var {
        try {
            return JSON.parse(text);
        } catch (e) {
            return null;
        }
    }

    function skipOnFreshComputer(): void {
        if (root.unseen && root.freshComputer)
            root.remember();
    }

    onUnseenChanged: Qt.callLater(root.skipOnFreshComputer)

    Timer {
        interval: 15000
        repeat: true
        running: root.unseen && !root.freshComputer && !root.locked
        onTriggered: {
            if (!root.occupied())
                root.comeByItself();
        }
    }

    FileView {
        path: Quickshell.shellPath("assets/whats-new.json")
        printErrors: false
        onLoaded: root.release = root.parsed(text())
    }

    FileView {
        id: seenFile

        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/muda/whats-new.json`
        atomicWrites: true
        printErrors: false
        onLoaded: root.seen = Number(root.parsed(text())?.seen) || 0
        onLoadFailed: root.seen = 0
    }

    IpcHandler {
        target: "whatsNew"

        function open(): void {
            root.show();
        }
    }
}
