// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    SwitchRow {
        page: root
        icon: "notifications_off"
        title: root.tr("Do not disturb")
        sub: root.tr("Notifications go straight to the notification center")
        on: Boolean(root.services?.notifications?.dnd)
        onMoved: root.services.notifications.toggleDnd()
    }
    SwitchRow {
        page: root
        icon: "monitor"
        title: root.tr("Keep the screen on")
        sub: root.tr("The device neither locks nor sleeps by itself")
        on: Boolean(root.services?.system?.idleInhibit)
        onMoved: root.services.system.toggleIdleInhibit()
    }

    Heading {
        page: root
        text: root.tr("Related settings")
    }
    LinkRow {
        page: root
        icon: "notifications"
        title: root.tr("Notifications")
        sub: root.tr("Alerts from apps and system, do not disturb")
        onOpened: root.go(1026, -1)
    }
}
