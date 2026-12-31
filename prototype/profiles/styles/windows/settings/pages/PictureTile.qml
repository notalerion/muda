// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// A picture to click; the chosen one has a frame of the accent
Rectangle {
    id: root

    property var page: null
    property string path: ""
    property bool selected: false
    property string name: ""
    property bool away: false
    readonly property bool coming: root.wall?.coming.includes(root.path) ?? false

    signal clicked

    height: Math.round(width * 0.625)
    radius: 6
    color: "transparent"
    border.width: root.selected || area.containsMouse ? 2 : 0
    border.color: (root.selected ? root.page?.kit?.accent : root.page?.kit?.mutedFg) ?? "#4cc2ff"

    readonly property var wall: root.page?.services?.wallpaper ?? null
    readonly property string still: root.wall?.thumbOf?.(root.path) ?? root.path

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
    Rectangle {
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: 8
        visible: root.away || area.containsMouse && root.name !== ""
        width: Math.min(tag.implicitWidth + 12, parent.width - 16)
        height: 22
        radius: 4
        color: "#b0000000"

        Text {
            id: tag

            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: 6
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            textFormat: Text.PlainText
            color: "#ffffff"
            font.pixelSize: 12
            text: root.coming ? root.page.tr("Downloading…") : root.away ? `↓ ${root.name}` : root.name
        }
    }
    Tap {
        id: area

        anchors.fill: parent
        onClicked: root.clicked()
    }
}
