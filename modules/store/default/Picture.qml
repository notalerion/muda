// SPDX-License-Identifier: GPL-3.0-or-later
// Icon of a program or a picture of it; until it is there, or when there is none, the first letter or a quiet symbol
import QtQuick
import ".." as Store
import "parts" as Parts

Store.PictureBase {
    id: root

    property var look: null

    fadeTime: look.time(200)
    radius: icon ? 0 : 20
    color: icon ? "transparent" : look.tone("surfaceContainerHigh", "#262b2f", "#e6e8f1")

    // No icon: the first letter on a round, always in the same colour for the same name
    Rectangle {
        readonly property int tint: Array.from(root.letter).reduce((sum, c) => sum + c.codePointAt(0), 0) % 3

        visible: root.icon && root.letter !== "" && root.image.status !== Image.Ready && root.image.status !== Image.Loading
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
        visible: !root.icon && root.empty
        anchors.centerIn: parent
        size: Math.min(48, root.height * 0.7)
        color: root.look.off
        text: "image"
    }
}
