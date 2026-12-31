// SPDX-License-Identifier: GPL-3.0-or-later
// From: pages/NetworkExtras.qml of the style nothing. A code for the camera of a phone; rows: ["0110", ...]
pragma ComponentBehavior: Bound

import QtQuick

Rectangle {
    id: root

    property var rows: []
    readonly property int dot: 5

    implicitWidth: root.rows.length * root.dot + 24
    implicitHeight: implicitWidth
    radius: 12
    color: "#ffffff"

    Repeater {
        model: root.rows

        Row {
            id: line

            required property string modelData
            required property int index

            x: 12
            y: 12 + line.index * root.dot

            Repeater {
                model: line.modelData.length

                Rectangle {
                    required property int index

                    width: root.dot
                    height: root.dot
                    color: line.modelData[index] === "1" ? "#000000" : "transparent"
                }
            }
        }
    }
}
