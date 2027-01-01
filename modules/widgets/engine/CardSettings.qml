// SPDX-License-Identifier: GPL-3.0-or-later
// The settings a widget lists in widget.json: bool, choice, text, folder
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Rows {
    id: root

    required property var card
    readonly property var context: root.card.context
    readonly property var engine: root.card.engine

    spacing: 8
    model: root.visible ? root.context.info?.settings ?? [] : []

    delegate: Column {
        id: line

        required property var modelData
        readonly property var value: root.context.settings[line.modelData.key]

        width: ListView.view.width
        spacing: 4

        Item {
            width: parent.width
            height: 22

            Txt {
                width: parent.width - 44
                height: parent.height
                text: root.engine.tr(line.modelData.label ?? line.modelData.key)
            }

            Toggle {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: line.modelData.type === "bool"
                on: line.value === true
                onClicked: root.context.set(line.modelData.key, line.value !== true)
            }
        }

        Flow {
            width: parent.width
            spacing: 4
            visible: line.modelData.type === "choice"

            Repeater {
                model: line.modelData.type === "choice" ? line.modelData.choices : []

                delegate: Btn {
                    required property var modelData

                    text: root.engine.tr(modelData.label)
                    on: line.value === modelData.value
                    onClicked: root.context.set(line.modelData.key, modelData.value)
                }
            }
        }

        Loader {
            width: parent.width
            active: ["text", "folder"].includes(line.modelData.type)
            visible: active
            sourceComponent: Field {
                hint: root.engine.tr(line.modelData.hint ?? "")
                Component.onCompleted: text = String(line.value ?? "")
                input.onTextEdited: later.restart()
                onAccepted: {
                    later.stop();
                    root.context.set(line.modelData.key, text.trim());
                    root.card.page = "";
                }
                Component.onDestruction: {
                    if (later.running)
                        root.context.set(line.modelData.key, text.trim());
                }

                Timer {
                    id: later

                    interval: 700
                    onTriggered: root.context.set(line.modelData.key, parent.text.trim())
                }
            }
        }
    }
}
