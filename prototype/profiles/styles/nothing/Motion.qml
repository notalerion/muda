// SPDX-License-Identifier: GPL-3.0-or-later
// Every time and curve of the nothing style, in one place: short, straight, no bounce. docs/MOTION.md
pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    // Given by the parts, because a style has no way to the services by itself
    property var services: null

    // Speed chosen in Settings: 1 normal, more is calmer, less is quicker, 0 is no movement (fades stay)
    readonly property real scale: Math.max(0, Number(root.services?.system?.motionScale ?? 1))
    readonly property bool off: root.scale === 0
    readonly property real factor: root.off ? 1 : root.scale

    readonly property int panelIn: Math.round(180 * root.factor)
    readonly property int panelOut: Math.round(140 * root.factor)
    readonly property int glide: root.off ? 0 : Math.round(320 * root.scale)
    readonly property int fade: Math.round(90 * root.factor)

    readonly property list<real> enter: [0.215, 0.61, 0.355, 1, 1, 1]
    readonly property list<real> exit: [0.55, 0.055, 0.675, 0.19, 1, 1]
}
