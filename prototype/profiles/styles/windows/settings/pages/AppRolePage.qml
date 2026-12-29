// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// One job, such as "Terminal": which installed app does it, and which others there are
Page {
    id: root

    readonly property string role: root.sys?.openedRole ?? ""
    readonly property var facts: root.sys?.roles?.[root.role] ?? null
    readonly property string now: root.sys?.roleApp?.(root.role) ?? ""

    Component.onCompleted: root.sys?.readApps?.()

    AppJobs {
        id: jobs

        page: root
    }
    Heading {
        page: root
        topPadding: 0
        text: jobs.list.find(j => j.role === root.role)?.title ?? ""
    }
    Repeater {
        model: root.facts?.apps ?? []

        AppRow {
            id: row

            required property string modelData
            readonly property var app: root.sys?.app?.(row.modelData) ?? null
            readonly property bool current: row.modelData === root.now

            page: root
            visible: row.app !== null
            picture: row.app?.picture ?? ""
            title: row.app?.name ?? ""
            sub: row.app?.comment ?? ""

            PushButton {
                page: root
                primary: !row.current
                enabled: !row.current && !root.sys?.appsBusy
                text: row.current ? root.tr("Default") : root.tr("Set default")
                onClicked: {
                    if (enabled)
                        root.sys.setRole(root.role, row.modelData);
                }
            }
        }
    }
    Label {
        page: root
        visible: (root.facts?.apps ?? []).length === 0
        soft: true
        text: root.tr("No installed app does this")
    }
    ErrorLabel {
        page: root
        width: root.width
        text: root.sys?.appsError ?? ""
    }
    AppRow {
        page: root
        visible: Boolean(root.facts?.chosen)
        title: root.tr("Undo your choice")
        sub: root.tr("Back to the app and file types from before")

        PushButton {
            page: root
            enabled: !root.sys?.appsBusy
            text: root.tr("Reset")
            onClicked: {
                if (enabled)
                    root.sys.setRole(root.role, "");
            }
        }
    }

    Heading {
        page: root
        visible: (root.facts?.get ?? []).length > 0
        text: root.tr("Get more apps")
    }
    Repeater {
        model: root.facts?.get ?? []

        AppRow {
            id: other

            required property var modelData

            page: root
            picture: root.sys?.icon?.("package-x-generic") ?? ""
            title: other.modelData.name
            sub: root.tr("Package: %1").arg(other.modelData.package)

            PushButton {
                page: root
                text: root.tr("Get")
                // Opens a terminal that asks first
                onClicked: root.sys.getProgram(other.modelData.package)
            }
        }
    }
}
