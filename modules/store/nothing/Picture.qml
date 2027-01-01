// SPDX-License-Identifier: GPL-3.0-or-later
// Icon or picture of a program without its colours; they come back under the pointer
import QtQuick
import QtQuick.Effects
import Quickshell
import ".." as Store
import "parts/parts" as Dots

Store.PictureBase {
    id: root

    property var ui: null
    property bool alive: false          // with its colours

    radius: icon ? 0 : 16
    color: icon ? "transparent" : ui.card
    image.anchors.margins: tone.lost ? Math.round(width * 0.19) : 0
    image.layer.enabled: image.status === Image.Ready && grey.saturation < 0
    image.layer.effect: MultiEffect {
        saturation: grey.saturation
    }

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
        z: -1
        visible: tone.lost && root.image.status === Image.Ready
        anchors.fill: parent
        radius: width / 2
        color: root.ui.dark ? "#d4d4d4" : "#2b2b2b"
    }

    QtObject {
        id: grey

        property real saturation: root.alive ? 0 : -1

        Behavior on saturation {
            NumberAnimation {
                duration: root.ui.time(200)
            }
        }
    }

    Dots.Digits {
        visible: root.empty
        anchors.centerIn: parent
        ui: root.ui
        size: Math.min(96, root.height * 0.8)
        color: root.ui.dim
        text: root.letter.slice(0, 1).toUpperCase()
    }
}
