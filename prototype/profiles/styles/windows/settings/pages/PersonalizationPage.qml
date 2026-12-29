// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    ThemeCard { page: root }

    LinkRow {
        page: root
        icon: "wallpaper"
        title: root.tr("Background")
        sub: root.tr("Background picture of each display")
        onOpened: root.go(1050, -1)
    }
    LinkRow {
        page: root
        icon: "palette"
        title: root.tr("Colors")
        sub: root.tr("Accent color, transparency effects, color mode")
        onOpened: root.go(1051, -1)
    }
    LinkRow {
        page: root
        icon: "themes"
        title: root.tr("Themes")
        sub: root.tr("Choose, mix and save themes")
        onOpened: root.go(1052, -1)
    }
    LinkRow {
        page: root
        icon: "lightbulb"
        title: root.tr("Dynamic Lighting")
        sub: root.tr("Connected devices, effects, brightness")
        onOpened: root.go(1081, -1)
    }
    LinkRow {
        page: root
        icon: "lock"
        title: root.tr("Lock screen")
        sub: root.tr("When it locks")
        onOpened: root.go(1053, -1)
    }
    LinkRow {
        page: root
        icon: "dock_to_bottom"
        title: root.tr("Taskbar")
        sub: root.tr("Taskbar behaviors, system pins")
        onOpened: root.go(1054, -1)
    }
    LinkRow {
        page: root
        icon: "text_size"
        title: root.tr("Fonts")
        sub: root.tr("Installed fonts")
        onOpened: root.go(1055, -1)
    }
}
