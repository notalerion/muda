// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common

// As modules/extras/GamesBody.qml in the other styles, with the rows of this one
PageBase {
    id: root

    readonly property var games: SettingsKit.services.games

    title: Tr.tr("Games")

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        NavRow {
            first: true
            last: true
            icon: "stadia_controller"
            text: Tr.tr("Show all games")
            onClicked: root.games.show()
        }

        SectionHeader {
            text: Tr.tr("While a game runs")
        }

        ToggleRow {
            first: true
            text: Tr.tr("No notifications")
            subtext: Tr.tr("They wait in the list")
            checked: root.games.during.quiet
            onToggled: root.games.setDuring("quiet", checked)
        }

        ToggleRow {
            text: Tr.tr("Full speed")
            subtext: Tr.tr("The power mode Performance, if this computer has it")
            checked: root.games.during.fast
            onToggled: root.games.setDuring("fast", checked)
        }

        ToggleRow {
            text: Tr.tr("The screen stays on")
            checked: root.games.during.awake
            onToggled: root.games.setDuring("awake", checked)
        }

        ToggleRow {
            last: true
            text: Tr.tr("Game mode")
            subtext: Tr.tr("No animations, blur, shadows and gaps")
            checked: root.games.during.effects
            onToggled: root.games.setDuring("effects", checked)
        }
    }
}
