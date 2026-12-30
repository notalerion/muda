// SPDX-License-Identifier: GPL-3.0-or-later
// What the computer does, asked only while `live`. All parts from 0 to 1
import QtQuick

QtObject {
    id: root

    required property var system
    property bool live: false
    property bool graphs: false // graphics and network too
    property bool holding: false
    readonly property real cpu: root.part(root.system?.cpuPercent)
    readonly property real memory: root.part(root.system?.memPercent)
    readonly property real disk: root.part(root.system?.storagePercent)
    readonly property real gpu: root.part(root.system?.gpuPercent)

    function part(value: var): real {
        return Math.max(0, Math.min(1, Number(value) || 0));
    }

    function hold(on: bool): void {
        if (on === root.holding)
            return;
        root.holding = on;
        root.system?.setStatsActive(on);
        if (root.graphs)
            root.system?.setGraphsActive(on);
    }

    function speed(bytes: real): string {
        return bytes >= 1048576 ? (bytes / 1048576).toFixed(1) + " MB/s" : Math.round(bytes / 1024) + " KB/s";
    }

    onLiveChanged: root.hold(root.live)
    Component.onCompleted: root.hold(root.live)
    Component.onDestruction: root.hold(false)
}
