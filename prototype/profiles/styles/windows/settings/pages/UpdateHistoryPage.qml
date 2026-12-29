// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    readonly property var updates: root.services?.updates ?? null

    Component.onCompleted: root.updates?.readPast()

    Label {
        page: root
        visible: root.updates?.past.length === 0
        text: root.tr("No updates have been installed yet")
        soft: true
    }

    Repeater {
        model: root.updates?.past ?? []

        Expander {
            id: day

            required property var modelData

            page: root
            icon: "monitor"
            title: root.tr("System update")
            sub: root.tr("Installed on %1").arg(root.updates.timeText(modelData.at))
            value: root.tr("%1 packages").arg(modelData.count)

            Item {
                width: parent?.width ?? 0
                height: list.height + 16

                Label {
                    id: list

                    page: root
                    x: 58
                    width: parent.width - 74
                    soft: true
                    elide: Text.ElideNone
                    lineHeight: 1.3
                    text: day.open ? day.modelData.items.map(p => `${p.name}  ${p.from} → ${p.to}`).join("\n") : ""
                }
            }
        }
    }

    Heading {
        page: root
        text: root.tr("Related settings")
    }
    LinkRow {
        page: root
        icon: "shield"
        title: root.tr("Uninstall updates")
        onOpened: root.go(1112, -1)
    }
}
