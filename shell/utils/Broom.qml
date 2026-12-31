// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at Quickshell and QQmlEngine; neither cleans up by itself while the shell stands still.
pragma Singleton

import QtQuick
import Quickshell
import Caelestia

Singleton {
    id: root

    readonly property int closedPanelsAreGone: 65000
    property bool used: false

    function opened(): void {
        root.used = true;
        calm.stop();
    }

    function closed(): void {
        if (root.used)
            calm.restart();
    }

    function sweep(): void {
        calm.stop();
        root.used = false;
        rounds.left = 2;
        rounds.restart();
    }

    Timer {
        id: calm

        interval: root.closedPanelsAreGone
        onTriggered: root.sweep()
    }

    Timer {
        id: rounds

        property int left: 0

        interval: 2500
        onTriggered: {
            CUtils.tidy();
            rounds.left -= 1;
            if (rounds.left > 0)
                rounds.restart();
        }
    }
}
