// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import ".."

QuickToggleModel {
    id: root

    readonly property var tr: text => root.services?.i18n ? root.services.i18n.tr(text) : text

    name: root.tr("Mute mic")
    statusText: root.toggled ? root.tr("Muted") : root.tr("On")
    toggled: Boolean(root.services?.audio?.micMuted ?? false)
    icon: WIcons.micIcon
    tooltipText: root.tr("Mute mic | Right-click for volume mixer & device selector")
    mainAction: () => {
        root.services?.audio?.toggleMicMute();
    }
    hasMenu: true
}
