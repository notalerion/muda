// SPDX-License-Identifier: GPL-3.0-or-later
// A plate with cut corners: [top left, top right, bottom right, bottom left] in pixels
import QtQuick
import QtQuick.Shapes

Shape {
    id: root

    property var corners: [0, 0, 16, 0]
    property color fill: "transparent"
    property color line: "transparent"
    property real thick: 1.5
    readonly property real e: root.line.a > 0 ? root.thick / 2 : 0

    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        fillColor: root.fill
        strokeColor: root.line
        strokeWidth: root.line.a > 0 ? root.thick : -1
        joinStyle: ShapePath.MiterJoin

        PathPolyline {
            path: {
                const [a, b, c, d] = root.corners, l = root.e, t = root.e, r = root.width - root.e, u = root.height - root.e;
                return [Qt.point(l + a, t), Qt.point(r - b, t), Qt.point(r, t + b), Qt.point(r, u - c), Qt.point(r - c, u), Qt.point(l + d, u), Qt.point(l, u - d), Qt.point(l, t + a), Qt.point(l + a, t)];
            }
        }
    }
}
