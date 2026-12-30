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

    readonly property var wall: root.page?.services?.wallpaper ?? null
    readonly property string still: root.wall?.stillOf?.(root.path) ?? root.path

    Image {
        anchors.fill: parent
        anchors.margins: 4
        source: root.still !== "" ? "file://" + root.still : ""
        sourceSize: Qt.size(320, 200)
        cache: false
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }
    Loader {
        anchors.fill: parent
        anchors.margins: 4
        active: area.containsMouse && Boolean(root.wall?.isFilm?.(root.path))
        sourceComponent: root.wall?.film ?? null
        onLoaded: item.source = root.path
    }
    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.clicked()
    }
}
