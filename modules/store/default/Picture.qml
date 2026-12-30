// SPDX-License-Identifier: GPL-3.0-or-later
// Icon of a program or a picture of it; until it is there, or when there is none, the first letter or a quiet symbol
import QtQuick
import Quickshell.Widgets
import "parts" as Parts

ClippingRectangle {
    id: root

    property var look: null
    property string source: ""
    property bool icon: true
    property string letter: ""          // the name, for a program without icon
    property string instead: ""         // the icon, large, when there is no picture
    property bool fill: false           // a picture may be cut to fill its place

    // A picture of a program instead of an icon: which one, loaded through the engine
    property var model: null
    property string shotOf: ""
    property int shotIndex: 0
    property string shotSize: "small"
    readonly property string shot: shotOf ? model.pictures[model.pictureName(shotOf, shotIndex, shotSize)] ?? "" : ""
    readonly property string shown: !shotOf ? source : shot === "none" ? "" : shot

    function want(): void {
        if (root.shotOf)
            root.model.loadPicture(root.shotOf, root.shotIndex, root.shotSize);
    }

    onShotOfChanged: Qt.callLater(want)
    onShotIndexChanged: Qt.callLater(want)
    Component.onCompleted: Qt.callLater(want)

    radius: icon ? 0 : 20
    color: icon ? "transparent" : look.tone("surfaceContainerHigh", "#262b2f", "#e6e8f1")

    Image {
        id: image

        anchors.fill: parent
        asynchronous: !String(source).startsWith("image:")    // theme icons are not safe in the thread of the pictures
        source: root.shown
        // No larger in memory than it is drawn. Height only: the width follows from the shape
        sourceSize.width: root.icon ? Math.ceil(root.width * Screen.devicePixelRatio) : 0
        sourceSize.height: Math.ceil(root.height * Screen.devicePixelRatio)
        fillMode: root.fill ? Image.PreserveAspectCrop : Image.PreserveAspectFit
        opacity: status === Image.Ready ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: 200
            }
        }
    }

    Image {
        id: other

        anchors.centerIn: parent
        width: Math.min(128, parent.height * 0.6)
        height: width
        asynchronous: !String(source).startsWith("image:")    // theme icons are not safe in the thread of the pictures
        source: root.shot === "none" ? root.instead : ""
        sourceSize: Qt.size(width * Screen.devicePixelRatio, width * Screen.devicePixelRatio)
    }

    // No icon: the first letter on a round, always in the same colour for the same name
    Rectangle {
        readonly property int tint: Array.from(root.letter).reduce((sum, c) => sum + c.codePointAt(0), 0) % 3

        visible: root.icon && root.letter !== "" && image.status !== Image.Ready && image.status !== Image.Loading
        anchors.fill: parent
        anchors.margins: Math.round(parent.height * 0.04)
        radius: height / 2
        color: root.look.tone(["primaryContainer", "secondaryContainer", "tertiaryContainer"][tint], ["#064b6f", "#384956", "#4a3f5c"][tint], ["#cae6ff", "#d3e5f5", "#eedcff"][tint])

        Parts.Words {
            anchors.centerIn: parent
            look: root.look
            strong: true
            color: root.look.tone(["onPrimaryContainer", "onSecondaryContainer", "onTertiaryContainer"][parent.tint], ["#cae6ff", "#d3e5f5", "#eedcff"][parent.tint], ["#001e30", "#0c1d29", "#211634"][parent.tint])
            font.pixelSize: Math.round(root.height * 0.46)
            text: (Array.from(root.letter)[0] ?? "").toUpperCase()
        }
    }

    Parts.Symbol {
        visible: !root.icon && image.status !== Image.Ready && other.status !== Image.Ready
        anchors.centerIn: parent
        size: Math.min(48, root.height * 0.7)
        color: root.look.off
        text: "image"
    }
}
