// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import qs.modules.look

// A picture and a word below: what can be done with the phone at once
Column {
    id: root

    property string icon: ""
    property string text: ""
    property bool lit: false

    signal clicked

    width: 72
    spacing: 6
    opacity: enabled ? 1 : 0.4

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        width: 48
        height: 48
        radius: Look.windows ? 6 : 24
        activeFocusOnTab: true
        color: root.lit ? Look.button : area.containsMouse ? Look.cardHover : Look.card
        border.width: activeFocus ? 2 : 1
        border.color: activeFocus ? Look.fg : Look.line
        Keys.onSpacePressed: root.clicked()
        Keys.onReturnPressed: root.clicked()

        LookIcon {
            anchors.centerIn: parent
            name: root.icon
            color: root.lit ? Look.buttonFg : Look.fg
        }
        MouseArea {
            id: area

            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.clicked()
        }
    }
    LookText {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        text: root.text
        font.pixelSize: 12
        maximumLineCount: 2
        elide: Text.ElideRight
    }
}
