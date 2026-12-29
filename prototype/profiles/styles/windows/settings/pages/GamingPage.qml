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
        visible: Boolean(root.sys?.hasTool("kcm_gamecontroller"))
        external: true
        icon: "gaming"
        title: root.tr("Game controllers")
        sub: root.tr("Test and calibrate")
        onOpened: root.sys.openTool("kcm_gamecontroller")
    }
}
