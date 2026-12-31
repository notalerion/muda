// SPDX-License-Identifier: GPL-3.0-or-later
// What the computer does, asked only while `live`, all of it at one moment: each change draws the whole desktop anew. All parts from 0 to 1
import QtQuick

QtObject {
    id: root

    required property var system
    property bool live: false
    property bool graphs: false // graphics and network too
    property bool holding: false
    readonly property int every: 3530
    property real cpu: 0
    property real memory: 0
    property real disk: 0
    property real gpu: 0
    property real used: 0
    property real cpuTemp: 0
    property real gpuTemp: 0

    signal looked()

    readonly property Timer clock: Timer {
        running: root.live
        interval: 1200
        repeat: true
        onRunningChanged: interval = 1200
        onTriggered: {
            root.look();
            const left = root.every - Date.now() % root.every;
            interval = left < 200 ? left + root.every : left;
        }
    }

    function look(): void {
        const s = root.system;
        root.cpu = root.part(s?.cpuPercent);
        root.memory = root.part(s?.memPercent);
        root.disk = root.part(s?.storagePercent);
        root.gpu = root.part(s?.gpuPercent);
        root.used = s?.memUsed ?? 0;
        root.cpuTemp = Math.round(s?.cpuTemp ?? 0);
        root.gpuTemp = Math.round(s?.gpuTemp ?? 0);
        root.looked();
    }

    function part(value: var): real {
        return Math.round(Math.max(0, Math.min(1, Number(value) || 0)) * 100) / 100;
    }

    function hold(on: bool): void {
        if (on === root.holding)
            return;
        root.holding = on;
        root.system?.setStatsActive(on);
        if (root.graphs)
            root.system?.setGraphsActive(on);
        if (on)
            root.look();
    }

    function speed(bytes: real): string {
        return bytes >= 1048576 ? (bytes / 1048576).toFixed(1) + " MB/s" : Math.round(bytes / 1024) + " KB/s";
    }

    onLiveChanged: root.hold(root.live)
    Component.onCompleted: root.hold(root.live)
    Component.onDestruction: root.hold(false)
}
