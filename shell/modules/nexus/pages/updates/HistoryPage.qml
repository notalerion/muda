// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.modules.nexus
import qs.modules.nexus.common

// The last updates of the system, from the log of pacman
PageBase {
    id: root

    readonly property var updates: SettingsKit.services?.updates ?? null

    title: Tr.tr("Update history")
    isSubPage: true
    Component.onCompleted: root.updates?.readPast()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        NoteText {
            text: root.updates?.past.length === 0 ? Tr.tr("No update yet") : ""
        }

        Repeater {
            model: root.updates?.past ?? []

            ColumnLayout {
                id: day

                required property var modelData
                required property int index
                property bool open: false

                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall / 2

                RowButton {
                    first: day.index === 0
                    last: day.index === root.updates.past.length - 1 && !day.open
                    icon: "history"
                    text: root.updates.timeText(day.modelData.at)
                    subtext: Tr.tr("%1 packages").arg(day.modelData.count)
                    trailingIcon: day.open ? "expand_less" : "expand_more"
                    onClicked: day.open = !day.open
                }

                NoteText {
                    text: day.open ? day.modelData.items.map(p => `${p.name}  ${p.from} → ${p.to}`).join("\n") : ""
                    textFormat: Text.PlainText
                }
            }
        }
    }
}
