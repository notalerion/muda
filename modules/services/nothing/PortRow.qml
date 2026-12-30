// SPDX-License-Identifier: GPL-3.0-or-later
// An open port in one line: its number in dots, and one, two or three lit dots for who can reach it
pragma ComponentBehavior: Bound

import QtQuick
import "parts" as Parts

Item {
    id: root

    property var ui: null
    property string ident: ""
    property bool open: false
    readonly property var model: ui.model
    readonly property var p: model.portById[ident] ?? null
    readonly property var owner: p ? model.serviceById[p.service] ?? null : null
    readonly property bool wide: width >= 560
    signal used

    height: 60 + (open ? more.height : 0)
    clip: true

    Behavior on height {
        enabled: root.ui.settled

        NumberAnimation {
            duration: 160
            easing.type: Easing.OutCubic
        }
    }

    Item {
        width: parent.width
        height: 60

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

        MouseArea {
            anchors.fill: parent
            onClicked: root.used()
        }
    }

    Loader {
        id: more

        y: 60
        width: parent.width
        height: item ? (item as Item).implicitHeight : 0
        active: root.open && root.p !== null

        sourceComponent: Item {
            implicitHeight: below.height + 18

            Column {
                id: below

                x: 114
                width: parent.width - x - 14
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
                    facts: root.p ? [
                        [root.model.tr("Address"), root.model.addressText(root.p)],
                        [root.model.tr("Program"), root.p.program],
                        [root.model.tr("PID"), root.p.pid ? String(root.p.pid) : ""],
                        [root.model.tr("Service"), root.owner?.name ?? ""]
                    ] : []
                }

                Flow {
                    width: parent.width
                    spacing: 8

                    Key {
                        visible: root.p?.web ?? false
                        ui: root.ui
                        current: true
                        text: root.model.tr("Open in browser")
                        onClicked: root.model.openWeb(root.p.id)
                    }

                    Key {
                        ui: root.ui
                        text: root.model.tr("Copy address")
                        onClicked: root.model.copyAddress(root.p.id)
                    }

                    Key {
                        visible: root.owner !== null
                        ui: root.ui
                        text: root.model.tr("Go to service")
                        onClicked: root.model.goToService(root.owner.id)
                    }

                    Key {
                        visible: root.p?.mine ?? false
                        enabled: !root.model.busy[root.ident]
                        ui: root.ui
                        text: root.model.tr("End program")
                        onClicked: root.model.end(root.p.id)
                    }
                }
            }
        }
    }
}
