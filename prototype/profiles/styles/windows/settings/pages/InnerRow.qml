// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../.." as Style

// A row inside an Expander: a line above it, a title, and what is put in it at the right
Item {
    id: root

    property var page: null
    property string title: ""
    property string sub: ""
    property string picture: ""
    property bool heading: false
    property bool line: true

    width: parent?.width ?? 0
    height: Style.Looks.text(50)

    Rectangle {
        width: parent.width
        height: 1
        visible: root.line
        color: root.page.kit.dividerColor
    }

    Image {
        x: 20
        anchors.verticalCenter: parent.verticalCenter
        width: 24
        height: 24
        visible: root.picture !== ""
        source: root.picture
        sourceSize: Qt.size(48, 48)
    }

    Column {
        x: root.heading ? 16 : 58
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - x - 270

        Label {
            page: root.page
            width: parent.width
            text: root.title
            font.weight: root.heading ? Font.DemiBold : Font.Normal
        }

        Label {
            page: root.page
            width: parent.width
            visible: text !== ""
            text: root.sub
            soft: true
            font.pixelSize: Style.Looks.text(12)
        }
    }
}
