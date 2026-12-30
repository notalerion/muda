// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import ".."

QuickToggleModel {
    id: root

    readonly property var tr: text => root.services?.i18n ? root.services.i18n.tr(text) : text
    readonly property bool hasProfiles: root.services?.power?.hasProfiles !== false
    readonly property string profileKey: root.hasProfiles
        ? String(root.services?.power?.profile ?? "balanced").toLowerCase()
        : "balanced"

    name: root.tr("Power Profile")
    available: root.hasProfiles
    toggled: root.hasProfiles && root.profileKey !== "balanced"
    icon: root.hasProfiles ? WIcons.powerProfileIcon : "flash-on"
    statusText: {
        if (!root.hasProfiles)
            return root.tr("Balanced");
        if (root.profileKey.includes("saver"))
            return root.tr("Power Saver");
        if (root.profileKey.includes("perf"))
            return root.tr("Performance");
        return root.tr("Balanced");
    }
    tooltipText: root.tr("Click to cycle through power profiles")
    mainAction: () => {
        if (!root.hasProfiles)
            return;
        if (root.profileKey.includes("saver"))
            root.services?.power?.setProfile("balanced");
        else if (root.profileKey.includes("perf"))
            root.services?.power?.setProfile("power-saver");
        else
            root.services?.power?.setProfile("performance");
    }
}
