// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Opened files: on or off, for how long, clear
Page {
    id: root

    readonly property var privacy: root.services?.privacy ?? null

    Component.onCompleted: root.privacy?.loadRecent()

    SwitchRow {
        page: root
        icon: "history"
        title: root.tr("Store my activity history on this device")
        sub: root.tr("Files you open appear in Start, Explorer and the menus of apps")
        on: Boolean(root.privacy?.recent.on)
        onMoved: v => root.privacy.setRecent(v)
    }
    ComboRow {
        page: root
        enabled: Boolean(root.privacy?.recent.on)
        icon: "schedule"
        title: root.tr("Keep it for")
        choices: [
            { text: root.tr("1 day"), value: 1 },
            { text: root.tr("7 days"), value: 7 },
            { text: root.tr("30 days"), value: 30 },
            { text: root.tr("Forever"), value: -1 }
        ]
        value: root.privacy?.recent.days
        otherText: root.tr("%1 days").arg(root.privacy?.recent.days ?? 0)
        onPicked: v => root.privacy.setRecentDays(v)
    }
    ButtonRow {
        page: root
        icon: "delete"
        title: root.tr("Clear activity history")
        sub: root.privacy?.recent.count > 0 ? root.tr("%1 files are listed. The files themselves stay").arg(root.privacy.recent.count) : root.tr("Nothing is stored")
        button: root.tr("Clear history")
        ready: root.privacy?.recent.count > 0
        onPressed: sure.open()
    }
    ErrorLabel {
        page: root
        width: root.width
        text: root.privacy?.error ?? ""
    }

    Dialog {
        id: sure

        page: root
        title: root.tr("Clear activity history?")
        accept: root.tr("Clear")
        onAccepted: root.privacy.clearRecent()

        Label {
            page: root
            width: parent.width
            wrapMode: Text.Wrap
            text: root.tr("The list of the files you opened becomes empty. The files themselves stay.")
        }
    }
}
