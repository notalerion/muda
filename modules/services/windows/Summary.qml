// SPDX-License-Identifier: GPL-3.0-or-later
// The four figures on top, as cards; a click shows only what a card counts
pragma ComponentBehavior: Bound

import QtQuick
import "../kit" as Kit

Row {
    id: root

    property var ui: null
    readonly property var model: ui.model

    spacing: 8

    Repeater {
        model: root.model.figures

        CardButton {
            id: card

            required property var modelData
            readonly property int amount: root.model.summary[modelData.id]
            readonly property bool alarm: modelData.id === "failed" && amount > 0
            readonly property bool current: root.model.isFigure(modelData.id)
            readonly property string words: modelData.id === "outside" && root.width >= 780 ? root.model.tr("Reachable from outside") : modelData.name

            width: (root.width - 24) / 4
            height: 60
            ui: root.ui
            says: `${words}: ${amount}`
            Accessible.checked: current
            onClicked: root.model.pickFigure(modelData.id)

            Glyph {
                x: 16
                visible: card.width > 120
                anchors.verticalCenter: parent.verticalCenter
                ui: root.ui
                size: 20
                name: card.modelData.id === "outside" ? "everybody" : card.modelData.id
                color: card.alarm ? root.ui.bad : card.modelData.id === "running" ? root.ui.good : card.modelData.id === "failed" ? root.ui.dim : root.ui.accentColor
            }

            Column {
                x: card.width > 120 ? 52 : 12
                width: parent.width - x - 8
                anchors.verticalCenter: parent.verticalCenter

                Kit.Words {
                    width: parent.width
                    ui: root.ui
                    size: 20
                    strong: true
                    color: card.alarm ? root.ui.bad : root.ui.text
                    text: root.model.ready ? card.amount : "–"
                }

                Kit.Words {
                    width: parent.width
                    ui: root.ui
                    color: root.ui.dim
                    text: card.words
                }
            }

            Rectangle {
                visible: card.current
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                width: 32
                height: 3
                radius: 1.5
                color: root.ui.accentColor
            }
        }
    }
}
