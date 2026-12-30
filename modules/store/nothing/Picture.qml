// SPDX-License-Identifier: GPL-3.0-or-later
// Icon or picture of a program without its colours; they come back under the pointer
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import "parts/parts" as Dots

ClippingRectangle {
    id: root

    property var ui: null
    property string source: ""
    property string letter: ""          // stands where there is no icon
    property bool icon: true
    property string instead: ""         // the icon, large, when there is no picture
    property bool fill: false
    property bool alive: false          // with its colours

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

    radius: icon ? 0 : 16
    color: icon ? "transparent" : ui.card

    // An icon as dark as the page (light on a light page) would not be seen: it gets a round of the other colour
    ColorQuantizer {
        id: tone

        readonly property color mean: colors[0] ?? "transparent"
        readonly property real light: 0.299 * mean.r + 0.587 * mean.g + 0.114 * mean.b
        readonly property bool lost: root.icon && colors.length > 0 && (root.ui.dark ? light < 0.22 : light > 0.88)

        source: root.icon && root.shown.startsWith("file:") ? root.shown : ""
        depth: 0
        rescaleSize: 24
    }

    Rectangle {
        visible: tone.lost && image.status === Image.Ready
        anchors.fill: parent
        radius: width / 2
        color: root.ui.dark ? "#d4d4d4" : "#2b2b2b"
    }

    Image {
        id: image

        anchors.fill: parent
        anchors.margins: tone.lost ? Math.round(root.width * 0.19) : 0
        asynchronous: !String(source).startsWith("image:")    // theme icons are not safe in the thread of the pictures
        source: root.shown
        sourceSize.width: root.icon ? Math.ceil(root.width * Screen.devicePixelRatio) : 0
        sourceSize.height: Math.ceil(root.height * Screen.devicePixelRatio)
        fillMode: root.fill ? Image.PreserveAspectCrop : Image.PreserveAspectFit
        layer.enabled: status === Image.Ready && grey.saturation < 0
        layer.effect: MultiEffect {
            saturation: grey.saturation
        }
    }

    QtObject {
        id: grey

        property real saturation: root.alive ? 0 : -1

        Behavior on saturation {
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

    Dots.Digits {
        visible: image.status !== Image.Ready && other.status !== Image.Ready
        anchors.centerIn: parent
        ui: root.ui
        size: Math.min(96, root.height * 0.8)
        color: root.ui.dim
        text: root.letter.slice(0, 1).toUpperCase()
    }
}
