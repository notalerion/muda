// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../../../styles/windows"

// Button of a classic dialog: 75 x 23 units in Windows
Rectangle {
    id: root

    property string text: ""
    property bool primary: false

    signal clicked

    width: 88
    height: 26
    radius: Looks.radius.medium
    opacity: root.enabled ? 1 : 0.4
    activeFocusOnTab: true
    color: area.pressed ? Looks.colors.bg2Active : area.containsMouse ? Looks.colors.bg2Hover : Looks.contrast ? Looks.colors.bg2 : Looks.tinted(Looks.dark ? "#333333" : "#FDFDFD")
    border.width: root.primary || root.activeFocus ? 2 : 1
    border.color: root.primary || root.activeFocus ? Looks.colors.accent : Looks.contrast ? Looks.colors.line : Looks.dark ? "#9B9B9B" : "#D0D0D0"

    Keys.onReturnPressed: root.clicked()
    Keys.onSpacePressed: root.clicked()

    WText {
        anchors.centerIn: parent
        text: root.text
    }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.clicked()
    }
}
