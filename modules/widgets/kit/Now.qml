// SPDX-License-Identifier: GPL-3.0-or-later
// The time now, renewed on the minute while `live`, or on the second
import QtQuick
import Quickshell

QtObject {
    id: root

    property bool live: false
    property bool seconds: false
    readonly property date date: root.clock.date
    readonly property SystemClock clock: SystemClock {
        enabled: root.live
        precision: root.seconds ? SystemClock.Seconds : SystemClock.Minutes
    }
}
