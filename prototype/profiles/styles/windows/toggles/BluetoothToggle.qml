// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import ".."

QuickToggleModel {
    id: root

    readonly property var tr: text => root.services?.i18n ? root.services.i18n.tr(text) : text
    readonly property int connectedCount: Number(root.services?.bluetooth?.connectedCount ?? 0)

    name: root.tr("Bluetooth")
    // Off: its name. On: the device, or how many
    statusText: {
        if (!root.toggled)
            return root.name;
        if (root.connectedCount === 0)
            return root.tr("Not connected");
        const first = (root.services.bluetooth.devices ?? []).find(d => d.connected);
        return root.connectedCount === 1 && first?.name ? String(first.name) : `${root.connectedCount} ${root.tr("connected")}`;
    }
    tooltipText: root.services?.bluetooth?.problemText || root.statusText
    icon: WIcons.bluetoothIcon
    available: Boolean(root.services?.bluetooth?.available ?? true)
    toggled: Boolean(root.services?.bluetooth?.enabled ?? false)
    mainAction: () => {
        root.services?.bluetooth?.toggle();
    }
    hasMenu: true
}
