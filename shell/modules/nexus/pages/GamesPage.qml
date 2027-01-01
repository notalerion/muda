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
    Component.onCompleted: root.games.numbers.tell()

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
                    { key: "quiet", icon: "notifications_off", text: Tr.tr("No notifications"), sub: Tr.tr("They wait in the list") },
                    { key: "fast", icon: "speed", text: Tr.tr("Full speed"), sub: Tr.tr("The power mode Performance, if this computer has it") },
                    { key: "awake", icon: "desktop_windows", text: Tr.tr("The screen stays on"), sub: "" },
                    { key: "effects", icon: "stadia_controller", text: Tr.tr("Game mode"), sub: Tr.tr("No animations, blur, shadows and gaps") },
                    { key: "stillSuper", icon: "keyboard", text: Tr.tr("A tap on the Super key does nothing in a game"), sub: SettingsKit.tokens?.startOverFullscreen ? Tr.tr("While the game fills the screen. Super with another key works on") : Tr.tr("In a window as large as the screen. Over a full screen this style never opens Start") },
                    { key: "keepPointer", icon: "mouse", text: Tr.tr("Keep the pointer on the screen of the game"), sub: Tr.tr("With two screens, while the game fills one. Alt+Tab to another window lets it go") }
                ]

                ToggleRow {
                    required property var modelData

                    icon.name: modelData.icon
                    text: modelData.text
                    subtext: modelData.sub
                    checked: Boolean(root.games.during[modelData.key])
                    onToggled: root.games.setDuring(modelData.key, checked)
                }
            }
        }

        Group {
            title: Tr.tr("Over a game")

            PickRow {
                page: root
                enabled: root.games.numbers.there
                icon: "speed"
                label: Tr.tr("Show the numbers")
                choices: root.games.numbers.shows.map(s => ({ text: s.name, value: s.id }))
                value: root.games.numbers.show
                onPicked: value => root.games.numbers.setShow(value)
            }
        }

        NoteText {
            text: [root.games.numbers.note, root.games.numbers.there ? Tr.tr("Super+Shift+G shows and hides them. A limit for one game: Show all games, the wheel on its picture.") : ""].filter(Boolean).join(" ")
        }

        NoteText {
            text: root.games.playing ? Tr.tr("A game runs now.") : Tr.tr("Everything goes back to how it was after the game.")
        }
    }
}
