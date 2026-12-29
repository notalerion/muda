// SPDX-License-Identifier: GPL-3.0-or-later
// One minute of values. Drawn once per new value, not in between
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes

Rectangle {
    id: root

    property var ui: null
    property string kind: "cpu"
    property var graph: null
    property bool grid: true
    readonly property var colors: ui?.kinds[kind] ?? ["#ffffff", "#808080"]
    readonly property int rows: graph?.low ? 4 : 10

    color: ui?.dark ? (grid ? "#191919" : "#292929") : "#ffffff"
    clip: true

    function points(values: var): var {
        const w = width, h = height - 1, max = root.graph?.max || 1, step = w / 60;
        const start = w - (values.length - 1) * step;
        return values.map((v, i) => Qt.point(start + i * step, h - Math.min(1, v / max) * (h - 1) + 0.5));
    }

    Repeater {
        model: root.grid ? root.rows - 1 : 0

        Rectangle {
            required property int index

            y: Math.round((index + 1) * root.height / root.rows)
            width: root.width
            height: 1
            color: root.ui.dark ? "#2a2a2a" : "#f0f0f0"
        }
    }

    // The upright lines travel with the values
    Repeater {
        model: root.grid ? 16 : 0

        Rectangle {
            required property int index

            x: Math.round((index * 4 - (root.ui.monitor.ticks % 4)) * root.width / 60)
            width: 1
            height: root.height
            color: root.ui.dark ? "#2a2a2a" : "#f0f0f0"
        }
    }

    Repeater {
        model: root.graph?.lines.length ?? 0

        Shape {
            id: shape

            required property int index
            readonly property var line: root.graph?.lines[index] ?? ({ values: [] })
            readonly property var crest: root.points(line.values)

            anchors.fill: parent
            visible: crest.length > 1
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: -1
                fillColor: shape.line.dashed ? "transparent" : root.colors[1]

                PathPolyline {
                    path: shape.crest.length > 1 ? [Qt.point(shape.crest[0].x, root.height), ...shape.crest, Qt.point(root.width, root.height), Qt.point(shape.crest[0].x, root.height)] : []
                }
            }

            ShapePath {
                strokeWidth: 1
                strokeColor: root.colors[0]
                strokeStyle: shape.line.dashed ? ShapePath.DashLine : ShapePath.SolidLine
                dashPattern: [3, 2]
                fillColor: "transparent"

                PathPolyline {
                    path: shape.crest
                }
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        color: "transparent"
        border.color: root.ui?.dark ? (root.grid ? "#4a4a4a" : "#303030") : "#8a8a8a"
    }
}
