// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import "../kit"

Item {
    id: root

    property var w
    readonly property string day: root.w.locale.toString(now.date, "dddd").toUpperCase()
    readonly property var weather: root.w.services.weather

    Now {
        id: now

        live: root.w.live
    }

    component Shard: Shape {
        id: shard

        property var points
        property color fill

        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: shard.fill
            strokeWidth: -1

            PathPolyline {
                path: shard.points.map(p => Qt.point(p[0], p[1]))
            }
        }
    }

    Shard {
        fill: "#ffffff"
        points: [[4, 34], [402, 0], [436, 118], [330, 128], [352, 196], [60, 214], [70, 148], [22, 152], [4, 34]]
    }
    Shard {
        fill: "#e60012"
        points: [[14, 42], [394, 9], [424, 110], [316, 120], [338, 188], [72, 205], [82, 139], [30, 143], [14, 42]]
    }
    Shard {
        fill: "#0a0a0a"
        points: [[70, 120], [420, 84], [410, 178], [86, 194], [70, 120]]
    }

    // The day, each letter cut out of another paper
    Row {
        x: 30
        y: 26
        spacing: -2

        Repeater {
            model: root.day.length

            delegate: Item {
                id: letter

                required property int index
                readonly property int kind: (letter.index * 7 + root.day.length) % 3
                readonly property real side: Math.min(56, 370 / root.day.length + 2)

                y: [0, 6, -4, 3, -2][letter.index % 5]
                width: letter.side
                height: 72
                rotation: [-6, 4, -2, 7, -4][letter.index % 5]

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 2
                    color: ["#0a0a0a", "#ffffff", "#0a0a0a"][letter.kind]
                }
                Ink {
                    anchors.fill: parent
                    anchors.topMargin: 6
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideNone
                    face: "tall"
                    px: letter.index % 4 === 2 ? 60 : 68
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 20
                    tone: ["#ffffff", "#0a0a0a", "#e60012"][letter.kind]
                    text: root.day[letter.index]
                }
            }
        }
    }
    Item {
        x: 92
        y: 104
        rotation: -4

        Ink {
            id: number

            face: "tall"
            y: 4
            px: 92
            text: now.date.getDate()
        }
        Ink {
            x: number.implicitWidth + 12
            y: 18
            face: "tall"
            px: 36
            tone: "#e60012"
            text: root.w.locale.toString(now.date, "MMMM").toUpperCase()
        }
        Ink {
            x: number.implicitWidth + 12
            y: 50
            face: "tall"
            px: 40
            text: Qt.formatTime(now.date, root.w.settings.twelve ? "h:mm AP" : "HH:mm")
        }
    }
    Item {
        visible: Boolean(root.weather?.temp)
        x: 300
        y: 172
        width: 132
        height: 58
        rotation: 5

        Rectangle {
            x: 5
            y: 5
            width: 132
            height: 58
            color: "#e60012"
        }
        Rectangle {
            anchors.fill: parent
            color: "#ffffff"
        }
        Ink {
            x: 10
            y: 4
            face: "tall"
            px: 34
            tone: "#0a0a0a"
            text: root.weather?.temp ?? ""
        }
        Ink {
            x: 10
            y: 36
            width: 116
            face: "tall"
            px: 18
            tone: "#0a0a0a"
            text: String(root.weather?.description ?? "").toUpperCase()
        }
    }
}
