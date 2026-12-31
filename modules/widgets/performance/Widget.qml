// SPDX-License-Identifier: GPL-3.0-or-later
// Reads only while it is seen: services.system counts who looks (setStatsActive, setGraphsActive)
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    readonly property var system: root.w.services.system
    property var history: ({ cpu: [], gpu: [], memory: [], disk: [], down: [], up: [] })
    property bool holding: false
    property var ofOneMoment: ({})
    readonly property var rows: {
        const s = root.ofOneMoment, h = root.history;
        const all = [
            { id: "cpu", name: root.w.tr("CPU"), text: root.percent(s?.cpuPercent), sub: s?.cpuTemp > 0 ? `${Math.round(s.cpuTemp)} °C` : "", values: h.cpu, top: 1 },
            { id: "gpu", name: root.w.tr("GPU"), text: root.percent(s?.gpuPercent), sub: s?.gpuTemp > 0 ? `${Math.round(s.gpuTemp)} °C` : "", values: h.gpu, top: 1 },
            { id: "memory", name: root.w.tr("Memory"), text: root.percent(s?.memPercent), sub: s?.memTotal > 0 ? `${(s.memUsed / 1073741824).toFixed(1)} / ${Math.round(s.memTotal / 1073741824)} GB` : "", values: h.memory, top: 1 },
            { id: "disk", name: root.w.tr("Disk"), text: root.percent(s?.storagePercent), sub: root.w.tr("full"), values: h.disk, top: 1 },
            { id: "network", name: root.w.tr("Network"), text: root.speed(s?.netDown), sub: "↑ " + root.speed(s?.netUp), values: h.down, second: h.up, top: 0 }
        ].filter(r => r.id !== "gpu" || s.hasGpu);
        return root.w.small ? [all.find(r => r.id === root.w.settings.what) ?? all[0]] : all;
    }

    function look(): var {
        const s = root.system;
        return {
            cpuPercent: s?.cpuPercent, cpuTemp: s?.cpuTemp, hasGpu: s?.hasGpu, gpuPercent: s?.gpuPercent, gpuTemp: s?.gpuTemp,
            memPercent: s?.memPercent, memUsed: s?.memUsed, memTotal: s?.memTotal, storagePercent: s?.storagePercent, netDown: s?.netDown, netUp: s?.netUp
        };
    }

    function percent(v: real): string {
        return `${Math.round((v || 0) * 100)} %`;
    }

    function speed(bytes: real): string {
        const b = bytes || 0;
        return b >= 1048576 ? `${(b / 1048576).toFixed(1)} MB/s` : `${Math.round(b / 1024)} KB/s`;
    }

    function hold(on: bool): void {
        if (on === root.holding)
            return;
        root.holding = on;
        root.system?.setStatsActive(on);
        root.system?.setGraphsActive?.(on);
        if (on)
            root.ofOneMoment = root.look();
    }

    Component.onCompleted: root.hold(root.w.live)
    Component.onDestruction: root.hold(false)

    Connections {
        target: root.w

        function onLiveChanged(): void {
            root.hold(root.w.live);
        }
    }

    Timer {
        running: root.w.live
        interval: 1000
        repeat: true
        onTriggered: {
            const s = root.look(), h = root.history;
            const now = { cpu: s.cpuPercent, gpu: s.gpuPercent ?? 0, memory: s.memPercent, disk: s.storagePercent, down: s.netDown ?? 0, up: s.netUp ?? 0 };
            const next = {};
            for (const k in now)
                next[k] = [...h[k], now[k]].slice(-60);
            root.ofOneMoment = s;
            root.history = next;
        }
    }

    Column {
        id: all

        readonly property real part: (root.height - (root.rows.length - 1) * spacing) / root.rows.length

        anchors.fill: parent
        spacing: 6

        Repeater {
            model: root.rows.length

            delegate: Item {
                id: line

                required property int index
                readonly property var row: root.rows[line.index]

                width: root.width
                height: all.part

                Graph {
                    x: root.w.large ? 0 : 112
                    y: root.w.large ? 20 : 0
                    width: parent.width - x
                    height: parent.height - y
                    values: line.row?.values ?? []
                    second: line.row?.second ?? []
                    peak: line.row?.top ?? 1
                }

                Txt {
                    visible: root.w.large
                    width: parent.width
                    text: `${line.row?.name}   ${line.row?.text}`
                    strong: true
                }

                Txt {
                    visible: root.w.large
                    width: parent.width
                    horizontalAlignment: Text.AlignRight
                    sub: true
                    text: line.row?.sub ?? ""
                }

                Column {
                    visible: !root.w.large
                    anchors.verticalCenter: parent.verticalCenter
                    width: 104

                    Txt {
                        width: parent.width
                        sub: true
                        text: line.row?.name ?? ""
                    }
                    Txt {
                        width: parent.width
                        strong: true
                        font.pixelSize: root.w.small ? 20 : 13
                        text: line.row?.text ?? ""
                    }
                    Txt {
                        width: parent.width
                        visible: root.w.small
                        sub: true
                        text: line.row?.sub ?? ""
                    }
                }
            }
        }
    }
}
