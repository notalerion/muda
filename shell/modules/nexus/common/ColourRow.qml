// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Caelestia.Config
import Caelestia.Scheme
import qs.modules.nexus
import qs.profiles.services

InfoRow {
    id: colour

    signal picked(color: string)

    property string current: ""
    property var colors: []

    implicitHeight: 64

    LightSwatches {
        anchors.right: parent.right
        anchors.rightMargin: Tokens.padding.largeIncreased
        anchors.verticalCenter: parent.verticalCenter
        colors: colour.colors
        value: colour.current
        ink: SettingsKit.colorValue("fg", Colours.palette.onSurface)
        line: SettingsKit.colorValue("cardBorderColor", Colours.palette.outlineVariant)
        field: SettingsKit.colorValue("inputBg", Colours.palette.surfaceContainerHighest)
        fieldRadius: Tokens.rounding.small
        font: SettingsKit.active ? Qt.font({ family: SettingsKit.kit.monoFont ?? SettingsKit.kit.fontFamily, pixelSize: 11 }) : Tokens.font.label.small
        onPicked: color => colour.picked(color)
    }
}
