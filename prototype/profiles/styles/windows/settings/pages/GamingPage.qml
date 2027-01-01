// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    SwitchRow {
        page: root
        icon: "gaming"
        title: root.tr("Game Mode")
        sub: root.tr("Turn off animations, blur, shadows and gaps while you play")
        on: Boolean(root.services?.system?.gameMode)
        onMoved: root.services.system.toggleGameMode()
    }
    SwitchRow {
        page: root
        icon: "notifications_off"
        title: root.tr("Do not disturb")
        sub: root.tr("Notifications go straight to the notification center")
        on: Boolean(root.services?.notifications?.dnd)
        onMoved: root.services.notifications.toggleDnd()
    }
    LinkRow {
        page: root
        icon: "gaming"
        title: root.tr("Games")
        sub: root.tr("All games in one place, quiet and speed while one runs")
        onOpened: root.go(1131, -1)
    }
    LinkRow {
        page: root
        icon: "camera"
        title: root.tr("Captures")
        sub: root.tr("Where screenshots and recordings are saved")
        onOpened: root.go(1135, -1)
    }
    LinkRow {
        page: root
        icon: "gaming"
        title: root.tr("Game controllers")
        sub: root.tr("Battery, test sticks and buttons")
        onOpened: root.go(1048, -1)
    }
}
