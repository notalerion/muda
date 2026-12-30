// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Apps that start by themselves
Column {
    id: root

    property var kit: null
    property var nState: null
    property var sys: null
    property var services: null

    readonly property var apps: root.sys?.startupApps ?? null
    property bool waited: false

    spacing: 18

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    Component.onCompleted: root.sys?.readStartup?.()

    Group {
        kit: root.kit
        title: root.tr("Programs")

        Line {
            kit: root.kit
            title: root.tr("Store")
            sub: root.tr("Find, install, update and remove programs")
            actions: [{ text: root.tr("Open"), run: () => root.services.session.execApp("store") }]
        }
    }

    Group {
        kit: root.kit
        title: root.tr("After sign-in")

        Words {
            kit: root.kit
            text: root.apps?.length === 0 ? root.tr("No app starts by itself") : root.apps ? root.tr("Turning one off does not remove it.") : root.waited ? root.tr("The list of these apps comes from the module Task Manager, which is not installed.") : root.tr("One moment...")
        }
        Line {
            kit: root.kit
            visible: sub !== ""
            bad: true
            title: root.tr("That did not work")
            sub: root.sys?.appsError ?? ""
        }
        Repeater {
            model: [...(root.apps ?? [])].sort((a, b) => a.name.localeCompare(b.name))

            Toggle {
                id: app

                required property var modelData

                kit: root.kit
                title: app.modelData.name
                sub: app.modelData.comment !== app.modelData.name ? app.modelData.comment : ""
                on: app.modelData.on
                onMoved: v => root.sys.setStartup(app.modelData.id, v)
            }
        }
    }

    Group {
        kit: root.kit
        title: root.tr("In the background")

        Line {
            kit: root.kit
            title: root.tr("Services and open ports")
            sub: root.tr("What runs on this computer, and who can reach it")
            actions: [{ text: root.tr("Open"), run: () => root.services.session.execApp("services") }]
        }
    }

    Timer {
        running: true
        interval: 2000
        onTriggered: root.waited = true
    }
}
