// SPDX-License-Identifier: GPL-3.0-or-later
// The icon in the hand, over everything: a tray icon moves between the bar and its flyout
import QtQuick
import Quickshell

// qmllint disable uncreatable-type
PopupWindow {
    // qmllint enable uncreatable-type
    id: root

    required property Item from
    property point at: Qt.point(0, 0)
    property url picture

    visible: true
    color: "transparent"
    implicitWidth: 24
    implicitHeight: 24
    mask: Region {}

    anchor {
        // qmllint disable missing-property unresolved-type
        window: root.from.QsWindow.window
        rect.x: root.at.x - 12
        rect.y: root.at.y - 12
        // qmllint enable missing-property unresolved-type
        rect.width: 1
        rect.height: 1
        // qmllint disable incompatible-type
        edges: Edges.Top | Edges.Left
        gravity: Edges.Bottom | Edges.Right
        adjustment: PopupAdjustment.None
        // qmllint enable incompatible-type
    }

    Image {
        anchors.fill: parent
        source: root.picture
        sourceSize: Qt.size(48, 48)
        fillMode: Image.PreserveAspectFit
        mipmap: true
    }
}
