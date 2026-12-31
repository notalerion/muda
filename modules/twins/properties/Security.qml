// SPDX-License-Identifier: GPL-3.0-or-later
// The page Security: owner, group and everyone, with rights that really change
// From: ../properties.qml
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Column {
    id: root

    required property var ui
    readonly property var item: ui.item ?? ({})
    readonly property bool file: item.kind === "file"
    readonly property string group: ui.changes.group ?? item.group ?? ""
    readonly property var people: [
        { name: item.owner ?? "", role: ui.tr("Owner"), shift: 6, pictures: ["user-identity", "system-users", "avatar-default"] },
        { name: group, role: ui.tr("Group"), shift: 3, pictures: ["system-users", "user-group-properties", "user-identity"] },
        { name: ui.tr("Everyone"), role: "", shift: 0, pictures: ["system-users", "user-group-properties", "user-identity"] }
    ]
    readonly property var rights: [
        { text: ui.tr("Full control"), needs: 7, undo: 2 },
        { text: ui.tr("Modify"), needs: file ? 6 : 7, undo: 2 },
        { text: file ? ui.tr("Read & execute") : ui.tr("List folder contents"), needs: 5, undo: 1 },
        { text: ui.tr("Read"), needs: 4, undo: 4 },
        { text: ui.tr("Write"), needs: 2, undo: 2 }
    ]
    property int who: 0
    readonly property var person: people[who]

    spacing: 6

    Row {
        Words {
            width: 82
            ui: root.ui
            text: root.ui.tr("Object name:")
        }

        Words {
            width: root.width - 82
            ui: root.ui
            elide: Text.ElideMiddle
            text: root.item.path ?? ""
        }
    }

    Words {
        topPadding: 6
        ui: root.ui
        text: root.ui.tr("Group or user names:")
    }

    Rectangle {
        width: parent.width
        height: 76
        color: root.ui.sheet.field
        border.color: root.ui.sheet.edge

        Repeater {
            model: root.people

            Rectangle {
                id: row

                required property var modelData
                required property int index

                x: 1
                y: 2 + index * 24
                width: parent.width - 2
                height: 24
                color: root.who === index ? root.ui.sheet.chosen : rowMouse.containsMouse ? root.ui.sheet.pointed : "transparent"

                Picture {
                    x: 5
                    anchors.verticalCenter: parent.verticalCenter
                    names: row.modelData.pictures
                }

                Words {
                    x: 27
                    width: parent.width - 32
                    anchors.verticalCenter: parent.verticalCenter
                    ui: root.ui
                    text: row.modelData.role ? `${row.modelData.name} (${row.modelData.role})` : row.modelData.name
                }

                MouseArea {
                    id: rowMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: root.who = row.index
                }
            }
        }
    }

    Item {
        width: parent.width
        height: 25

        Words {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - groupButton.width - 8
            ui: root.ui
            text: root.item.mine ? root.ui.tr("To use another group, click Change.") : root.ui.tr("Only the owner can change permissions.")
        }

        PushButton {
            id: groupButton

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            ui: root.ui
            enabled: Boolean(root.item.mine) && (root.item.groups?.length ?? 0) > 1
            text: root.ui.tr("Change...")
            onClicked: groups.popup(root.width - groups.width, 111)
        }
    }

    Item {
        width: parent.width
        height: 16

        Words {
            width: parent.width - 60
            ui: root.ui
            text: root.ui.tr("Permissions for %1").arg(root.person.name)
        }

        Words {
            anchors.right: parent.right
            anchors.rightMargin: 12
            ui: root.ui
            text: root.ui.tr("Allow")
        }
    }

    Rectangle {
        width: parent.width
        height: 112
        color: root.ui.sheet.field
        border.color: root.ui.sheet.edge

        Repeater {
            model: root.rights

            Item {
                id: right

                required property var modelData
                required property int index

                x: 1
                y: 3 + index * 21
                width: parent.width - 2
                height: 21

                Words {
                    x: 6
                    anchors.verticalCenter: parent.verticalCenter
                    ui: root.ui
                    text: right.modelData.text
                }

                Tick {
                    anchors.right: parent.right
                    anchors.rightMargin: 21
                    anchors.verticalCenter: parent.verticalCenter
                    ui: root.ui
                    enabled: Boolean(root.item.mine)
                    on: (root.ui.mode >> root.person.shift & right.modelData.needs) === right.modelData.needs
                    onToggled: root.ui.setBits((on ? right.modelData.undo : right.modelData.needs) << root.person.shift, !on)
                }
            }
        }
    }

    Menu {
        id: groups

        ui: root.ui
        entries: (root.item.groups ?? []).map(g => ({ text: g, checked: g === root.group, act: () => root.ui.change("group", g, root.item.group) }))
    }
}
