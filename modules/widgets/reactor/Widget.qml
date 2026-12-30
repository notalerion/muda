// SPDX-License-Identifier: GPL-3.0-or-later
// From the outside: 60 seconds, processor, memory, disk; in the middle the time
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import "../kit"

Item {
    id: root

    property var w
    property date time: new Date()
    readonly property color light: tint.color

    Timer {
        running: root.w.live
        triggeredOnStart: true
        repeat: true
        interval: 1000
        onTriggered: root.time = new Date()
    }
    Stats {
        id: stats

        system: root.w.services.system
        live: root.w.live
    }
    Ink {
        id: tint

        visible: false
        tone: root.w.settings.tone ?? "sky"
    }

    Rectangle {
        anchors.centerIn: parent
        width: 344
        height: 344
        radius: 172
        gradient: Gradient {
            GradientStop {
                position: 0
                color: "#b0060d14"
            }
            GradientStop {
                position: 1
                color: "#80060d14"
            }
        }
    }

    Repeater {
        model: 60

        delegate: Item {
            id: tick

            required property int index
            readonly property bool on: tick.index <= root.time.getSeconds()

            anchors.centerIn: parent
            width: 1
            height: 344
            rotation: tick.index * 6

            Rectangle {
                x: -1
                width: tick.index % 5 === 0 ? 4 : 2
                height: tick.index % 5 === 0 ? 14 : 9
                color: root.light
                opacity: tick.on ? 1 : 0.22
            }
        }
    }

    component Arc: ShapePath {
        property real radius
        property real from: 0
        property real sweep

        fillColor: "transparent"
        strokeColor: root.light
        strokeWidth: 10
        capStyle: ShapePath.FlatCap

        PathAngleArc {
            centerX: 180
            centerY: 180
            radiusX: radius
            radiusY: radius
            startAngle: from
            sweepAngle: sweep
        }
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        Arc {
            strokeWidth: 1
            radius: 152
            sweep: 360
        }
        Arc {
            strokeColor: Qt.alpha(root.light, 0.16)
            radius: 141
            from: 135
            sweep: 270
        }
        Arc {
            radius: 141
            from: 135
            sweep: 270 * stats.cpu
        }
        Arc {
            strokeColor: Qt.alpha(root.light, 0.16)
            radius: 125
            from: 135
            sweep: 270
        }
        Arc {
            radius: 125
            from: 135
            sweep: 270 * stats.memory
        }
        Arc {
            strokeColor: Qt.alpha(root.light, 0.16)
            radius: 109
            from: 135
            sweep: 270
        }
        Arc {
            radius: 109
            from: 135
            sweep: 270 * stats.disk
        }
        Arc {
            strokeWidth: 2
            strokeStyle: ShapePath.DashLine
            dashPattern: [6, 5]
            radius: 95
            sweep: 360
        }
    }

    Ink {
        y: 128
        width: 360
        horizontalAlignment: Text.AlignHCenter
        face: "tech"
        px: 72
        tone: "#ffffff"
        text: Qt.formatTime(root.time, "HH:mm")
    }
    Ink {
        y: 120
        width: 360
        horizontalAlignment: Text.AlignHCenter
        face: "tech"
        px: 18
        tone: root.w.settings.tone ?? "sky"
        text: root.w.locale.toString(root.time, "dddd").toUpperCase()
    }
    Ink {
        y: 214
        width: 360
        horizontalAlignment: Text.AlignHCenter
        face: "tech"
        px: 18
        tone: root.w.settings.tone ?? "sky"
        text: root.w.locale.toString(root.time, "d MMM").toUpperCase()
    }
    // In the gap of the rings
    Column {
        y: 278
        width: 360

        Repeater {
            model: [[root.w.tr("CPU"), stats.cpu], [root.w.tr("Memory"), stats.memory], [root.w.tr("Disk"), stats.disk]]

            delegate: Ink {
                required property var modelData

                width: 360
                horizontalAlignment: Text.AlignHCenter
                face: "tech"
                px: 14
                strong: false
                text: modelData[0] + "  " + Math.round(modelData[1] * 100) + "%"
            }
        }
    }
}
