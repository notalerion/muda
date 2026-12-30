// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import ".."

QuickToggleModel {
    id: root

    readonly property var tr: text => root.services?.i18n ? root.services.i18n.tr(text) : text

    name: root.tr("Do not disturb")
    statusText: root.toggled ? root.tr("On") : root.tr("Off")
    toggled: Boolean(root.services?.notifications?.dnd ?? false)
    icon: WIcons.notificationsIcon
    tooltipText: root.tr("Do not disturb")
    mainAction: () => {
        root.services?.notifications?.toggleDnd();
    }
}
