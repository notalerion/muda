// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    readonly property var system: root.w.services.system

    Stats {
        id: stats

        system: root.system
        live: root.w.live
        graphs: true
    }
    Night {
        id: night

        tone: root.w.settings.tone ?? "red"
    }

    Cut {
        anchors.fill: parent
        corners: [0, 26, 0, 16]
        fill: night.ground
        line: night.main
    }
    Cut {
        width: 132
        height: 26
        corners: [0, 0, 12, 0]
        fill: night.main

        Ink {
            x: 14
            height: 26
            verticalAlignment: Text.AlignVCenter
            face: "tech"
            px: 18
            tone: "#0b0b12"
            text: root.w.tr("System").toUpperCase()
        }
    }

    component Degrees: Ink {
        property real value

        face: "tech"
        px: 16
        strong: false
        tone: night.second
        text: value > 0 ? Math.round(value) + "°" : ""
    }

    Column {
        x: 16
        y: 40
        spacing: 9

        Repeater {
            model: [[root.w.tr("CPU"), stats.cpu, root.system?.cpuTemp ?? 0], [root.w.tr("GPU"), stats.gpu, root.system?.gpuTemp ?? 0], [root.w.tr("Memory"), stats.memory, 0], [root.w.tr("Disk"), stats.disk, 0]].filter(r => r[0] !== root.w.tr("GPU") || root.system?.hasGpu)

            delegate: Item {
                id: line

                required property var modelData
                readonly property bool hot: line.modelData[1] > 0.85

                width: 308
                height: 32

                Ink {
                    face: "tech"
                    px: 16
                    tone: night.main
                    text: line.modelData[0].toUpperCase()
                }
                Degrees {
                    x: 200
                    width: 40
                    horizontalAlignment: Text.AlignRight
                    value: line.modelData[2]
                }
                Ink {
                    x: 248
                    width: 60
                    horizontalAlignment: Text.AlignRight
                    face: "tech"
                    px: 18
                    text: Math.round(line.modelData[1] * 100) + "%"
                }
                Row {
                    y: 22
                    spacing: 2

                    Repeater {
                        model: 44

                        delegate: Rectangle {
                            required property int index

                            width: 5
                            height: 7
                            color: index < Math.round(line.modelData[1] * 44) ? (line.hot ? night.second : night.main) : night.dim
                        }
                    }
                }
            }
        }
    }
    Row {
        x: 24
        y: 216
        spacing: 24

        Repeater {
            model: [["↓", root.system?.netDown ?? 0], ["↑", root.system?.netUp ?? 0]]

            delegate: Ink {
                required property var modelData

                width: 130
                face: "tech"
                px: 18
                tone: night.second
                text: modelData[0] + "  " + stats.speed(modelData[1])
            }
        }
    }
}
