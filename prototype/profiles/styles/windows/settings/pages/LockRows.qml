// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// When this device locks and turns its screen off
Column {
    id: root

    required property var page

    width: root.page.width
    spacing: 4

    IdleRow {
        page: root.page
        icon: "lock"
        action: "lock"
        title: root.page.tr("Lock my device after")
        sub: root.page.tr("Time without mouse or keyboard")
    }
    IdleRow {
        page: root.page
        icon: "monitor"
        action: "dpms off"
        title: root.page.tr("Turn my screen off after")
    }
    SwitchRow {
        page: root.page
        icon: "sleep"
        title: root.page.tr("Lock before sleep")
        sub: root.page.tr("Ask for the password after waking up")
        on: Boolean(root.page.sys?.lockBeforeSleep)
        onMoved: v => root.page.sys.setLockBeforeSleep(v)
    }
    SwitchRow {
        page: root.page
        icon: "music_note"
        title: root.page.tr("Stay unlocked while media plays")
        on: Boolean(root.page.sys?.awakeWithAudio)
        onMoved: v => root.page.sys.setAwakeWithAudio(v)
    }
}
