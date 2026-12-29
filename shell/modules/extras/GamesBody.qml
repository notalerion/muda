// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Caelestia.I18n
import qs.modules.look
import qs.modules.nexus

// Settings: all games, and what happens while one runs. The same in every style
Column {
    id: root

    readonly property var games: SettingsKit.services.games

    spacing: 6

    LookButton {
        text: Tr.tr("Show all games")
        icon: "games"
        primary: true
        onClicked: root.games.show()
    }
    LookText {
        topPadding: 10
        text: Tr.tr("While a game runs")
    }
    Repeater {
        model: [
            { id: "quiet", icon: "notifications_off", title: Tr.tr("No notifications"), sub: Tr.tr("They wait in the list") },
            { id: "fast", icon: "speed", title: Tr.tr("Full speed"), sub: Tr.tr("The power mode Performance, if this computer has it") },
            { id: "awake", icon: "monitor", title: Tr.tr("The screen stays on"), sub: "" },
            { id: "effects", icon: "games", title: Tr.tr("Game mode"), sub: Tr.tr("No animations, blur, shadows and gaps") }
        ]

        LookRow {
            required property var modelData

            width: root.width
            toggle: true
            icon: modelData.icon
            title: modelData.title
            sub: modelData.sub
            chosen: root.games.during[modelData.id]
            onClicked: root.games.setDuring(modelData.id, !chosen)
        }
    }
    LookText {
        width: parent.width
        soft: true
        font.pixelSize: 12
        text: root.games.playing ? Tr.tr("A game runs now.") : Tr.tr("Everything goes back to how it was after the game.")
    }
}
