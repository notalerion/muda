// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import "../kit"

Row {
    id: root

    property var w
    readonly property var system: root.w.services.system
    property bool holding: false

    function hold(on: bool): void {
        if (on === root.holding)
            return;
        root.holding = on;
        root.system?.setStatsActive(on);
    }

    spacing: 24
    Component.onCompleted: root.hold(root.w.live)
    Component.onDestruction: root.hold(false)

    Connections {
        target: root.w

        function onLiveChanged(): void {
            root.hold(root.w.live);
        }
    }

    Repeater {
        model: [["CPU", "cpuPercent"], ["RAM", "memPercent"], ["DISK", "storagePercent"]]

        delegate: Item {
            id: ring

            required property var modelData
            property real value: Math.max(0, Math.min(1, Number(root.system?.[ring.modelData[1]]) || 0))

            width: 144
            height: 176

            Behavior on value {
                NumberAnimation {
                    duration: 400
                    easing.type: Easing.OutCubic
                }
            }

            component Arc: ShapePath {
                property real sweep: 360
                property color ink: number.color

                fillColor: "transparent"
                strokeColor: ink
                capStyle: ShapePath.RoundCap

                PathAngleArc {
                    centerX: 72
                    centerY: 72
                    radiusX: 66
                    radiusY: 66
                    startAngle: -90
                    sweepAngle: sweep
                }
            }

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer

                Arc {
                    strokeWidth: 1
                    ink: Qt.alpha(number.color, 0.45)
                }
                Arc {
                    strokeWidth: 5
                    sweep: ring.value * 360
                }
            }

            Ink {
                id: number

                x: 0
                width: 144
                height: 144
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                px: 26
                tone: root.w.settings.tone ?? "white"
                text: Math.round(ring.value * 100)
            }
            Ink {
                y: 154
                width: 144
                horizontalAlignment: Text.AlignHCenter
                strong: false
                px: 11
                tone: root.w.settings.tone ?? "white"
                text: ring.modelData[0]
            }
        }
    }
}
