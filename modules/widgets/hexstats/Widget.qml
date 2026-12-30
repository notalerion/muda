// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Row {
    id: root

    property var w

    Stats {
        id: stats

        system: root.w.services.system
        live: root.w.live
    }
    FontLoader {
        id: letters

        source: Qt.resolvedUrl("../kit/fonts/Marcellus-Regular.ttf")
    }

    Repeater {
        model: [["cpu", "CPU"], ["memory", "Memory"], ["disk", "Disk"]]

        delegate: Hex {
            id: one

            required property var modelData
            required property int index

            w: root.w
            time: 0.6 + one.index * 0.8
            joined: Qt.vector2d(one.index > 0 ? 1 : 0, one.index < 2 ? 1 : 0)
            kindOf: one.index
            value: 0
            bad: one.value > 0.85 ? 1 : 0

            readonly property real wanted: stats[one.modelData[0]]

            // To the new level in a few held drawings
            Timer {
                running: root.w.live && Math.abs(one.wanted - one.value) > 0.004
                triggeredOnStart: true
                repeat: true
                interval: 90
                onTriggered: one.value = !one.moves || Math.abs(one.wanted - one.value) < 0.02 ? one.wanted : one.value + (one.wanted - one.value) * 0.4
            }

            Ink {
                x: 20
                y: 161
                width: 90
                horizontalAlignment: Text.AlignHCenter
                font: ({ family: letters.font.family, pixelSize: 13, letterSpacing: 1.5 })
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 9
                tone: "#e0bd74"
                style: Text.Raised
                styleColor: "#050a18"
                text: root.w.tr(one.modelData[1]).toUpperCase()
            }
        }
    }
}
