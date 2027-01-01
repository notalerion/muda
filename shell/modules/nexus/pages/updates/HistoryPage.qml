// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.modules.nexus
import qs.modules.nexus.common

// The last updates of the system, from the log of pacman
RowsPage {
    id: root

    readonly property var updates: SettingsKit.services?.updates ?? null
    property real opened: 0

    title: Tr.tr("Update history")
    Component.onCompleted: root.updates?.readPast()

    NoteText {
        text: root.updates?.past.length === 0 ? Tr.tr("No update yet") : ""
    }

    Group {
        Repeater {
            model: root.updates?.past ?? []

            FoldRow {
                id: day

                required property var modelData

                icon: "history"
                text: root.updates.timeText(day.modelData.at)
                value: Tr.trN("%n package", "%n packages", day.modelData.count)
                open: root.opened === day.modelData.at
                onClicked: root.opened = day.open ? 0 : day.modelData.at

                NoteText {
                    text: day.modelData.items.map(p => `${p.name}  ${p.from} → ${p.to}`).join("\n")
                    textFormat: Text.PlainText
                }
            }
        }
    }
}
