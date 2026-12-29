// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import ".."

// A dotted heading and one card with rows in it
Column {
    id: root

    property var kit: null
    property string title: ""
    default property alias rows: body.data

    width: parent?.width ?? 0
    // An open list lies over the next card
    z: body.children.some(c => c.expanded === true) ? 10 : 0
    spacing: 6

    SectionHeader {
        width: parent.width
        kit: root.kit
        text: root.title
    }

    Rectangle {
        width: parent.width
        height: body.implicitHeight + 12
        radius: root.kit?.cardRadius ?? 16
        color: root.kit?.cardColor ?? "#0e0e0e"
        border.width: 1
        border.color: root.kit?.cardBorderColor ?? "#262626"

        Column {
            id: body

            y: 6
            width: parent.width
        }
    }
}
