// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    DeviceHeader { page: root }

    LinkRow {
        page: root
        icon: "monitor"
        title: root.tr("Display")
        sub: root.tr("Monitors, brightness")
        onOpened: root.go(1020, -1)
    }
    LinkRow {
        page: root
        icon: "volume_up"
        title: root.tr("Sound")
        sub: root.tr("Volume levels, output, input, sound devices")
        onOpened: root.go(1024, -1)
    }
    LinkRow {
        page: root
        icon: "notifications"
        title: root.tr("Notifications")
        sub: root.tr("Alerts from apps and system, do not disturb")
        onOpened: root.go(1026, -1)
    }
    LinkRow {
        page: root
        icon: "focus"
        title: root.tr("Focus")
        sub: root.tr("Reduce distractions")
        onOpened: root.go(1021, -1)
    }
    LinkRow {
        page: root
        icon: "power"
        title: root.tr("Power & battery")
        sub: root.services?.power?.hasBattery ? root.tr("Sleep, battery usage, power mode") : root.tr("Screen and sleep, power mode")
        onOpened: root.go(1022, -1)
    }
    LinkRow {
        page: root
        icon: "storage"
        title: root.tr("Storage")
        sub: root.tr("Storage space, drives")
        onOpened: root.go(1023, -1)
    }
    LinkRow {
        page: root
        icon: "multitasking"
        title: root.tr("Multitasking")
        sub: root.tr("Snap windows, desktops, task switching")
        onOpened: root.go(1059, -1)
    }
    LinkRow {
        page: root
        icon: "build"
        title: root.tr("Troubleshoot")
        sub: root.tr("Find and repair problems with sound, network, printer and more")
        onOpened: root.go(1100, -1)
    }
    LinkRow {
        page: root
        icon: "shield"
        title: root.tr("Recovery")
        sub: root.tr("Restore points, uninstall the last update")
        onOpened: root.go(1112, -1)
    }
    LinkRow {
        page: root
        icon: "clipboard"
        title: root.tr("Clipboard")
        sub: root.tr("Cut and copy history, clear")
        onOpened: root.go(1060, -1)
    }
    LinkRow {
        page: root
        icon: "history"
        title: root.tr("Open again & sets")
        sub: root.tr("Windows after signing in, programs by one click, first start")
        onOpened: root.go(1130, -1)
    }
    LinkRow {
        page: root
        icon: "home"
        title: root.tr("Known screens and places")
        sub: root.tr("What is remembered of each display, place and device")
        onOpened: root.go(1079, -1)
    }
    LinkRow {
        page: root
        icon: "devices"
        title: root.tr("Shared desk")
        sub: root.tr("Mouse, keyboard, clipboard and files across computers")
        onOpened: root.go(1057, -1)
    }
    LinkRow {
        page: root
        icon: "build"
        title: root.tr("Services")
        sub: root.tr("Media player, volume and brightness keys")
        onOpened: root.go(1027, -1)
    }
    LinkRow {
        page: root
        icon: "info"
        title: root.tr("About")
        sub: root.tr("Device specifications, versions")
        onOpened: root.go(1025, -1)
    }
}
