pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.modules.nexus
import qs.pieces
import qs.utils

ColumnLayout {
    id: root

    required property PopoutState popouts
    readonly property var bt: SettingsKit.services?.bluetooth ?? null
    readonly property var all: root.bt?.devices ?? []

    Component.onCompleted: root.bt?.clearError()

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
        disabled: !root.bt?.available || root.bt.busy
        onToggled: on => root.bt.setEnabled(on)
    }

    SwitchLine {
        text: Tr.trCtx("Discovering", "bluetooth adapter state")
        checked: Boolean(root.bt?.discovering)
        disabled: !root.bt?.enabled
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

            SecondPress {
                id: again
            }

            LinkRow {
                Layout.rightMargin: 0
                on: Boolean(line.device?.connected)
                busy: Boolean(line.device?.connecting || line.device?.disconnecting)
                onPressed: {
                    const settingsShowTheCode = !on && !line.device?.paired;
                    root.bt.toggleDevice(line.modelData);
                    if (settingsShowTheCode)
                        root.popouts.detachRequested("bluetooth");
                }

                MaterialIcon {
                    text: Icons.getBluetoothIcon(line.device?.icon ?? "")
                }

                StyledText {
                    Layout.leftMargin: Tokens.spacing.extraSmall
                    Layout.rightMargin: Tokens.spacing.extraSmall
                    Layout.fillWidth: true
                    text: again.sure ? Tr.tr("Press again to remove") : line.device?.name ?? ""
                    color: again.sure ? Colours.palette.error : Colours.palette.onSurface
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
                    onClicked: {
                        if (again.press())
                            root.bt.forget(line.modelData);
                    }
                }

                MaterialIcon {
                    id: bin

                    anchors.centerIn: parent
                    text: "delete"
                    color: again.sure ? Colours.palette.error : Colours.palette.onSurface
                }
            }
        }
    }

    StyledText {
        Layout.fillWidth: true
        Layout.rightMargin: Tokens.padding.extraSmall
        visible: text !== ""
        text: root.bt?.error ?? ""
        color: Colours.palette.error
        font: Tokens.font.body.small
        wrapMode: Text.WordWrap
    }

    TextButton {
        visible: Boolean(root.bt?.errorAgain)
        type: TextButton.Tonal
        text: Tr.tr("Try again")
        onClicked: root.bt.tryAgain()
    }

    SettingsButton {
        popouts: root.popouts
        page: "bluetooth"
    }
}
