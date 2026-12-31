// SPDX-License-Identifier: GPL-3.0-or-later
// Every time and curve of the windows style, in one place. Where they come from: docs/MOTION.md
pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    // Speed chosen in Settings: 1 normal, more is calmer, less is quicker, 0 is no movement (fades stay)
    readonly property real scale: Math.max(0, Number(Looks.services?.system?.motionScale ?? 1))
    readonly property bool off: root.scale === 0
    readonly property real factor: root.off ? 1 : root.scale

    function time(ms: real): int {
        return Math.round(ms * root.scale);
    }

    function fading(ms: real): int {
        return Math.round(ms * root.factor);
    }

    readonly property int panelIn: root.fading(250)
    readonly property int panelOut: root.fading(120)
    readonly property int move: root.time(167)
    readonly property int menuIn: root.time(250)
    readonly property int menuOut: root.time(120)
    readonly property int toastIn: root.time(333)
    readonly property int fade: root.fading(83)

    // Pixels in a second, for what follows a value
    readonly property real velocity: root.off ? 1e6 : 850 / root.scale

    readonly property list<real> enter: [0, 0, 0, 1, 1, 1]
    readonly property list<real> exit: [0.2, 0.4, 0.6, 1, 1, 1]
    readonly property list<real> quick: [0, 1, 1, 1, 1, 1]
    readonly property list<real> late: [1, 0, 1, 1, 1, 1]
    readonly property list<real> even: [0.42, 0, 0.58, 1, 1, 1]
    readonly property list<real> settle: [0.1, 0.9, 0.2, 1, 1, 1]
    readonly property list<real> scroll: [0, 0, 0.25, 1, 1, 1]
}
