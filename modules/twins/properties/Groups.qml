// SPDX-License-Identifier: GPL-3.0-or-later
// A page of frames with their name in the upper line, each with a button that opens a page of Settings
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../kit"

Column {
    id: root

    required property var ui
    property var groups: []

    topPadding: 2
    spacing: 12

    Repeater {
        model: root.groups

        Item {
            id: group

            required property var modelData

            width: root.width
            height: 98

            Rectangle {
                y: 7
                width: parent.width
                height: parent.height - 7
                radius: 3
                color: "transparent"
                border.color: root.ui.sheet.line
            }

            Rectangle {
                x: 8
                width: title.width + 6
                height: 15
                color: root.ui.sheet.page

                Words {
                    id: title

                    x: 3
                    ui: root.ui
                    text: group.modelData.name
                }
            }

            Words {
                x: 12
                y: 24
                width: parent.width - 24
                wrapMode: Text.Wrap
                ui: root.ui
                text: group.modelData.about
            }

            PushButton {
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 10
                ui: root.ui
                text: group.modelData.button
                onClicked: Quickshell.execDetached(["hyprctl", "eval", `hl.dispatch(hl.dsp.event("muda-shell>>settings>>${group.modelData.settings}"))`])
            }
        }
    }
}
