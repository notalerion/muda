// SPDX-License-Identifier: GPL-3.0-only
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

WidgetCardFrame {
    id: sysCard

    readonly property real cpuVal: Math.max(0, Math.min(1, Number(sysCard.services?.system?.cpuPercent ?? 0)))
    readonly property real cpuTempVal: Number(sysCard.services?.system?.cpuTemp ?? 0)
    readonly property real memVal: Math.max(0, Math.min(1, Number(sysCard.services?.system?.memPercent ?? 0)))
    readonly property real memUsedBytes: Number(sysCard.services?.system?.memUsed ?? 0)
    readonly property real memTotalBytes: Number(sysCard.services?.system?.memTotal ?? 0)
    readonly property real diskVal: Math.max(0, Math.min(1, Number(sysCard.services?.system?.storagePercent ?? 0)))
    readonly property bool hasBattery: Boolean(sysCard.services?.power?.hasBattery)
    readonly property int batteryPct: Math.max(0, Math.min(100, Number(sysCard.services?.power?.batteryPercent ?? 100)))
    readonly property bool isCharging: Boolean(sysCard.services?.power?.charging)
    readonly property string powerProfile: String(sysCard.services?.power?.profile ?? "balanced")
    readonly property bool hasPerformanceProfile: Boolean(sysCard.services?.power?.hasPerformanceProfile)
    readonly property bool netConnected: Boolean(sysCard.services?.network?.connected)
    readonly property string netType: String(sysCard.services?.network?.type ?? "wifi")
    readonly property string netSsid: String(sysCard.services?.network?.ssid ?? "")
    readonly property int netStrength: Math.max(0, Math.min(100, Number(sysCard.services?.network?.strength ?? 0)))
    readonly property string uptimeStr: String(sysCard.services?.system?.uptime ?? "")
    readonly property bool idleInhibitOn: Boolean(sysCard.services?.system?.idleInhibit)
    readonly property bool gameModeOn: Boolean(sysCard.services?.system?.gameMode)

    function formatGiB(bytes: real): string {
        if (bytes <= 0)
            return "";
        return `${(bytes / (1024 * 1024 * 1024)).toFixed(1)} GB`;
    }

    title: sysCard.tr("System")
    subtitle: sysCard.uptimeStr !== "" ? `${sysCard.tr("Up")} ${sysCard.uptimeStr}` : ""
    appIconName: "utilities-system-monitor"
    iconName: "desktop"
    iconFilled: false

    GridLayout {
        Layout.fillWidth: true
        columns: 2
        columnSpacing: 8
        rowSpacing: 8

        MeterTile {
            Layout.fillWidth: true
            label: sysCard.tr("CPU")
            detail: sysCard.cpuTempVal > 0 ? `${Math.round(sysCard.cpuTempVal)}°C` : ""
            valueText: `${Math.round(sysCard.cpuVal * 100)}%`
            ratio: sysCard.cpuVal
        }

        MeterTile {
            Layout.fillWidth: true
            label: sysCard.tr("Memory")
            detail: sysCard.memTotalBytes > 0 ? sysCard.formatGiB(sysCard.memUsedBytes) : ""
            valueText: `${Math.round(sysCard.memVal * 100)}%`
            ratio: sysCard.memVal
        }

        MeterTile {
            Layout.fillWidth: true
            label: sysCard.hasBattery
                ? (sysCard.isCharging ? sysCard.tr("Charging") : sysCard.tr("Battery"))
                : sysCard.tr("Storage")
            detail: sysCard.hasBattery ? "" : ""
            valueText: sysCard.hasBattery
                ? `${sysCard.batteryPct}%`
                : `${Math.round(sysCard.diskVal * 100)}%`
            ratio: sysCard.hasBattery ? (sysCard.batteryPct / 100) : sysCard.diskVal
        }

        MeterTile {
            Layout.fillWidth: true
            label: sysCard.netType === "ethernet" ? sysCard.tr("Ethernet") : sysCard.tr("Wi-Fi")
            detail: ""
            valueText: sysCard.netConnected
                ? (sysCard.netSsid !== "" ? sysCard.netSsid : sysCard.tr("Connected"))
                : sysCard.tr("Offline")
            ratio: sysCard.netConnected ? (sysCard.netType === "ethernet" ? 1 : (sysCard.netStrength / 100)) : 0
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        WText {
            text: sysCard.tr("Power mode")
            color: Looks.colors.subfg
            font.pixelSize: Looks.font.pixelSize.normal
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            PowerModePill {
                Layout.fillWidth: true
                label: sysCard.tr("Saver")
                modeId: "power-saver"
            }

            PowerModePill {
                Layout.fillWidth: true
                label: sysCard.tr("Balanced")
                modeId: "balanced"
            }

            PowerModePill {
                visible: sysCard.hasPerformanceProfile || sysCard.powerProfile === "performance"
                Layout.fillWidth: true
                label: sysCard.tr("Best")
                modeId: "performance"
            }
        }
    }

    WPanelSeparator {
        visible: !sysCard.compactCard
    }

    RowLayout {
        visible: !sysCard.compactCard
        Layout.fillWidth: true
        spacing: 12

        WText {
            Layout.fillWidth: true
            text: sysCard.tr("Keep awake")
            font.pixelSize: Looks.font.pixelSize.normal
        }

        WSwitch {
            checked: sysCard.idleInhibitOn
            onClicked: {
                if (sysCard.services?.system?.toggleIdleInhibit)
                    sysCard.services.system.toggleIdleInhibit();
            }
        }
    }

    RowLayout {
        visible: !sysCard.compactCard
        Layout.fillWidth: true
        spacing: 12

        WText {
            Layout.fillWidth: true
            text: sysCard.tr("Game mode")
            font.pixelSize: Looks.font.pixelSize.normal
        }

        WSwitch {
            checked: sysCard.gameModeOn
            onClicked: {
                if (sysCard.services?.system?.toggleGameMode)
                    sysCard.services.system.toggleGameMode();
            }
        }
    }

    component MeterTile: Rectangle {
        id: meter

        required property string label
        required property string detail
        required property string valueText
        required property real ratio

        implicitHeight: 54
        radius: 6
        color: Looks.colors.bg0Base

        ColumnLayout {
            anchors {
                fill: parent
                leftMargin: 10
                rightMargin: 10
                topMargin: 8
                bottomMargin: 8
            }
            spacing: 4

            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                WText {
                    text: meter.label
                    color: Looks.colors.subfg
                    font.pixelSize: Looks.font.pixelSize.normal
                }

                WText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideRight
                    text: meter.detail
                    color: Looks.colors.subfg
                    font.pixelSize: Looks.font.pixelSize.normal
                }
            }

            WText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: meter.valueText
                font.pixelSize: Looks.font.pixelSize.normal
                font.weight: Looks.font.weight.strong
            }

            WProgressBar {
                Layout.fillWidth: true
                from: 0
                to: 1
                value: meter.ratio
            }
        }
    }

    component PowerModePill: WChoiceButton {
        id: pill

        required property string label
        required property string modeId

        implicitHeight: 30
        checked: sysCard.powerProfile === pill.modeId
        text: pill.label
        onClicked: {
            if (sysCard.services?.power?.setProfile)
                sysCard.services.power.setProfile(pill.modeId);
        }
    }
}
