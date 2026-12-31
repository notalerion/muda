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

    readonly property int panelIn: Math.round(250 * root.factor)
    readonly property int panelOut: Math.round(120 * root.factor)
    readonly property int move: root.off ? 0 : Math.round(167 * root.scale)
    readonly property int menuIn: root.off ? 0 : Math.round(250 * root.scale)
    readonly property int menuOut: root.off ? 0 : Math.round(120 * root.scale)
    readonly property int toastIn: root.off ? 0 : Math.round(333 * root.scale)
    readonly property int fade: Math.round(83 * root.factor)

    readonly property list<real> enter: [0, 0, 0, 1, 1, 1]
    readonly property list<real> exit: [0.2, 0.4, 0.6, 1, 1, 1]
}
