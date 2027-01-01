// SPDX-License-Identifier: GPL-3.0-or-later
// Menu of Windows 11. entries: { text, key, icon, checked, off, act }, or null for a line
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic

Popup {
    id: root

    property var ui: null
    property var entries: []
    property var shown: []
    readonly property bool marks: shown.some(e => e && (e.icon || e.checked !== undefined))

    function popup(px: real, py: real): void {
        x = Math.max(4, Math.min(px, parent.width - width - 4));
        y = Math.max(4, Math.min(py, parent.height - implicitHeight - 4));
        root.open();
    }

    onAboutToShow: root.shown = root.entries

    width: 220
    padding: 3
    enter: Transition {
        NumberAnimation {
            property: "opacity"
            from: 0
            to: 1
            duration: root.ui.time(83)
        }
    }

    background: Rectangle {
        radius: 8
        color: root.ui?.menu ?? "black"
        border.color: root.ui?.stroke ?? "black"
    }

    contentItem: Column {
        Repeater {
            model: root.visible ? root.shown : []

            Item {
                id: entry

                required property var modelData
                readonly property bool usable: modelData !== null && !modelData.off

                width: parent.width
                height: modelData ? 32 : 7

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
                    color: entryMouse.containsMouse && entry.usable ? root.ui.hover : "transparent"
                }

                Icon {
                    x: 11
                    anchors.verticalCenter: parent.verticalCenter
                    size: entry.modelData?.icon ? 16 : 12
                    name: entry.modelData?.icon ?? (entry.modelData?.checked ? "check" : "")
                    color: entry.usable ? root.ui.text : root.ui.off
                }

                Words {
                    x: root.marks ? 38 : 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x - keys.implicitWidth - 20
                    ui: root.ui
                    size: 14
                    text: entry.modelData?.text ?? ""
                    color: entry.usable ? root.ui.text : root.ui.off
                }

                Words {
                    id: keys

                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    ui: root.ui
                    text: entry.modelData?.key ?? ""
                    color: entry.usable ? root.ui.dim : root.ui.off
                }

                MouseArea {
                    id: entryMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: {
                        if (!entry.usable)
                            return;
                        const act = entry.modelData.act;
                        root.close();
                        act?.();
                    }
                }
            }
        }
    }
}
