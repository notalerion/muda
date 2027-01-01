// SPDX-License-Identifier: GPL-3.0-or-later
// From: GlyphWindowCard.qml and slots/altTab/nothing/AltTabCard.qml, which each had their own
import QtQuick
import qs.pieces
import "glyph"

Item {
    id: root

    required property var services
    required property var window
    required property string appId
    required property string title
    property string role: ""
    property bool shown: true
    property size fitted: Qt.size(root.width, root.height)
    property alias ground: back

    clip: true

    Rectangle {
        id: back

        anchors.fill: parent
        color: Theme.bg
    }

    WindowPicture {
        id: picture

        anchors.centerIn: parent
        width: root.fitted.width
        height: root.fitted.height
        window: root.window
        shown: root.shown
        live: Boolean(root.services?.wm?.liveWindows)
    }

    Column {
        anchors.centerIn: parent
        visible: !picture.hasContent
        spacing: 8

        AppSign {
            anchors.horizontalCenter: parent.horizontalCenter
            names: [root.appId]
            role: root.role
            active: root.shown
        }

        GlyphLabel {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(implicitWidth, Math.max(60, root.width - 20))
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            maximumLineCount: 1
            text: root.title
            px: 10
            color: Theme.grey
        }
    }
}
