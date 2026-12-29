// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    property var held: null

    onSysChanged: {
        if (root.sys && !root.held) {
            root.held = root.sys;
            root.held.holdDisks(true);
        }
    }
    Component.onDestruction: root.held?.holdDisks(false)

    Label {
        page: root
        visible: (root.sys?.disks.length ?? 0) === 0
        text: root.tr("No drives found")
        soft: true
    }

    Repeater {
        model: root.sys?.disks ?? []

        Card {
            id: disk

            required property var modelData

            page: root

            Label {
                page: root
                width: parent.width - amount.width - 16
                text: disk.modelData.root ? root.tr("System drive (%1)").arg(disk.modelData.mount) : disk.modelData.mount
                font.weight: Font.DemiBold
            }
            Label {
                id: amount

                page: root
                anchors.right: parent.right
                text: disk.modelData.text
                soft: true
                font.pixelSize: 12
            }
            Rectangle {
                y: 32
                width: parent.width
                height: 6
                radius: 3
                color: root.kit?.trackBg ?? "#545454"

                Rectangle {
                    width: Math.max(6, parent.width * Math.min(1, disk.modelData.part))
                    height: 6
                    radius: 3
                    // Windows warns with red when a drive is nearly full
                    color: disk.modelData.part > 0.9 ? (root.kit?.closeHover ?? "#c42b1c") : (root.kit?.accent ?? "#4cc2ff")
                }
            }
        }
    }
}
