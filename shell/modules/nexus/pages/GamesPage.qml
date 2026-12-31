// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var games: SettingsKit.services.games

    title: Tr.tr("Games")

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Group {
            first: true

            NavRow {
                icon: "stadia_controller"
                text: Tr.tr("Show all games")
                onClicked: root.games.show()
            }
        }

        Group {
            title: Tr.tr("While a game runs")

            Repeater {
                model: [
                    { key: "quiet", text: Tr.tr("No notifications"), sub: Tr.tr("They wait in the list") },
                    { key: "fast", text: Tr.tr("Full speed"), sub: Tr.tr("The power mode Performance, if this computer has it") },
                    { key: "awake", text: Tr.tr("The screen stays on"), sub: "" },
                    { key: "effects", text: Tr.tr("Game mode"), sub: Tr.tr("No animations, blur, shadows and gaps") }
                ]

                ToggleRow {
                    required property var modelData

                    text: modelData.text
                    subtext: modelData.sub
                    checked: Boolean(root.games.during[modelData.key])
                    onToggled: root.games.setDuring(modelData.key, checked)
                }
            }
        }

        NoteText {
            text: root.games.playing ? Tr.tr("A game runs now.") : Tr.tr("Everything goes back to how it was after the game.")
        }
    }
}
