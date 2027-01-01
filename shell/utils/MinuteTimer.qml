// SPDX-License-Identifier: GPL-3.0-or-later
// From: shell/services/Later.qml, StopAfter.qml and Power.qml, which each had their own. Fires where the whole minutes that are left change
import QtQuick
import Quickshell

Timer {
    id: root

    property real leftThen: 0
    readonly property ElapsedTimer since: ElapsedTimer {}

    function wait(left: real, early = 0): int {
        root.leftThen = left;
        root.since.restart();
        root.interval = Math.max(200, Math.min(left - early, left % 60000 + 20));
        root.restart();
        return Math.ceil(left / 60000);
    }

    function endNow(): real {
        return Date.now() + root.leftThen - root.since.elapsedMs();
    }
}
