// SPDX-License-Identifier: GPL-3.0-or-later
// A drive: used, free, capacity and the ring
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Column {
    id: root

    required property var ui
    required property var drive
    required property string path
    readonly property color usedInk: "#26a0da"
    readonly property color freeInk: ui.sheet.rest

    Etched { ui: root.ui }

    Repeater {
        model: [
            { text: root.ui.tr("Used space:"), bytes: root.drive.used, ink: root.usedInk },
            { text: root.ui.tr("Free space:"), bytes: root.drive.free, ink: root.freeInk },
            { text: root.ui.tr("Capacity:"), bytes: root.drive.all }
        ]

        Item {
            id: row

            required property var modelData

            width: parent.width
            height: modelData.ink ? 24 : 34

            Rectangle {
                visible: Boolean(row.modelData.ink)
                anchors.verticalCenter: parent.verticalCenter
                width: 13
                height: 13
                radius: 2
                color: row.modelData.ink ?? "transparent"
                border.color: root.ui.sheet.edge
            }

            Words {
                x: 22
                anchors.verticalCenter: parent.verticalCenter
                ui: root.ui
                text: row.modelData.text
            }

            Words {
                anchors.right: parent.right
                anchors.rightMargin: 74
                anchors.verticalCenter: parent.verticalCenter
                ui: root.ui
                text: root.ui.tr("%1 bytes").arg(root.ui.texts.number(row.modelData.bytes))
            }

            Words {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                ui: root.ui
                text: root.ui.texts.size(row.modelData.bytes)
            }
        }
    }

    Canvas {
        id: ring

        readonly property real part: root.drive.used / Math.max(1, root.drive.used + root.drive.free)
        readonly property color rest: root.freeInk

        anchors.horizontalCenter: parent.horizontalCenter
        width: 96
        height: 96
        onPartChanged: requestPaint()
        onRestChanged: requestPaint()
        onPaint: {
            const c = getContext("2d");
            c.reset();
            c.lineWidth = 17;
            for (const [part, ink] of [[1, ring.rest], [ring.part, root.usedInk]]) {
                c.beginPath();
                c.strokeStyle = ink;
                c.arc(48, 48, 38, -Math.PI / 2, 2 * Math.PI * part - Math.PI / 2);
                c.stroke();
            }
        }
    }

    Words {
        anchors.horizontalCenter: parent.horizontalCenter
        topPadding: 8
        ui: root.ui
        text: root.ui.tr("Drive %1").arg(root.path)
    }
}
