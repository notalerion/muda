// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import ".."

QuickToggleModel {
    id: root

    readonly property var tr: text => root.services?.i18n ? root.services.i18n.tr(text) : text

    name: root.tr("Game mode")
    toggled: Boolean(root.services?.system?.gameMode ?? false)
    icon: "games"
    tooltipText: root.tr("Game mode")
    mainAction: () => {
        root.services?.system?.toggleGameMode();
    }
}
