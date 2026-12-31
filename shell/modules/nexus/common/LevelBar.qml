// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at the bars of hardware/DisksPage.qml and at Dots.qml of the style nothing
import QtQuick
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.modules.nexus

StyledRect {
    id: root

    property real level: 0
    property bool empty: false

    radius: Tokens.rounding.extraSmall
    color: kitLoader.used ? "transparent" : root.empty ? Colours.layer(Colours.palette.surfaceContainerHighest, 2) : Colours.palette.secondaryContainer

    StyledRect {
        visible: !kitLoader.used
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: parent.width * root.level
        radius: parent.radius
        color: Colours.palette.primary
    }

    KitLoader {
        id: kitLoader

        row: root
        name: "LevelBar"
    }
}
