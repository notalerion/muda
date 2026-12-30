// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import ".."

QuickToggleModel {
    id: root

    readonly property var tr: text => root.services?.i18n ? root.services.i18n.tr(text) : text

    name: root.tr("Audio output")
    statusText: root.toggled ? root.tr("Unmuted") : root.tr("Muted")
    tooltipText: root.tr("Audio output | Right-click for volume mixer & device selector")
    toggled: !(root.services?.audio?.muted ?? false)
    icon: WIcons.volumeIcon
    mainAction: () => {
        root.services?.audio?.toggleMute();
    }
    hasMenu: true
}
