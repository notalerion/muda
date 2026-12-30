// SPDX-License-Identifier: GPL-3.0-or-later
// Paint thrown on a wall: pink under blue, strokes by hand
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import "../kit"

Item {
    id: root

    property var w
    readonly property string time: Qt.formatTime(now.date, root.w.settings.twelve ? "h:mm" : "HH:mm")

    Now {
        id: now

        live: root.w.live
    }

    component Stroke: Shape {
        id: stroke

        property var points
        property color ink
        property real wide: 8

        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: "transparent"
            strokeColor: stroke.ink
            strokeWidth: stroke.wide
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            PathPolyline {
                path: stroke.points.map(p => Qt.point(p[0], p[1]))
            }
        }
    }

    Stroke {
        ink: "#d9ff2e88"
        wide: 26
        points: [[20, 128], [250, 96], [70, 158], [420, 112], [150, 184], [500, 136]]
    }
    Stroke {
        ink: "#c012d8ff"
        wide: 9
        points: [[12, 176], [170, 168], [60, 194], [330, 178]]
    }

    component Paint: Ink {
        width: 520
        horizontalAlignment: Text.AlignHCenter
        face: "paint"
        px: 150
        text: root.time
    }

    Paint {
        x: -7
        y: 25
        tone: "#ff2e88"
    }
    Paint {
        x: 7
        y: 33
        tone: "#12d8ff"
    }
    Paint {
        y: 28
        tone: "#f7f4ee"
        style: Text.Outline
        styleColor: "#141020"
    }

    Ink {
        x: 24
        y: 6
        face: "marker"
        px: 38
        rotation: -4
        tone: "#c6ff2e"
        style: Text.Outline
        styleColor: "#141020"
        text: root.w.locale.toString(now.date, "dddd").toUpperCase()
    }
    Ink {
        x: 270
        y: 208
        width: 240
        horizontalAlignment: Text.AlignRight
        face: "marker"
        px: 30
        rotation: -3
        tone: "#ff7ab5"
        style: Text.Outline
        styleColor: "#141020"
        text: root.w.locale.toString(now.date, "d MMMM")
    }
    Ink {
        visible: Boolean(root.w.services.weather?.temp)
        x: 22
        y: 214
        width: 250
        face: "marker"
        px: 24
        rotation: 2
        tone: "#12d8ff"
        style: Text.Outline
        styleColor: "#141020"
        text: `${root.w.services.weather?.temp ?? ""} ${root.w.services.weather?.description ?? ""}`
    }
    // Crosses, as on everything Jinx has had in hand
    Stroke {
        ink: "#ff2e88"
        wide: 6
        points: [[462, 20], [496, 52]]
    }
    Stroke {
        ink: "#ff2e88"
        wide: 6
        points: [[498, 18], [460, 54]]
    }
}
