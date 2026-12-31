// SPDX-License-Identifier: GPL-3.0-or-later
// The page Previous Versions: the same file in the snapshots of the system
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import Quickshell
import "../kit"

Column {
    id: root

    required property var ui
    readonly property var older: ui.item?.older ?? []

    spacing: 8

    Words {
        width: parent.width
        ui: root.ui
        wrapMode: Text.Wrap
        text: root.ui.tr("Previous versions come from the snapshots of the system.")
    }

    Rectangle {
        width: parent.width
        height: 300
        color: root.ui.sheet.field
        border.color: root.ui.sheet.edge

        ListView {
            id: list

            anchors.fill: parent
            anchors.margins: 1
            clip: true
            currentIndex: 0
            model: root.older
            ScrollBar.vertical: Bar { ui: root.ui }

            delegate: Rectangle {
                id: row

                required property var modelData
                required property int index

                width: list.width
                height: 24
                color: ListView.isCurrentItem ? root.ui.sheet.chosen : "transparent"

                Words {
                    x: 8
                    width: 130
                    anchors.verticalCenter: parent.verticalCenter
                    ui: root.ui
                    text: root.ui.item?.name ?? ""
                }

                Words {
                    x: 146
                    anchors.verticalCenter: parent.verticalCenter
                    ui: root.ui
                    text: root.ui.texts.shortDate(row.modelData.modified)
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: list.currentIndex = row.index
                }
            }
        }
    }

    PushButton {
        anchors.right: parent.right
        ui: root.ui
        text: root.ui.tr("Open")
        onClicked: Quickshell.execDetached(["gio", "open", root.older[list.currentIndex].path])
    }
}
