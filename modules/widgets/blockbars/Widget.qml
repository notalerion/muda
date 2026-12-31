// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w

    Stats {
        id: stats

        system: root.w.services.system
        live: root.w.live
    }

    Repeater {
        // Name, value, row of the picture
        model: [[root.w.tr("CPU"), "cpu", 5], [root.w.tr("Memory"), "memory", 1], [root.w.tr("Disk"), "disk", 9]]

        delegate: Item {
            id: boss

            required property int index
            required property var modelData
            readonly property real part: stats[boss.modelData[1]]

            y: 20 * boss.index
            width: 182
            height: 17

            Pix {
                x: Math.round((boss.width - width) / 2)
                w: root.w
                text: `${boss.modelData[0]} ${Math.round(boss.part * 100)}%`
            }
            PixArt {
                y: 10
                width: 182
                height: 5
                name: "boss"
                sourceClipRect: Qt.rect(0, (boss.modelData[2] - 1) * 5, 182, 5)
            }
            Item {
                y: 10
                width: Math.round(182 * boss.part)
                height: 5
                clip: true

                PixArt {
                    width: 182
                    height: 5
                    name: "boss"
                    sourceClipRect: Qt.rect(0, boss.modelData[2] * 5, 182, 5)
                }
            }
        }
    }
}
