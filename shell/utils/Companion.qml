// SPDX-License-Identifier: GPL-3.0-or-later
// A program that runs as long as it is wanted and is started again when it ends by itself, each time a little later
// From: ../profiles/services/clipboard.qml
import QtQuick
import Quickshell.Io

Process {
    id: root

    property bool wanted: true
    property bool missing: false
    property int notInstalled: 127
    property real began: 0
    // How often in a row it ended within a minute: the pause grows with it
    property int ends: 0
    // The binding of `running` is gone once a process ended by itself
    readonly property Timer again: Timer {
        interval: Math.min(300, 2.5 * 2 ** root.ends) * 1000
        onTriggered: {
            root.running = Qt.binding(() => root.wanted);
            root.back();
        }
    }

    signal back

    running: root.wanted
    onStarted: root.began = Date.now()
    onExited: code => { // qmllint disable signal-handler-parameters
        root.missing = code === root.notInstalled;
        if (root.wanted && !root.missing) {
            root.ends = Date.now() - root.began > 60000 ? 0 : root.ends + 1;
            root.again.start();
        }
    }
}
