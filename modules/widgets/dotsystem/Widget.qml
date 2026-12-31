// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/home/Home.qml
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"
import "../kit/dot" as Dot

Dot.Plate {
    id: root

    property var w
    readonly property color ink: root.w.look.fg
    readonly property var system: root.w.services.system
    readonly property int columns: 34
    readonly property real heat: stats.gpuTemp || stats.cpuTemp
    property var past: []
    property var fresh: []

    span: 3

    Stats {
        id: stats

        system: root.system
        live: root.w.live
        graphs: true
        onLooked: {
            root.past = [...root.past, ...root.fresh].slice(-root.columns);
            root.fresh = [];
        }
    }

    Timer {
        running: root.w.live
        interval: 60000 / root.columns
        repeat: true
        onTriggered: root.fresh.push(stats.part(root.system?.cpuPercent))
    }

    component Stat: Column {
        id: stat

        property string label
        property string value

        width: 130

        Dot.Lb {
            w: root.w
            text: stat.label
        }
        Dot.Num {
            topPadding: lead + 6
            text: stat.value
        }
    }

    Grid {
        x: 34
        anchors.verticalCenter: parent.verticalCenter
        columns: 2
        columnSpacing: 10
        rowSpacing: 22

        Stat {
            label: root.w.tr("cpu")
            value: Math.round(stats.cpu * 100) + "%"
        }
        Stat {
            label: root.w.tr("mem")
            value: (stats.used / 1073741824).toFixed(1) + "G"
        }
        Stat {
            label: stats.gpuTemp > 0 ? root.w.tr("gpu") : root.w.tr("heat")
            value: root.heat > 0 ? Math.round(root.heat) + "°" : "--"
        }
        Stat {
            label: root.w.tr("disk")
            value: Math.round(stats.disk * 100) + "%"
        }
    }

    Column {
        x: 344
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - x - 34
        spacing: 12

        Dot.Lb {
            w: root.w
            text: root.w.tr("cpu · 60 s")
        }
        Row {
            id: spark

            readonly property real dot: (width - (root.columns - 1) * spacing) / root.columns

            width: parent.width
            spacing: 4

            Repeater {
                model: root.columns

                Column {
                    id: bar

                    required property int index
                    readonly property int high: Math.round(1 + 6 * (root.past[bar.index - root.columns + root.past.length] ?? 0))

                    spacing: 4

                    Repeater {
                        model: 8

                        Rectangle {
                            required property int index
                            readonly property int up: 8 - index

                            width: spark.dot
                            height: spark.dot
                            radius: spark.dot / 2
                            color: up === bar.high ? Dot.Face.fg : up < bar.high ? Dot.Face.grey : Dot.Face.s2
                        }
                    }
                }
            }
        }
    }
}
