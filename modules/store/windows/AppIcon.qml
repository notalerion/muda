// SPDX-License-Identifier: GPL-3.0-or-later
// Icon of a program; a quiet glyph when it has none
import QtQuick

Item {
    id: root

    property var ui: null
    property string source: ""
    property int size: 48
    property bool framed: true              // the glyph has a field of its own

    width: size
    height: size

    Image {
        id: picture

        anchors.fill: parent
        // Icons of the theme are painted by QIcon, which crashes in the thread of asynchronous pictures
        asynchronous: !root.source.startsWith("image:")
        mipmap: true
        fillMode: Image.PreserveAspectFit
        sourceSize: Qt.size(root.size * Screen.devicePixelRatio, root.size * Screen.devicePixelRatio)
        source: root.source
    }

    Rectangle {
        visible: root.source === "" || picture.status === Image.Error
        anchors.fill: parent
        radius: 4
        color: root.framed ? root.ui.hover : "transparent"

        Glyph {
            anchors.centerIn: parent
            ui: root.ui
            size: Math.round(root.size * 0.5)
            name: "program"
            color: root.ui.dim
        }
    }
}
