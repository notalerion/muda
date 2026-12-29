// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    LinkRow {
        page: root
        visible: Boolean(root.sys?.hasTool("kcm_clock"))
        external: true
        icon: "schedule"
        title: root.tr("Date & time")
        sub: root.tr("Time zone, automatic clock settings")
        onOpened: root.sys.openTool("kcm_clock")
    }
    LinkRow {
        page: root
        icon: "globe"
        title: root.tr("Language & region")
        sub: root.tr("Display language, clock format, units")
        onOpened: root.go(1056, -1)
    }
}
