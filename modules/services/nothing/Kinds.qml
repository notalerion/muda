// SPDX-License-Identifier: GPL-3.0-or-later
// The groups: lines with their number beside the list, or a row of pills above it
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "parts" as Parts

Grid {
    id: root

    property var ui: null
    property bool upright: false
    readonly property var model: ui.model

    columns: upright ? 1 : 20
    spacing: upright ? 0 : 8

    Repeater {
        model: ScriptModel {
            values: ["", ...root.model.kinds.map(k => k.id)]
        }

        Item {
            id: kind

            required property string modelData
            readonly property string word: modelData ? root.model.kindNames[modelData] : root.model.tr("All groups")
            readonly property int amount: modelData ? root.model.kinds.find(k => k.id === modelData)?.count ?? 0 : root.model.services.length
            readonly property bool current: root.model.page === "services" && root.model.kind === modelData

            function use(): void {
                root.model.page = "services";
                root.model.kind = modelData;
                root.model.show = "all";
            }

            width: root.upright ? root.width : pill.width
            height: 32
            activeFocusOnTab: root.upright
            Accessible.role: Accessible.Button
            Accessible.name: `${word}, ${amount}`
            Accessible.checked: current
            Accessible.onPressAction: use()
            Keys.onSpacePressed: use()
            Keys.onReturnPressed: use()

            Rectangle {
                visible: root.upright && kind.current
                anchors.verticalCenter: parent.verticalCenter
                width: 6
                height: 6
                radius: 3
                color: root.ui.text
            }

            Parts.Words {
                visible: root.upright
                x: kind.current ? 16 : 0
                anchors.verticalCenter: parent.verticalCenter
                ui: root.ui
                size: 14
                color: kind.current || mouse.containsMouse ? root.ui.text : root.ui.dim
                font.underline: kind.activeFocus
                text: kind.word

                Behavior on x {
                    NumberAnimation {
                        duration: 120
                        easing.type: Easing.OutCubic
                    }
                }
            }

            Parts.Words {
                visible: root.upright
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                ui: root.ui
                size: 12
                mono: true
                color: kind.current ? root.ui.text : root.ui.dim
                text: kind.amount
            }

            MouseArea {
                id: mouse

                anchors.fill: parent
                enabled: root.upright
                hoverEnabled: true
                onClicked: kind.use()
            }

            Key {
                id: pill

                visible: !root.upright
                ui: root.ui
                current: kind.current
                text: kind.word
                onClicked: kind.use()
            }
        }
    }
}
