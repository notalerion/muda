// Adapted from end-4/dots-hyprland (waffle/actionCenter/wifi/WifiControl.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick

RadioPage {
    id: root

    readonly property var net: root.services?.network ?? null
    readonly property string problem: String(root.net?.wifiProblem ?? "")

    Component.onCompleted: {
        root.net?.clearError();
        root.net?.watch(true);
    }
    Component.onDestruction: root.net?.watch(false)

    title: root.tr("Wi-Fi")
    settingsText: root.tr("More Wi-Fi settings")
    settingsPage: "network"
    on: Boolean(root.net?.wifiEnabled)
    canTurn: !["adapter", "service", "switch"].includes(root.problem)
    onTurned: on => root.net.setWifi(on)
    busy: Boolean(root.net?.scanning)
    canSearch: root.problem === "" && !root.busy
    onSearchRequested: root.net.rescan()
    emptyText: root.net?.wifiProblemText || (root.busy ? root.tr("Looking for networks...") : root.tr("No networks found"))
    rows: root.net?.networks ?? []
    rowKey: "ssid"
    row: WWifiNetworkItem {
        required property var modelData

        width: ListView.view?.width ?? 0
        wifiNetwork: modelData
        services: root.services
        onSettingsRequested: root.settingsRequested(root.settingsPage)
    }
}
