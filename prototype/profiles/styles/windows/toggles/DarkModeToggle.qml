// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import ".."

QuickToggleModel {
    id: root

    readonly property var tr: text => root.services?.i18n ? root.services.i18n.tr(text) : text

    name: root.tr("Dark Mode")
    statusText: root.toggled ? root.tr("Dark") : root.tr("Light")
    toggled: (root.services?.profile?.mode ?? (Looks.dark ? "dark" : "light")) !== "light"
    icon: "dark-theme"
    tooltipText: root.tr("Dark Mode")
    mainAction: () => {
        const nextMode = root.toggled ? "light" : "dark";
        root.services?.profile?.setMode(nextMode);
    }
}
