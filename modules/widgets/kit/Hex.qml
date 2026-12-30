// SPDX-License-Identifier: GPL-3.0-or-later
// A six-sided crystal in a golden edge, filled from below as far as `value`
import QtQuick
import QtQuick.Shapes

Item {
    id: root

    property real value: 1
    property color light: "#0ac8b9"
    property real thick: 2
    readonly property var shape: [[0.5, 0], [1, 0.25], [1, 0.75], [0.5, 1], [0, 0.75], [0, 0.25], [0.5, 0]]

    function points(inset: real): var {
        return root.shape.map(p => Qt.point(inset + p[0] * (root.width - 2 * inset), inset + p[1] * (root.height - 2 * inset)));
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: "#e0010a13"
            strokeColor: "#c8aa6e"
            strokeWidth: root.thick

            PathPolyline {
                path: root.points(root.thick / 2)
            }
        }
    }
    Item {
        id: level

        y: root.height * (1 - root.value)
        width: root.width
        height: root.height - y
        clip: true

        Shape {
            y: -level.y
            width: root.width
            height: root.height
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: -1
                fillGradient: LinearGradient {
                    y1: 0
                    y2: root.height
                    GradientStop {
                        position: 0
                        color: Qt.lighter(root.light, 1.5)
                    }
                    GradientStop {
                        position: 1
                        color: Qt.darker(root.light, 2.2)
                    }
                }

                PathPolyline {
                    path: root.points(root.thick + 3)
                }
            }
            // Facets
            ShapePath {
                fillColor: "transparent"
                strokeColor: "#50ffffff"
                strokeWidth: 1

                PathMultiline {
                    paths: {
                        const p = root.points(root.thick + 3), c = Qt.point(root.width / 2, root.height * 0.45);
                        return [[p[0], c], [p[2], c], [p[4], c]];
                    }
                }
            }
        }
    }
}
