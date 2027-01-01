// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    property bool byState: false
    readonly property var apps: [...(SettingsData.startupApps ?? [])].sort((a, b) => (root.byState ? b.on - a.on : 0) || a.name.localeCompare(b.name))
    readonly property list<MenuItem> orders: [
        MenuItem {
            text: Tr.tr("Name")
        },
        MenuItem {
            text: Tr.tr("Status")
        }
    ]
    property bool waited: false
    readonly property var costs: ({
        little: Tr.tr("Slows the start a little"),
        some: Tr.tr("Slows the start somewhat"),
        much: Tr.tr("Slows the start much")
    })

    function about(app: var): string {
        const cost = root.costs[app.cost] ?? (app.on ? Tr.tr("Not measured yet") : "");
        return [cost, app.comment !== app.name ? app.comment : ""].filter(Boolean).join(" · ");
    }

    title: Tr.tr("Startup apps")
    isSubPage: true
    Component.onCompleted: SettingsData.readStartup()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        NoteText {
            text: Tr.tr("These start by themselves when you sign in. Turning one off does not remove it.")
        }

        NoteText {
            visible: root.apps.some(a => a.on && !root.costs[a.cost])
            text: Tr.tr("How much a program slows the start is measured the next time the computer starts.")
        }

        NoteText {
            bad: true
            text: SettingsData.appsError
        }

        SelectRow {
            visible: root.apps.length > 1
            first: true
            last: true
            label: Tr.tr("Sort by")
            menuItems: root.orders
            active: root.orders[root.byState ? 1 : 0]
            onSelected: item => root.byState = item === root.orders[1]
        }

        InfoRow {
            visible: root.apps.length === 0
            first: true
            last: true
            // The list is the work of modules/task-manager
            label: SettingsData.startupApps ? Tr.tr("No app starts by itself") : root.waited ? Tr.tr("This list needs the module Task Manager, which is not there") : Tr.tr("One moment...")
            value: ""
        }

        Repeater {
            model: root.apps

            ToggleRow {
                required property var modelData
                required property int index

                first: index === 0
                last: index === root.apps.length - 1
                text: modelData.name
                subtext: root.about(modelData)
                picture: SettingsKit.services?.apps?.iconForAny([modelData.icon, modelData.id.replace(/\.desktop$/, "")]) ?? ""
                checked: modelData.on
                onToggled: SettingsData.setStartup(modelData.id, checked)
            }
        }

        Timer {
            running: true
            interval: 2000
            onTriggered: root.waited = true
        }
    }
}
