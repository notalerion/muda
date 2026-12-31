// SPDX-License-Identifier: GPL-3.0-or-later
// The page Details: a table of what the file says about itself
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import "../kit"

Rectangle {
    id: root

    required property var ui
    readonly property int valueAt: 124

    color: ui.sheet.field
    border.color: ui.sheet.edge

    Words {
        x: 8
        y: 5
        ui: root.ui
        text: root.ui.tr("Property")
    }

    Words {
        x: root.valueAt
        y: 5
        ui: root.ui
        text: root.ui.tr("Value")
    }

    Rectangle {
        x: 1
        y: 25
        width: parent.width - 2
        height: 1
        color: root.ui.sheet.line
    }

    ListView {
        id: list

        anchors.fill: parent
        anchors.margins: 1
        anchors.topMargin: 27
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: Bar { ui: root.ui }
        model: root.ui.item ? root.ui.texts.details(root.ui.item) : []

        delegate: Item {
            id: row

            required property var modelData
            readonly property bool heads: Boolean(modelData.head)

            width: list.width
            height: heads ? 26 : 20

            Words {
                id: name

                x: 7
                y: Math.round((20 - height) / 2) + (row.heads ? 4 : 0)
                width: row.heads ? implicitWidth : 112
                ui: root.ui
                color: row.heads ? root.ui.sheet.group : root.ui.text
                text: row.modelData.head ?? row.modelData.name
            }

            Rectangle {
                visible: row.heads
                x: name.x + name.width + 6
                anchors.verticalCenter: name.verticalCenter
                width: parent.width - x - 14
                height: 1
                color: root.ui.sheet.line
            }

            Words {
                visible: !row.heads
                x: root.valueAt - 1
                width: parent.width - x - 14
                anchors.verticalCenter: parent.verticalCenter
                ui: root.ui
                text: (row.modelData.value ?? "").replace(/\s+/g, " ")
            }
        }
    }
}
