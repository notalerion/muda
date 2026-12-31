// SPDX-License-Identifier: GPL-3.0-or-later
// New: the clock Stats.qml had for each widget; two clocks draw the whole desktop twice
pragma Singleton

import QtQuick

QtObject {
    id: root

    property int holders: 0
    readonly property int every: 3530

    signal beat()

    readonly property Timer clock: Timer {
        running: root.holders > 0
        interval: 1200
        repeat: true
        onRunningChanged: interval = 1200
        onTriggered: {
            root.beat();
            const left = root.every - Date.now() % root.every;
            interval = left < 200 ? left + root.every : left;
        }
    }
}
