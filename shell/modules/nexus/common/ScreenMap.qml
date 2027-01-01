// SPDX-License-Identifier: GPL-3.0-or-later
// From: pages/ScreenMap.qml of the style nothing. page: { kit, screens, shown, screen, main, chosen, drop() }
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.Scheme
import qs.modules.nexus
import qs.pieces

ScreenPlaces {
    id: root

    Layout.fillWidth: true
    Layout.preferredHeight: height

    readonly property bool bare: !SettingsKit.active || Boolean(SettingsKit.kit.bareCards)

    Rectangle {
        anchors.fill: parent
        z: -1
        visible: !root.bare
        radius: SettingsKit.numberValue("cardRadius", 4)
        color: SettingsKit.colorValue("cardColor", "transparent")
        border.width: SettingsKit.numberValue("cardBorderWidth", 1)
        border.color: SettingsKit.colorValue("cardBorderColor", "transparent")
    }

    tile: ScreenTile {
        id: tile

        places: root
        radius: root?.bare ? Tokens.rounding.medium : SettingsKit.numberValue("cardRadius", 4)
        color: tile.selected ? SettingsKit.colorValue("markColor", Colours.palette.primary) : SettingsKit.colorValue("solidBg", SettingsKit.colorValue("inputBg", Colours.palette.surfaceContainerHigh))
        border.color: SettingsKit.colorValue("inputBorder", Colours.palette.outlineVariant)

        Text {
            anchors.centerIn: parent
            text: tile.index + 1
            color: tile.selected ? SettingsKit.colorValue("markInk", Colours.palette.onPrimary) : SettingsKit.colorValue("fg", Colours.palette.onSurface)
            font: SettingsKit.kit?.dotFont ? Qt.font({ family: SettingsKit.kit.dotFont, pixelSize: 24 }) : Tokens.font.title.large
        }

        Rectangle {
            visible: tile.main
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: 8
            width: 6
            height: 6
            radius: 3
            color: tile.selected && !SettingsKit.kit?.bareCards ? SettingsKit.colorValue("markInk", Colours.palette.onPrimary) : SettingsKit.colorValue("accent", Colours.palette.primary)
        }
    }
}
