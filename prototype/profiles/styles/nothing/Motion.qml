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

    function time(ms: real): int {
        return Math.round(ms * root.scale);
    }

    function fading(ms: real): int {
        return Math.round(ms * root.factor);
    }

    readonly property int panelIn: root.fading(180)
    readonly property int panelOut: root.fading(120)
    readonly property int glide: root.time(320)
    readonly property int fade: root.fading(90)

    readonly property list<real> enter: [0.215, 0.61, 0.355, 1, 1, 1]
    readonly property list<real> exit: [0.215, 0.61, 0.355, 1, 1, 1]
}
