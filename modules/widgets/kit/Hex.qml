// SPDX-License-Identifier: GPL-3.0-or-later
// A crystal in a setting of brass, over a plate, filled from below as far as `value` (shaders/hex-gem.frag)
import QtQuick

Forge {
    id: root

    property real value: 1
    property real bad: 0 // 1: violet
    property real kindOf: 0 // another stone
    property vector2d joined: Qt.vector2d(0, 0) // to a neighbour on the left, on the right

    // The number on the plate, in our own numerals
    digits: {
        const n = Math.round(root.value * 100);
        return Qt.vector3d(n > 99 ? 1 : -1, n > 9 ? Math.floor(n / 10) % 10 : -1, n % 10);
    }
    implicitWidth: 130
    implicitHeight: 196
    fragmentShader: Qt.resolvedUrl("shaders/hex-gem.frag.qsb")
}
