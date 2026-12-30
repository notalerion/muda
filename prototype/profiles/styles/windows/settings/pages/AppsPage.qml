// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    LinkRow {
        page: root
        external: true
        icon: "store"
        title: root.tr("Store")
        sub: root.tr("Find, install, update and remove programs")
        onOpened: root.services.session.execApp("store")
    }
    LinkRow {
        page: root
        icon: "apps"
        title: root.tr("Installed apps")
        sub: root.tr("Uninstall, defaults, Start menu")
        onOpened: root.go(1040, -1)
    }
    LinkRow {
        page: root
        icon: "default_apps"
        title: root.tr("Default apps")
        sub: root.tr("Defaults for file and link types, other defaults")
        onOpened: root.go(1042, -1)
    }
    LinkRow {
        page: root
        icon: "startup"
        title: root.tr("Startup")
        sub: root.tr("Apps that start automatically when you sign in")
        onOpened: root.go(1043, -1)
    }
    LinkRow {
        page: root
        icon: "terminal"
        title: root.tr("Terminal")
        sub: root.tr("Text size, transparency, cursor")
        onOpened: root.go(1133, -1)
    }
}
