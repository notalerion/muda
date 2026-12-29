// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph System widget card: 3 circular GlyphRing telemetry dials (CPU, MEM, BAT/DISK),
// network signal segments, capability-gated power mode pills, and Keep Awake / Game Mode switches.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/nothing"

Rectangle {
    id: sysCard

    required property var services
    required property GlyphTheme theme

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

    function tr(text: string): string {
        return sysCard.services?.i18n ? sysCard.services.i18n.tr(text) : text;
    }

    function formatGiB(bytes: real): string {
        if (bytes <= 0)
            return "";
        return `${(bytes / (1024 * 1024 * 1024)).toFixed(1)}G`;
    }

    implicitHeight: sysCol.implicitHeight + 32
    radius: 24
    color: sysCard.theme.s1
    border {
        width: 1
        color: sysCard.theme.s3
    }

    ColumnLayout {
        id: sysCol

        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: 16
        }
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            GlyphLabel {
                text: sysCard.tr("system")
                px: 10
                color: sysCard.theme.grey
            }

            Item {
                Layout.fillWidth: true
            }

            GlyphLabel {
                visible: sysCard.uptimeStr !== ""
                text: `${sysCard.tr("up")} ${sysCard.uptimeStr}`
                px: 10
                color: sysCard.theme.fg
            }
        }

        // Three circular GlyphRing LED dials (CPU / MEM / BAT or DISK)
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            DialGauge {
                Layout.fillWidth: true
                label: sysCard.tr("cpu")
                detail: sysCard.cpuTempVal > 0 ? `${Math.round(sysCard.cpuTempVal)}°` : ""
                valueNumber: String(Math.round(sysCard.cpuVal * 100))
                ratio: sysCard.cpuVal
                urgent: false
            }

            DialGauge {
                Layout.fillWidth: true
                label: sysCard.tr("mem")
                detail: sysCard.memTotalBytes > 0 ? sysCard.formatGiB(sysCard.memUsedBytes) : ""
                valueNumber: String(Math.round(sysCard.memVal * 100))
                ratio: sysCard.memVal
                urgent: false
            }

            DialGauge {
                Layout.fillWidth: true
                label: sysCard.hasBattery
                    ? (sysCard.isCharging ? sysCard.tr("chg") : sysCard.tr("bat"))
                    : sysCard.tr("disk")
                detail: ""
                valueNumber: sysCard.hasBattery
                    ? String(sysCard.batteryPct)
                    : String(Math.round(sysCard.diskVal * 100))
                ratio: sysCard.hasBattery ? (sysCard.batteryPct / 100) : sysCard.diskVal
                urgent: sysCard.hasBattery && !sysCard.isCharging && sysCard.batteryPct <= 15
            }
        }

        // Network row
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 38
            radius: 14
            color: sysCard.theme.s2
            border {
                width: 1
                color: sysCard.theme.s3
            }

            RowLayout {
                anchors {
                    fill: parent
                    leftMargin: 12
                    rightMargin: 12
                }
                spacing: 10

                GlyphLabel {
                    text: sysCard.netType === "ethernet" ? sysCard.tr("eth") : sysCard.tr("wifi")
                    px: 9
                    color: sysCard.theme.grey
                }

                Text {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    text: sysCard.netConnected
                        ? (sysCard.netSsid !== "" ? sysCard.netSsid : sysCard.tr("Connected"))
                        : sysCard.tr("Offline")
                    color: sysCard.theme.fg
                    font {
                        family: sysCard.theme.fonts.ui
                        pixelSize: 12
                    }
                }

                GlyphSegments {
                    Layout.preferredWidth: 44
                    Layout.preferredHeight: 8
                    count: 6
                    gap: 2
                    value: sysCard.netConnected ? (sysCard.netType === "ethernet" ? 1 : (sysCard.netStrength / 100)) : 0
                    onColor: sysCard.theme.fg
                    offColor: sysCard.theme.s3
                }
            }
        }

        // Power mode selector (capability-gated Best option)
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            GlyphLabel {
                text: sysCard.tr("power mode")
                px: 9
                color: sysCard.theme.grey
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                PowerPill {
                    Layout.fillWidth: true
                    label: sysCard.tr("saver")
                    modeId: "power-saver"
                }

                PowerPill {
                    Layout.fillWidth: true
                    label: sysCard.tr("balanced")
                    modeId: "balanced"
                }

                PowerPill {
                    visible: sysCard.hasPerformanceProfile || sysCard.powerProfile === "performance"
                    Layout.fillWidth: true
                    label: sysCard.tr("best")
                    modeId: "performance"
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: sysCard.theme.s3
        }

        ToggleRow {
            Layout.fillWidth: true
            label: sysCard.tr("keep awake")
            active: sysCard.idleInhibitOn
            onToggled: {
                if (sysCard.services?.system?.toggleIdleInhibit)
                    sysCard.services.system.toggleIdleInhibit();
            }
        }

        ToggleRow {
            Layout.fillWidth: true
            label: sysCard.tr("game mode")
            active: sysCard.gameModeOn
            onToggled: {
                if (sysCard.services?.system?.toggleGameMode)
                    sysCard.services.system.toggleGameMode();
            }
        }
    }

    component DialGauge: ColumnLayout {
        id: dial

        required property string label
        required property string detail
        required property string valueNumber
        required property real ratio
        property bool urgent: false

        spacing: 4

        Item {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 78
            implicitHeight: 78

            GlyphRing {
                anchors.fill: parent
                count: 24
                dotSize: 3.5
                value: dial.ratio
                onColor: dial.urgent ? sysCard.theme.danger : sysCard.theme.fg
                offColor: sysCard.theme.s3
            }

            GlyphNum {
                anchors.centerIn: parent
                text: dial.valueNumber
                px: 22
                color: dial.urgent ? sysCard.theme.danger : sysCard.theme.fg
            }
        }

        GlyphLabel {
            Layout.alignment: Qt.AlignHCenter
            text: dial.detail !== "" ? `${dial.label} · ${dial.detail}` : dial.label
            px: 9
            color: sysCard.theme.grey
        }
    }

    component PowerPill: Rectangle {
        id: pPill

        required property string label
        required property string modeId

        readonly property bool selected: sysCard.powerProfile === pPill.modeId

        implicitHeight: 30
        radius: 15
        color: pPill.selected ? sysCard.theme.fg : (pMa.containsMouse ? sysCard.theme.s3 : sysCard.theme.s2)
        border {
            width: 1
            color: pPill.selected ? sysCard.theme.fg : sysCard.theme.s3
        }

        GlyphLabel {
            anchors.centerIn: parent
            text: pPill.label
            px: 9
            color: pPill.selected ? sysCard.theme.ink : sysCard.theme.fg
        }

        MouseArea {
            id: pMa

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (sysCard.services?.power?.setProfile)
                    sysCard.services.power.setProfile(pPill.modeId);
            }
        }
    }

    component ToggleRow: RowLayout {
        id: tRow

        required property string label
        required property bool active
        signal toggled()

        spacing: 12

        GlyphLabel {
            Layout.fillWidth: true
            text: tRow.label
            px: 10
            color: sysCard.theme.fg
        }

        Rectangle {
            implicitWidth: 42
            implicitHeight: 22
            radius: 11
            color: tRow.active ? sysCard.theme.fg : sysCard.theme.s2
            border {
                width: 1
                color: tRow.active ? sysCard.theme.fg : sysCard.theme.s3
            }

            Rectangle {
                x: tRow.active ? (parent.width - width - 3) : 3
                anchors.verticalCenter: parent.verticalCenter
                width: 16
                height: 16
                radius: 8
                color: tRow.active ? sysCard.theme.ink : sysCard.theme.grey

                Behavior on x {
                    NumberAnimation {
                        duration: 140
                        easing.type: Easing.OutCubic
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: tRow.toggled()
            }
        }
    }
}
