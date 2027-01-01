// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at the blue dot and the word "New" of Start in Windows 11
import QtQuick
import "../../../styles/windows"

Row {
    id: root

    property bool wordless: false

    spacing: 5

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: 6
        height: 6
        radius: 3
        color: Looks.colors.accent
    }

    WText {
        visible: !root.wordless
        height: 16
        verticalAlignment: Text.AlignVCenter
        text: Looks.services?.i18n.tr("New") ?? ""
        color: Looks.colors.accentText
    }
}
