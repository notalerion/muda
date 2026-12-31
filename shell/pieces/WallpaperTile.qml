// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/wallpaper of default and windows
import QtQuick

Rectangle {
    id: root

    required property var modelData
    required property WallpaperSurface panel
    property int edge: 2
    property int foot: 24
    property int cursor: Qt.ArrowCursor
    readonly property string path: String(modelData.path ?? "")
    readonly property bool chosen: panel.choice.index === modelData.flatIdx
    readonly property bool worn: path === panel.choice.live
    readonly property alias hovered: mouse.containsMouse
    readonly property string label: panel.services.wallpaper.coming.includes(path) ? panel.tr("Downloading…") : `${modelData.offered ? "↓ " : ""}${modelData.baseName ?? ""}`

    clip: true
    border.width: chosen ? 2 : 1

    Image {
        anchors {
            fill: parent
            margins: root.edge
            bottomMargin: root.foot + root.edge
        }
        source: root.panel.alive ? root.panel.small(root.path) : ""
        sourceSize: Qt.size(root.width, root.height - root.foot)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false

        Loader {
            anchors.fill: parent
            active: root.hovered && root.panel.services.wallpaper.isFilm(root.path)
            sourceComponent: root.panel.services.wallpaper.film
            onLoaded: item.source = root.path
        }
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.cursor
        onClicked: root.panel.choice.click(root.modelData.flatIdx)
    }
}
