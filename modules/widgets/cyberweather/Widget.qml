// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    readonly property var weather: root.w.services.weather

    Night {
        id: night

        tone: root.w.settings.tone ?? "red"
    }

    Cut {
        anchors.fill: parent
        corners: [0, 20, 0, 20]
        fill: night.ground
        line: night.main
    }
    Rectangle {
        width: 6
        height: 60
        color: night.main
    }
    Ink {
        x: 20
        y: 0
        width: 130
        face: "tech"
        px: 64
        text: parseInt(root.weather?.temp) + "°"
        visible: Boolean(root.weather?.temp)
    }
    Ink {
        x: 156
        y: 14
        width: 160
        face: "tech"
        px: 22
        tone: night.main
        text: String(root.weather?.city ?? "").toUpperCase()
    }
    Ink {
        x: 156
        y: 40
        width: 170
        face: "tech"
        px: 17
        strong: false
        tone: night.second
        text: root.weather?.description ?? ""
    }
    Rectangle {
        x: 20
        y: 82
        width: 300
        height: 1
        color: night.dim
    }
    Row {
        x: 20
        y: 88

        Repeater {
            model: (root.weather?.forecast ?? []).slice(1, 5)

            delegate: Column {
                id: day

                required property var modelData

                width: 75

                Ink {
                    face: "tech"
                    px: 16
                    tone: night.main
                    text: root.w.locale.toString(new Date(day.modelData.date.replace(/\//g, "-") + "T12:00"), "ddd").replace(".", "").toUpperCase()
                }
                Ink {
                    face: "tech"
                    px: 20
                    text: parseInt(day.modelData.maxTemp) + "° / " + parseInt(day.modelData.minTemp) + "°"
                    font.pixelSize: 16
                }
            }
        }
    }
}
