// SPDX-License-Identifier: GPL-3.0-or-later
// What stands where a list would be
import QtQuick

Item {
    id: root

    property var look: null
    property string icon: ""
    property string text: ""

    Column {
        anchors.centerIn: parent
        width: Math.min(360, parent.width - 48)
        spacing: 12

        Symbol {
            width: parent.width
            size: 48
            color: root.look.off
            text: root.icon
        }

        Words {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            look: root.look
            color: root.look.dim
            font.pixelSize: 15
            text: root.text
        }
    }
}
