// SPDX-License-Identifier: GPL-3.0-or-later
// Copies, moves and emptyings that run now, in a file manager or on the desktop.
// New: looked at the inhibitors of PowerManager (a name and a reason, but no end and no fault) and KIO's job trackers
pragma Singleton

import QtQuick
import Quickshell
import Caelestia.Models
import Caelestia.Services

Singleton {
    id: root

    // Set by services/files.qml while the desktop itself is at one
    property bool onDesktop: false
    readonly property var managers: Object.entries(programs.entries).filter(([id, said]) => said.busy && root.isFileManager(id)).map(([, said]) => said)
    readonly property bool busy: root.onDesktop || root.managers.length > 0
    // A moment longer than busy: one may follow the other, and a fault is heard first
    property bool running: false
    // Since this shell started
    property bool seen: false
    // 0 to 1 of the one that is least far, -1 when nobody knows
    readonly property real progress: root.onDesktop || root.managers.length === 0 ? -1 : Math.min(...root.managers.map(said => said.progress))
    readonly property LauncherEntries programs: LauncherEntries {}

    signal broke

    function isFileManager(id: string): bool {
        return id === "org.kde.dolphin" || Boolean(ProgramFiles.heuristicLookup(id)?.categories.includes("FileManager"));
    }

    onBusyChanged: {
        if (root.busy) {
            ending.stop();
            root.running = true;
            root.seen = true;
        } else {
            ending.restart();
        }
    }

    Connections {
        target: root.programs
        ignoreUnknownSignals: true

        function onBroke(id: string): void {
            if (root.isFileManager(id))
                root.broke();
        }
    }

    Timer {
        id: ending

        interval: 1500
        onTriggered: root.running = false
    }
}
