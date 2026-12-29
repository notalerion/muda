// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    Component.onCompleted: root.services?.timelang?.load()

    ClockHeader { page: root }
    LinkRow {
        page: root
        icon: "schedule"
        title: root.tr("Date & time")
        sub: root.tr("Time zone, automatic clock settings, calendar format")
        onOpened: root.go(1090, -1)
    }
    LinkRow {
        page: root
        icon: "globe"
        title: root.tr("Language & region")
        sub: root.tr("Display language, keyboards, regional format")
        onOpened: root.go(1056, -1)
    }
    LinkRow {
        page: root
        icon: "keyboard"
        title: root.tr("Typing")
        sub: root.tr("Keyboard repeat, Num Lock")
        onOpened: root.go(1073, -1)
    }
}
