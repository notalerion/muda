// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at the head of AccountsPage.qml here and in the style nothing. Whose account it is: picture, name, a line below
import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.modules.nexus

GridLayout {
    id: root

    property alias source: face.source
    property alias size: face.size
    property alias name: name.text
    property alias detail: detail.text
    readonly property bool beside: SettingsKit.kit?.bareCards ?? false
    readonly property int side: root.beside ? Qt.AlignLeft : Qt.AlignHCenter

    Layout.fillWidth: true
    Layout.bottomMargin: Tokens.spacing.medium
    columns: root.beside ? 2 : 1
    columnSpacing: Tokens.spacing.large
    rowSpacing: Tokens.spacing.medium

    UserFace {
        id: face

        Layout.alignment: root.side
        color: SettingsKit.colorValue("tile", Colours.palette.secondaryContainer)
        ink: SettingsKit.colorValue("fg", Colours.palette.onSecondaryContainer)
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 0

        StyledText {
            id: name

            Layout.fillWidth: true
            horizontalAlignment: root.beside ? Text.AlignLeft : Text.AlignHCenter
            visible: text !== ""
            elide: Text.ElideRight
            color: SettingsKit.colorValue("fg", Colours.palette.onSurface)
            font: SettingsKit.active ? Qt.font({ family: SettingsKit.kit.fontFamily, pixelSize: 22 }) : Tokens.font.title.large
        }

        StyledText {
            id: detail

            Layout.fillWidth: true
            horizontalAlignment: name.horizontalAlignment
            elide: Text.ElideRight
            color: SettingsKit.colorValue("subfg", Colours.palette.onSurfaceVariant)
            font: SettingsKit.active ? Qt.font({ family: SettingsKit.kit.monoFont ?? SettingsKit.kit.fontFamily, pixelSize: 12 }) : Tokens.font.body.medium
        }
    }
}
