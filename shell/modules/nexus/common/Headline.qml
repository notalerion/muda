// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at the clock of DateTimePage.qml. What a page is about, large, with a line below
import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.Scheme
import qs.components

Item {
    id: root

    property string text
    property string subtext

    readonly property bool useKit: kitLoader.used

    Layout.fillWidth: true
    implicitHeight: root.useKit ? kitLoader.implicitHeight : plain.implicitHeight + Tokens.spacing.medium

    KitLoader {
        id: kitLoader

        row: root
        name: "Headline"
    }

    ColumnLayout {
        id: plain

        visible: !root.useKit
        width: parent.width
        spacing: Tokens.spacing.extraSmall / 2

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: root.text
            font: Tokens.font.title.large
        }

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: root.subtext
            color: Colours.palette.onSurfaceVariant
        }
    }
}
