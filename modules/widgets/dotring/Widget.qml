// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/home/Home.qml
import QtQuick
import "../kit"
import "../kit/dot" as Dot

Dot.Plate {
    id: root

    property var w
    readonly property color ink: root.w.look.fg
    readonly property var system: root.w.services.system
    readonly property var power: root.w.services.power
    readonly property string wanted: root.w.settings.what ?? "auto"
    readonly property bool battery: root.power?.hasBattery === true && ["auto", "battery"].includes(root.wanted)
    readonly property string what: root.battery ? "battery" : ["auto", "battery"].includes(root.wanted) ? root.system?.hasGpu ? "gpu" : "cpu" : root.wanted
    readonly property var shown: ({
        battery: { part: (root.power?.batteryPercent ?? 0) / 100, label: root.power?.charging ? root.w.tr("charging") : root.w.tr("battery") },
        cpu: { part: stats.cpu, label: root.w.tr("cpu %") },
        memory: { part: stats.memory, label: root.w.tr("ram %") },
        gpu: { part: stats.gpu, label: root.system?.gpuTemp > 0 ? root.w.tr("gpu · %1°").arg(Math.round(root.system.gpuTemp)) : root.w.tr("gpu %") },
        disk: { part: stats.disk, label: root.w.tr("disk %") }
    })[root.what]

    round: true

    Stats {
        id: stats

        system: root.system
        live: root.w.live && !root.battery
        graphs: ["auto", "battery", "gpu"].includes(root.wanted)
    }

    Dot.Ring {
        anchors { fill: parent; margins: 12 }
        f: root.shown.part
        animate: root.battery
        on: root.battery && !root.power.charging && root.shown.part < 0.15 ? Dot.Face.red : Dot.Face.fg
    }
    Column {
        anchors.centerIn: parent

        Dot.Num {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Math.round(root.shown.part * 100)
            font.pixelSize: 72
        }
        Dot.Lb {
            anchors.horizontalCenter: parent.horizontalCenter
            topPadding: 8
            w: root.w
            width: Math.min(implicitWidth, 150)
            elide: Text.ElideRight
            text: root.shown.label
        }
    }
}
