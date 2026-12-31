pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.modules.nexus
import qs.utils

ColumnLayout {
    id: root

    required property PopoutState popouts
    readonly property var bt: SettingsKit.services?.bluetooth ?? null
    readonly property var all: root.bt?.devices ?? []

    width: Tokens.sizes.bar.bluetoothWidth
    spacing: Tokens.spacing.small

    StyledText {
        Layout.topMargin: Tokens.padding.medium
        Layout.rightMargin: Tokens.padding.extraSmall
        text: Tr.tr("Bluetooth")
        font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
    }

    SwitchLine {
        text: Tr.trCtx("Enabled", "toggle label")
        checked: Boolean(root.bt?.enabled)
        onToggled: on => root.bt.setEnabled(on)
    }

    SwitchLine {
        text: Tr.trCtx("Discovering", "bluetooth adapter state")
        checked: Boolean(root.bt?.discovering)
        onToggled: on => root.bt.setDiscovering(on)
    }

    StyledText {
        Layout.topMargin: Tokens.spacing.small
        Layout.rightMargin: Tokens.padding.extraSmall
        text: {
            const connected = root.bt?.connectedCount ?? 0;
            if (connected > 0)
                // TRANSLATORS: %n = total paired devices, %1 = how many of them are connected
                return Tr.trN("%n device available (%1 connected)", "%n devices available (%1 connected)", root.all.length).arg(connected);
            return Tr.trN("%n device available", "%n devices available", root.all.length);
        }
        color: Colours.palette.onSurfaceVariant
        font: Tokens.font.body.small
    }

    Repeater {
        model: ScriptModel {
            values: root.all.slice(0, 5).map(d => d.id)
        }

        RowLayout {
            id: line

            required property string modelData
            readonly property var device: root.all.find(d => d.id === line.modelData) ?? null

            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            LinkRow {
                Layout.rightMargin: 0
                on: Boolean(line.device?.connected)
                busy: Boolean(line.device?.connecting)
                onPressed: on ? root.bt.toggleDevice(line.modelData) : root.bt.connectDevice(line.modelData)

                MaterialIcon {
                    text: Icons.getBluetoothIcon(line.device?.icon ?? "")
                }

                StyledText {
                    Layout.leftMargin: Tokens.spacing.extraSmall
                    Layout.rightMargin: Tokens.spacing.extraSmall
                    Layout.fillWidth: true
                    text: line.device?.name ?? ""
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                }

                MaterialIcon {
                    readonly property real battery: line.device?.battery ?? -1

                    visible: Boolean(line.device?.connected)
                    text: battery >= 0 ? Icons.getBatteryIcon(battery) : "battery_alert"
                    color: battery >= 0 && battery < 0.2 ? Colours.palette.error : Colours.palette.onSurfaceVariant
                }
            }

            Item {
                visible: Boolean(line.device?.paired)
                Layout.rightMargin: Tokens.padding.extraSmall
                implicitWidth: implicitHeight
                implicitHeight: bin.implicitHeight + Tokens.padding.extraSmall

                StateLayer {
                    radius: Tokens.rounding.full
                    onClicked: root.bt.forget(line.modelData)
                }

                MaterialIcon {
                    id: bin

                    anchors.centerIn: parent
                    text: "delete"
                }
            }
        }
    }

    SettingsButton {
        popouts: root.popouts
        page: "bluetooth"
    }
}
