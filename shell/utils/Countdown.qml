// SPDX-License-Identifier: GPL-3.0-or-later
// The seconds somebody has to answer. `over` comes while `left` is still 1, then it is 0
// From: ../profiles/services/inputs.qml
import QtQuick

Timer {
    id: root

    property int left: 0

    signal over

    interval: 1000
    repeat: true
    running: root.left > 0
    onTriggered: {
        if (root.left === 1)
            root.over();
        root.left = Math.max(0, root.left - 1);
    }
}
