// SPDX-License-Identifier: GPL-3.0-or-later
// A service in one line; open, it shows its figures and buttons below
pragma ComponentBehavior: Bound

import QtQuick
import "parts" as Parts

Item {
    id: root

    property var ui: null
    property string ident: ""
    property bool open: false
    readonly property var model: ui.model
    readonly property var s: model.serviceById[ident] ?? null
    readonly property bool trouble: s !== null && model.inTrouble(s)
    readonly property bool runs: s !== null && s.state !== "stopped" && s.state !== "failed"
    readonly property bool wide: width >= 560
    readonly property bool busy: Boolean(model.busy[ident])
    signal used

    height: 52 + (open ? more.height : 0)
    clip: true

    Behavior on height {
        enabled: root.ui.settled

        NumberAnimation {
            duration: 160
            easing.type: Easing.OutCubic
        }
    }

    // --- The line ---
    Item {
        width: parent.width
        height: 52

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

        MouseArea {
            anchors.fill: parent
            onClicked: root.used()
        }
    }

    // --- What is below it ---
    Loader {
        id: more

        y: 52
        width: parent.width
        height: item ? (item as Item).implicitHeight : 0
        active: root.open && root.s !== null

        sourceComponent: Item {
            implicitHeight: below.height + 18

            Column {
                id: below

                x: 36
                width: parent.width - x - 14
                spacing: 14

                Parts.Words {
                    visible: text !== ""
                    width: parent.width
                    ui: root.ui
                    size: 12
                    wrapMode: Text.Wrap
                    color: root.trouble ? root.ui.text : root.ui.dim
                    text: !root.s ? "" : root.s.state === "looping" ? root.model.tr("It starts and ends again and again. The log says why.") : root.s.state === "failed" ? root.model.tr("It ended with an error. The log says why.") : root.s.vital ? root.model.tr("If it stops: %1").arg(root.s.vital) : ""
                }

                Facts {
                    width: parent.width
                    ui: root.ui
                    facts: {
                        const s = root.s, m = root.model;
                        return s ? [
                            [m.tr("Status"), m.stateText(s)],
                            [root.runs ? m.tr("Running for") : m.tr("Failed"), !s.since ? "" : root.runs ? m.since(s.since) : m.tr("%1 ago").arg(m.since(s.since))],
                            [m.tr("Restarts"), s.restarts ? String(s.restarts) : ""],
                            [m.tr("CPU"), root.runs ? m.percent(s.cpu) : ""],
                            [m.tr("Memory"), m.size(s.memory)],
                            [m.tr("Program"), s.program],
                            [m.tr("PID"), s.pid ? String(s.pid) : ""],
                            [m.tr("Starts"), m.bootText(s)],
                            [m.tr("Belongs to"), s.scope === "user" ? m.tr("You") : m.tr("System")],
                            [m.tr("Unit"), s.unit]
                        ] : [];
                    }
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

                    Key {
                        ui: root.ui
                        enabled: !root.busy
                        current: !root.runs
                        text: root.runs ? root.model.tr("Stop") : root.model.tr("Start")
                        onClicked: root.model.act(root.s.id, root.runs ? "stop" : "start")
                    }

                    Key {
                        visible: root.runs
                        ui: root.ui
                        enabled: !root.busy
                        text: root.model.tr("Restart")
                        onClicked: root.model.act(root.s.id, "restart")
                    }

                    Key {
                        ui: root.ui
                        text: root.model.tr("Log")
                        onClicked: root.model.openLog(root.s.id)
                    }

                    Key {
                        visible: root.s !== null && root.s.boot !== "fixed"
                        ui: root.ui
                        enabled: !root.busy
                        text: root.s?.boot === "on" ? root.model.tr("Do not start by itself") : root.model.tr("Start by itself")
                        onClicked: root.model.act(root.s.id, root.s.boot === "on" ? "disable" : "enable")
                    }

                    Key {
                        ui: root.ui
                        text: root.s?.pinned ? root.model.tr("Remove from favorites") : root.model.tr("Add to favorites")
                        onClicked: root.model.pin(root.s.id, !root.s.pinned)
                    }

                    Key {
                        visible: (root.s?.file ?? "") !== ""
                        ui: root.ui
                        text: root.model.tr("Open folder")
                        onClicked: root.model.openFolder(root.s.id)
                    }

                    Key {
                        visible: root.s?.state === "failed"
                        ui: root.ui
                        enabled: !root.busy
                        text: root.model.tr("Dismiss")
                        about: root.model.tr("Clear the failure")
                        onClicked: root.model.act(root.s.id, "clear")
                    }
                }
            }
        }
    }
}
