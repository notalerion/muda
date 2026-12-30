// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import ".."

QuickToggleModel {
    id: root

    readonly property var tr: text => root.services?.i18n ? root.services.i18n.tr(text) : text
    readonly property var net: root.services?.network ?? null
    // Named after the network, "Available" while there is only a choice, as Windows does
    readonly property string label: {
        if (!root.net?.wifiEnabled)
            return root.tr("Wi-Fi");
        if (root.net.connectingSsid)
            return String(root.net.connectingSsid);
        return root.net.ssid ? String(root.net.ssid) : root.tr("Available");
    }

    name: root.tr("Wi-Fi")
    statusText: root.label
    tooltipText: root.net?.wifiProblemText || root.label
    icon: WIcons.wifiIcon
    available: !["adapter", "service", "switch"].includes(root.net?.wifiProblem ?? "")
    toggled: Boolean(root.net?.wifiEnabled)
    mainAction: () => {
        root.net?.toggleWifi();
    }
    hasMenu: true
}
