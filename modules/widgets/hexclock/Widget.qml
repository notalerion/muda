// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w

    Now {
        id: now

        live: root.w.live
    }

    // Golden lines that run out from the crystal, stepped as in old theatres
    Repeater {
        model: 2

        delegate: Item {
            id: wing

            required property int index

            x: wing.index === 0 ? 0 : 290
            y: 18
            width: 230
            height: 12
            transform: Scale {
                origin.x: 115
                xScale: wing.index === 0 ? 1 : -1
            }

            Repeater {
                model: 3

                delegate: Rectangle {
                    required property int index

                    x: 34 * index
                    y: 5 * index
                    width: 226 - x
                    height: index === 1 ? 2 : 1
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop {
                            position: 0
                            color: "#00c8aa6e"
                        }
                        GradientStop {
                            position: 1
                            color: "#f0e6d2"
                        }
                    }
                }
            }
        }
    }
    Hex {
        x: 238
        width: 44
        height: 48
        // The day goes, the crystal empties
        value: 1 - (now.date.getHours() * 60 + now.date.getMinutes()) / 1440 * 0.8
    }
    Ink {
        id: time

        y: 34
        width: 520
        horizontalAlignment: Text.AlignHCenter
        face: "gold"
        px: 104
        tone: "#e8d3a0"
        style: Text.Raised
        styleColor: "#785a28"
        text: Qt.formatTime(now.date, root.w.settings.twelve ? "h:mm" : "HH:mm")
    }
    Ink {
        y: 154
        width: 520
        horizontalAlignment: Text.AlignHCenter
        face: "gold"
        px: 22
        spread: 5
        tone: "#f0e6d2"
        text: root.w.locale.toString(now.date, "dddd · d MMMM").toUpperCase()
    }
}
