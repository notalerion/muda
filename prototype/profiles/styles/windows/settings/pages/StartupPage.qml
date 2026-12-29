// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    property string order: "name"
    property bool waited: false
    readonly property var items: [...(root.sys?.startupApps ?? [])].sort((a, b) => (root.order === "state" ? b.on - a.on : 0) || a.name.localeCompare(b.name))

    Component.onCompleted: root.sys?.readStartup?.()

    Item {
        width: root.width
        height: note.height + 44

        Label {
            id: note

            width: parent.width
            page: root
            soft: true
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
            text: root.tr("Apps can start by themselves when you sign in. Turning one off does not remove it.")
        }
        MenuButton {
            x: parent.width - width
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 4
            page: root
            label: root.tr("Sort by:")
            value: root.order
            choices: [
                { text: root.tr("Name"), value: "name" },
                { text: root.tr("Status"), value: "state" }
            ]
            onPicked: v => root.order = v
        }
    }

    Repeater {
        model: root.items

        AppRow {
            id: row

            required property var modelData

            page: root
            picture: root.services?.apps?.iconForAny([row.modelData.icon, row.modelData.id.replace(/\.desktop$/, "")]) ?? ""
            title: row.modelData.name
            sub: row.modelData.comment !== row.modelData.name ? row.modelData.comment : ""

            Item {
                width: toggle.width
                height: 40

                RowSwitch {
                    id: toggle

                    anchors.rightMargin: 0
                    page: root
                    on: row.modelData.on
                    onMoved: v => root.sys.setStartup(row.modelData.id, v)
                }
            }
        }
    }
    Label {
        page: root
        visible: root.sys?.startupApps?.length === 0
        soft: true
        text: root.tr("No app starts by itself")
    }
    ErrorLabel {
        page: root
        width: root.width
        text: root.sys?.appsError ?? ""
    }
    // The list is the work of modules/task-manager
    Label {
        page: root
        width: root.width
        visible: root.waited && !root.sys?.startupApps
        wrapMode: Text.Wrap
        text: root.tr("The list of these apps comes from the module Task Manager, which is not installed.")
    }
    Timer {
        running: true
        interval: 2000
        onTriggered: root.waited = true
    }
}
