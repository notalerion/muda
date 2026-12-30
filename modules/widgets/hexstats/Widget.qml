// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Row {
    id: root

    property var w

    spacing: 20

    Stats {
        id: stats

        system: root.w.services.system
        live: root.w.live
    }

    Repeater {
        model: [["cpu", "CPU"], ["memory", "Memory"], ["disk", "Disk"]]

        delegate: Item {
            id: one

            required property var modelData
            property real value: stats[one.modelData[0]]

            width: 100
            height: 150

            Behavior on value {
                NumberAnimation {
                    duration: 400
                    easing.type: Easing.OutCubic
                }
            }

            Hex {
                width: 100
                height: 112
                value: one.value
                light: one.value > 0.85 ? "#e0447c" : "#0ac8b9"
            }
            Ink {
                width: 100
                height: 112
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                face: "gold"
                px: 30
                tone: "#f0e6d2"
                style: Text.Outline
                styleColor: "#90010a13"
                text: Math.round(one.value * 100)
            }
            Ink {
                y: 118
                width: 100
                horizontalAlignment: Text.AlignHCenter
                face: "gold"
                px: 17
                tone: "#e8d3a0"
                text: root.w.tr(one.modelData[1])
            }
        }
    }
}
