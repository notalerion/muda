// SPDX-License-Identifier: GPL-3.0-or-later
// Right-click menu. entries: [text, action], or null for a line
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic

Popup {
    id: root

    property var ui: null
    property var entries: []

    function popup(px: real, py: real): void {
        x = Math.min(px, parent.width - width - 4);
        y = Math.min(py, parent.height - implicitHeight - 4);
        root.open();
    }

    width: 200
    padding: 3

    background: Rectangle {
        radius: 8
        color: root.ui?.menu ?? "black"
        border.color: root.ui?.stroke ?? "black"
    }

    contentItem: Column {
        Repeater {
            model: root.visible ? root.entries : []

            Item {
                id: entry

                required property var modelData

                width: parent.width
                height: modelData ? 30 : 7

                Rectangle {
                    visible: !entry.modelData
                    y: 3
                    width: parent.width
                    height: 1
                    color: root.ui.stroke
                }

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 1
                    radius: 4
                    color: entryMouse.containsMouse && entry.modelData ? root.ui.hover : "transparent"
                }

                Words {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    ui: root.ui
                    size: 14
                    text: entry.modelData?.[0] ?? ""
                }

                MouseArea {
                    id: entryMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: {
                        const act = entry.modelData?.[1];
                        root.close();
                        if (act)
                            act();
                    }
                }
            }
        }
    }
}
