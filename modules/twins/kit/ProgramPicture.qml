// SPDX-License-Identifier: GPL-3.0-or-later
// From: Frame.qml and ../notepad.qml, which each drew it
// The small picture of a program in its title row, without colour where the style has none
import QtQuick
import QtQuick.Effects

Image {
    id: root

    property bool grey: false

    width: 16
    height: 16
    sourceSize: Qt.size(48, 48)
    mipmap: true
    layer.enabled: root.grey
    layer.effect: MultiEffect {
        saturation: -1
        brightness: 0.2
    }
}
