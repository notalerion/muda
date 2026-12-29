// SPDX-License-Identifier: GPL-3.0-or-later
// A ring that fills, 0 to 1; what is put inside stands in the middle
import QtQuick
import QtQuick.Shapes

Item {
    id: root

    property real value: 0
    property int line: 6
    default property alias body: middle.data

    implicitWidth: 100
    implicitHeight: width

    component Arc: ShapePath {
        id: arc

        property real part: 1

        strokeWidth: root.line
        fillColor: "transparent"
        capStyle: ShapePath.RoundCap

        PathAngleArc {
            centerX: root.width / 2
            centerY: root.height / 2
            radiusX: (root.width - root.line) / 2
            radiusY: radiusX
            startAngle: -90
            sweepAngle: 360 * arc.part
        }
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        Arc {
            strokeColor: Kit.look.line
        }
        Arc {
            strokeColor: root.value > 0 ? Kit.look.accent : "transparent"
            part: Math.max(0, Math.min(1, root.value))
        }
    }

    Item {
        id: middle

        anchors.fill: parent
    }
}
