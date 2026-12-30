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
        model: [
            { id: "running", glyph: "running", text: root.model.tr("Running") },
            { id: "failed", glyph: "failed", text: root.model.tr("Failed") },
            { id: "ports", glyph: "ports", text: root.model.tr("Open ports") },
            { id: "outside", glyph: "everybody", text: root.width < 780 ? root.model.tr("From outside") : root.model.tr("Reachable from outside") }
        ]

        Rectangle {
            id: card

            required property var modelData
            readonly property int amount: root.model.summary[modelData.id]
            readonly property bool alarm: modelData.id === "failed" && amount > 0
            readonly property bool current: modelData.id === "ports" ? root.model.page === "ports" && root.model.reach === "" : modelData.id === "outside" ? root.model.page === "ports" && root.model.reach === "outside" : root.model.page === "services" && root.model.show === modelData.id

            function use(): void {
                const id = modelData.id, was = current;
                root.model.kind = "";
                if (id === "ports" || id === "outside") {
                    root.model.page = "ports";
                    root.model.reach = id === "outside" && !was ? "outside" : "";
                } else {
                    root.model.page = "services";
                    root.model.show = was ? "all" : id;
                }
            }

            width: (root.width - 24) / 4
            height: 60
            radius: 4
            color: cardMouse.pressed ? root.ui.pressed : cardMouse.containsMouse ? root.ui.controlHover : root.ui.card
            border.width: activeFocus ? 2 : 1
            border.color: activeFocus ? root.ui.text : root.ui.cardStroke
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: `${modelData.text}: ${amount}`
            Accessible.checked: current
            Accessible.onPressAction: use()
            Keys.onSpacePressed: use()
            Keys.onReturnPressed: use()

            Glyph {
                x: 16
                visible: card.width > 120
                anchors.verticalCenter: parent.verticalCenter
                ui: root.ui
                size: 20
                name: card.modelData.glyph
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
                    text: card.modelData.text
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

            MouseArea {
                id: cardMouse

                anchors.fill: parent
                hoverEnabled: true
                onClicked: card.use()
            }
        }
    }
}
