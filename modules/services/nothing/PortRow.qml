// SPDX-License-Identifier: GPL-3.0-or-later
// An open port in one line: its number in dots, and one, two or three lit dots for who can reach it
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "parts" as Parts

Fold {
    id: root

    readonly property var p: model.portById[ident] ?? null

    lineHeight: 60
    indent: 114
    more: p ? details : null

    Parts.Digits {
        id: number

        x: 14
        anchors.verticalCenter: parent.verticalCenter
        width: 92
        ui: root.ui
        size: 26
        text: root.p?.port ?? ""
    }

    Column {
        x: 114
        width: reach.x - x - 16
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        Parts.Words {
            width: parent.width
            ui: root.ui
            size: 14
            text: root.p?.name ?? ""
        }

        Parts.Words {
            width: parent.width
            ui: root.ui
            size: 11
            color: root.ui.dim
            text: root.p ? [root.p.protocol.toUpperCase(), root.p.program !== root.p.name ? root.p.program : "", root.wide ? "" : root.model.reachText(root.p)].filter(Boolean).join(", ") : ""
        }
    }

    Row {
        id: reach

        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 5

        Parts.Words {
            visible: root.wide
            width: implicitWidth + 8
            anchors.verticalCenter: parent.verticalCenter
            ui: root.ui
            size: 12
            mono: true
            color: root.p?.reach === "computer" ? root.ui.dim : root.ui.text
            text: root.p ? root.model.reachText(root.p) : ""
        }

        Repeater {
            model: 3

            Rectangle {
                required property int index

                anchors.verticalCenter: parent.verticalCenter
                width: 8
                height: 8
                radius: 4
                color: index <= ["computer", "network", "everybody"].indexOf(root.p?.reach ?? "") ? root.ui.text : root.ui.dotOff
            }
        }
    }

    Component {
        id: details

        Column {
            spacing: 14

            Parts.Words {
                width: parent.width
                ui: root.ui
                size: 12
                color: root.ui.dim
                wrapMode: Text.Wrap
                text: root.p ? root.model.reachAbout(root.p) : ""
            }

            Facts {
                width: parent.width
                ui: root.ui
                facts: root.model.facts(root.ident, ["address", "program", "pid", "service"])
            }

            Flow {
                width: parent.width
                spacing: 8

                Repeater {
                    model: ScriptModel {
                        values: root.model.buttons(root.ident)
                    }

                    Key {
                        required property string modelData
                        readonly property var deed: root.model.deed(root.ident, modelData)

                        ui: root.ui
                        enabled: !deed.off
                        current: modelData === "web"
                        text: ["log", "clear", "folder"].includes(modelData) ? deed.text : deed.says
                        about: deed.says
                        onClicked: deed.run()
                    }
                }
            }
        }
    }
}
