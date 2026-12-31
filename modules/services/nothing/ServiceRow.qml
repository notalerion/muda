// SPDX-License-Identifier: GPL-3.0-or-later
// A service in one line; open, it shows its figures and buttons below
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "parts" as Parts

Fold {
    id: root

    readonly property var s: model.serviceById[ident] ?? null
    readonly property bool trouble: s !== null && model.inTrouble(s)
    readonly property bool runs: s !== null && model.runs(s)
    readonly property bool busy: Boolean(model.busy[ident])

    lineHeight: 52
    indent: 36
    more: s ? details : null

    Rectangle {
        id: lamp

        x: 14
        anchors.verticalCenter: parent.verticalCenter
        width: 8
        height: 8
        radius: 4
        color: root.trouble ? root.ui.red : root.runs ? root.ui.text : "transparent"
        border.width: root.trouble || root.runs ? 0 : 1
        border.color: root.ui.dim

        SequentialAnimation on opacity {
            running: root.busy && root.visible
            loops: Animation.Infinite
            onStopped: lamp.opacity = 1

            NumberAnimation {
                to: 0.2
                duration: 400
            }
            NumberAnimation {
                to: 1
                duration: 400
            }
        }
    }

    Column {
        x: 36
        width: figures.x - x - 16
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        Parts.Words {
            width: parent.width
            ui: root.ui
            size: 14
            text: root.s?.name ?? ""
        }

        Parts.Words {
            visible: text !== ""
            width: parent.width
            ui: root.ui
            size: 11
            color: root.ui.dim
            text: root.s?.about ?? ""
        }
    }

    Row {
        id: figures

        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter

        component Cell: Parts.Words {
            ui: root.ui
            size: 12
            mono: true
            horizontalAlignment: Text.AlignRight
        }

        Cell {
            visible: root.s !== null && (root.s.state !== "running" || root.busy)
            color: root.trouble ? root.ui.red : root.ui.dim
            text: root.s ? root.model.stateText(root.s) : ""
        }

        Cell {
            visible: root.wide && root.s?.state === "running" && !root.busy
            width: 64
            color: root.s && root.s.cpu >= 0.5 ? root.ui.text : root.ui.dim
            text: root.s ? root.model.percent(root.s.cpu) : ""
        }

        Cell {
            visible: root.s?.state === "running" && !root.busy
            width: 84
            text: root.s ? root.model.size(root.s.memory) : ""
        }
    }

    Component {
        id: details

        Column {
            spacing: 14

            Parts.Words {
                visible: text !== ""
                width: parent.width
                ui: root.ui
                size: 12
                wrapMode: Text.Wrap
                color: root.trouble ? root.ui.text : root.ui.dim
                text: root.model.troubleText(root.s) || (root.s?.vital ? root.model.tr("If it stops: %1").arg(root.s.vital) : "")
            }

            Facts {
                width: parent.width
                ui: root.ui
                facts: root.model.facts(root.ident, ["state", "since", "restarts", "cpu", "memory", "program", "pid", "boot", "scope", "unit"])
            }

            Flow {
                visible: (root.s?.ports.length ?? 0) > 0
                width: parent.width
                spacing: 8

                Repeater {
                    model: root.s?.ports ?? []

                    Key {
                        required property string modelData
                        readonly property var port: root.model.portById[modelData] ?? null

                        ui: root.ui
                        text: port ? root.model.tr("Port %1, %2").arg(port.port).arg(root.model.reachText(port).toLowerCase()) : ""
                        onClicked: root.model.goToPort(modelData)
                    }
                }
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
                        current: modelData === "start"
                        text: ["log", "clear", "folder"].includes(modelData) ? deed.text : deed.says
                        about: deed.says
                        onClicked: deed.run()
                    }
                }
            }
        }
    }
}
