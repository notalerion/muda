// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    function label(seconds: int): string {
        return seconds === 0 ? root.tr("Until I close them") : root.tr("%1 seconds").arg(seconds);
    }

    SwitchRow {
        page: root
        icon: "notifications_off"
        title: root.tr("Do not disturb")
        sub: root.tr("Notifications go straight to the notification center")
        on: Boolean(root.services?.notifications?.dnd)
        onMoved: root.services.notifications.toggleDnd()
    }
    ComboRow {
        page: root
        icon: "schedule"
        title: root.tr("Dismiss notifications after this amount of time")
        value: root.sys?.notificationTime ?? 5
        choices: [5, 7, 15, 30, 60, 0].map(s => ({
                    text: root.label(s),
                    value: s
                }))
        otherText: root.label(root.sys?.notificationTime ?? 5)
        onPicked: v => root.sys.setNotificationTime(v)
    }
    SwitchRow {
        page: root
        icon: "expand_content"
        title: root.tr("Show over full screen apps")
        on: Boolean(root.sys?.notificationsOverFullscreen)
        onMoved: v => root.sys.setNotificationsOverFullscreen(v)
    }

    Heading {
        page: root
        text: root.tr("Related settings")
    }
    LinkRow {
        page: root
        icon: "focus"
        title: root.tr("Focus")
        sub: root.tr("Reduce distractions")
        onOpened: root.go(1021, -1)
    }
}
