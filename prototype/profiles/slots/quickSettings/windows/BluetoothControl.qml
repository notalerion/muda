// Adapted from end-4/dots-hyprland (waffle/actionCenter/bluetooth/BluetoothControl.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick

RadioPage {
    id: root

    readonly property var bt: root.services?.bluetooth ?? null

    // Looks for new devices while it is open
    Component.onCompleted: {
        root.bt?.clearError();
        root.bt?.watch(true);
    }
    Component.onDestruction: root.bt?.watch(false)

    title: root.tr("Bluetooth")
    settingsText: root.tr("More Bluetooth settings")
    settingsPage: "bluetooth"
    on: Boolean(root.bt?.enabled)
    canTurn: Boolean(root.bt?.available)
    turning: Boolean(root.bt?.busy)
    onTurned: on => root.bt.setEnabled(on)
    busy: Boolean(root.bt?.discovering)
    canSearch: root.on && !root.busy
    onSearchRequested: root.bt.setDiscovering(true)
    emptyText: root.bt?.problemText || (root.busy ? root.tr("Looking for devices...") : root.tr("No devices found"))
    // Paired ones first; the first of each group carries its title
    rows: {
        const all = root.bt?.devices ?? [];
        const paired = all.filter(d => d.paired || d.connected);
        const found = all.filter(d => !d.paired && !d.connected && d.name);
        const titled = (list, title) => list.map((d, i) => Object.assign({ title: i === 0 ? title : "" }, d));
        return [...titled(paired, root.tr("Paired devices")), ...titled(found, root.tr("Not paired"))];
    }
    rowKey: "id"
    row: BluetoothDeviceItem {
        required property var modelData

        width: ListView.view?.width ?? 0
        device: modelData
        services: root.services
    }
}
