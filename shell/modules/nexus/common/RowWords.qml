// SPDX-License-Identifier: GPL-3.0-or-later
// From: the rows of this folder, where each had it
import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.Scheme
import qs.components

ColumnLayout {
    property alias text: label.text
    property alias subtext: subLabel.text
    readonly property alias label: label
    readonly property alias subLabel: subLabel

    Layout.fillWidth: true
    spacing: 0

    StyledText {
        id: label

        Layout.fillWidth: true
        font: Tokens.font.body.small
        elide: Text.ElideRight
    }

    StyledText {
        id: subLabel

        Layout.fillWidth: true
        visible: text !== ""
        color: Colours.palette.onSurfaceVariant
        font: Tokens.font.label.small
        wrapMode: Text.Wrap
        maximumLineCount: 4
        elide: Text.ElideRight
    }
}
