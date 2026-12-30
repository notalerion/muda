// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../kit"

Item {
    id: root

    property var w

    Now {
        id: now

        live: root.w.live
    }
    Night {
        id: night

        tone: root.w.settings.tone ?? "yellow"
    }

    // The edge of the plate under it, moved aside
    Cut {
        x: 8
        y: 8
        width: 292
        height: 134
        corners: [0, 0, 30, 0]
        line: night.second
    }
    Cut {
        width: 292
        height: 134
        corners: [18, 0, 30, 0]
        fill: night.main
    }
    Ink {
        x: 20
        y: 8
        width: 260
        face: "tech"
        px: 16
        tone: "#0b0b12"
        text: root.w.locale.toString(now.date, "dddd").toUpperCase()
    }
    Ink {
        id: time

        x: 16
        y: 6
        width: 264
        height: 122
        verticalAlignment: Text.AlignVCenter
        face: "tech"
        px: 122
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: 60
        tone: "#0b0b12"
        text: Qt.formatTime(now.date, root.w.settings.twelve ? "h:mm" : "HH:mm")
    }
    // The day, hour by hour
    Row {
        x: 20
        y: 116
        spacing: 3

        Repeater {
            model: 24

            delegate: Rectangle {
                required property int index

                width: index % 6 === 0 ? 5 : 3
                height: 8
                color: "#0b0b12"
                opacity: index <= now.date.getHours() ? 1 : 0.25
            }
        }
    }

    Cut {
        x: 312
        width: 108
        height: 134
        corners: [0, 18, 0, 18]
        fill: night.ground
        line: night.main
    }
    Ink {
        x: 312
        y: 2
        width: 108
        horizontalAlignment: Text.AlignHCenter
        face: "tech"
        px: 84
        tone: night.second
        text: now.date.getDate()
    }
    Rectangle {
        x: 326
        y: 92
        width: 80
        height: 26
        color: night.main

        Ink {
            anchors.fill: parent
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            face: "tech"
            px: 20
            tone: "#0b0b12"
            text: root.w.locale.toString(now.date, "MMM yyyy").replace(".", "").toUpperCase()
        }
    }
}
