// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// A picture to click; the chosen one has a frame of the accent
Rectangle {
    id: root

    property var page: null
    property string path: ""
    property bool selected: false

    signal clicked

    height: Math.round(width * 0.625)
    radius: 6
    color: "transparent"
    border.width: root.selected || area.containsMouse ? 2 : 0
    border.color: (root.selected ? root.page?.kit?.accent : root.page?.kit?.mutedFg) ?? "#4cc2ff"

    Image {
        anchors.fill: parent
        anchors.margins: 4
        source: root.path !== "" ? "file://" + root.path : ""
        sourceSize.width: 320
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }
    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.clicked()
    }
}
