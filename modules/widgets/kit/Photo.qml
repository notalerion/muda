// SPDX-License-Identifier: GPL-3.0-or-later
// A picture with round corners that fills its place
import QtQuick
import Quickshell.Widgets

ClippingRectangle {
    id: root

    property string source: ""
    readonly property bool ready: image.status === Image.Ready

    radius: Kit.look.tileRadius
    color: Kit.look.tile

    Image {
        id: image

        anchors.fill: parent
        source: root.source.startsWith("/") ? "file://" + root.source.split("/").map(encodeURIComponent).join("/") : root.source
        sourceSize: Qt.size(Math.max(1, root.width * 1.5), 0)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
    }
}
