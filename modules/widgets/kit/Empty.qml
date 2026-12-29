// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing to show, and what can be done about it
import QtQuick

Item {
    id: root

    property string icon: ""
    property string text: ""
    property string button: ""

    signal clicked()

    anchors.fill: parent

    Column {
        anchors.centerIn: parent
        width: parent.width
        spacing: 8

        Glyph {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.icon !== "" && root.height > 110
            name: root.icon
            size: 28
            color: Kit.look.sub
        }

        Txt {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            maximumLineCount: 3
            sub: true
            text: root.text
        }

        Btn {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.button !== ""
            text: root.button
            onClicked: root.clicked()
        }
    }
}
