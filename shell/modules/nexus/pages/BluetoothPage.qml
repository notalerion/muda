// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at DevicesPage.qml of the style nothing, whose service carries the codes of pairing
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.pieces
import qs.utils
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var bt: SettingsKit.services?.bluetooth ?? null
    readonly property var pairing: root.bt?.pairing ?? null
    readonly property var own: (root.bt?.devices ?? []).filter(d => d.paired || d.connected)
    readonly property var around: (root.bt?.devices ?? []).filter(d => d.name !== "" && !d.paired && !d.connected)

    title: Tr.tr("Connected devices")

    Component.onCompleted: {
        root.bt?.clearError();
        root.bt?.watch(true);
    }
    Component.onDestruction: root.bt?.watch(false)

    function state(device: var): string {
        if (device.disconnecting)
            return Tr.trCtx("Disconnecting...", "bluetooth device state");
        if (device.connecting)
            return Tr.trCtx("Connecting...", "bluetooth device state");
        return device.connected ? Tr.trCtx("Connected", "bluetooth device state") : Tr.trCtx("Saved", "bluetooth device state");
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Group {
            first: true

            ToggleRow {
                icon.name: "bluetooth"
                text: Tr.tr("Bluetooth")
                subtext: root.bt?.problemText || Tr.tr("Others see this computer as %1").arg(root.bt?.ownName ?? "")
                disabled: !root.bt?.available || root.bt.busy
                checked: root.bt?.enabled ?? false
                onToggled: root.bt.setEnabled(checked)
            }
        }

        NoteText {
            bad: true
            text: root.bt?.error ?? ""
            action: root.bt?.errorAgain ? Tr.tr("Try again") : ""
            onActed: root.bt.tryAgain()
        }

        Group {
            visible: root.pairing !== null
            title: Tr.tr("Pairing")

            InfoRow {
                icon: "bluetooth_searching"
                label: root.pairing?.name ?? ""
                subtext: root.bt?.pairingText ?? ""
                actions: [
                    ...(root.pairing?.step === "confirm" ? [{ text: Tr.tr("Yes"), run: () => root.bt.answerPairing(true) }] : []),
                    { text: root.pairing?.step === "confirm" ? Tr.tr("No") : Tr.tr("Cancel"), run: () => root.bt.answerPairing(false) }
                ]
            }

            TextFieldRow {
                id: code

                visible: root.pairing?.step === "enter"
                label: Tr.tr("Code, then Enter")
                onVisibleChanged: {
                    if (visible)
                        code.takeKeys();
                }
                onAccepted: value => {
                    root.bt.answerPairing(value);
                    code.clear();
                }
            }
        }

        Headline {
            visible: text !== ""
            text: root.pairing?.code ?? ""
        }

        Group {
            visible: root.bt?.enabled ?? false
            title: Tr.tr("Your devices")

            InfoRow {
                visible: root.own.length === 0
                icon: "devices_other"
                label: Tr.tr("No saved devices")
            }

            Repeater {
                model: KeyedRows {
                    objectProp: "id"
                    rows: root.own
                }

                InfoRow {
                    required property var modelData
                    readonly property var device: modelData

                    icon: Icons.getBluetoothIcon(device.icon ?? "")
                    picture: SettingsKit.devicePicture(`${device.icon ?? ""} ${device.name ?? ""}`)
                    label: device.name || Tr.tr("Unknown device")
                    subtext: root.state(device)
                    value: device.battery >= 0 ? Strings.percentOne(device.battery) : ""
                    actions: [
                        {
                            text: Tr.tr("More"),
                            run: () => {
                                root.nState.selectedBtDevice = root.bt.device(device.id);
                                root.nState.openSubPage("bluetooth/BtDeviceInfo.qml");
                            }
                        },
                        { text: device.connected ? Tr.trCtx("Disconnect", "button") : Tr.trCtx("Connect", "button"), off: Boolean(device.connecting), run: () => root.bt.toggleDevice(device.id) }
                    ]
                }
            }
        }

        Group {
            visible: root.bt?.enabled ?? false
            title: Tr.tr("Around you")

            InfoRow {
                visible: root.around.length === 0
                icon: "bluetooth_searching"
                label: root.bt?.discovering ? Tr.tr("Searching for devices…") : Tr.tr("No devices found")
            }

            Repeater {
                model: KeyedRows {
                    objectProp: "id"
                    rows: root.around
                }

                InfoRow {
                    required property var modelData
                    readonly property var device: modelData

                    icon: Icons.getBluetoothIcon(device.icon ?? "")
                    picture: SettingsKit.devicePicture(`${device.icon ?? ""} ${device.name ?? ""}`)
                    label: device.name ?? ""
                    subtext: device.pairing ? Tr.tr("Pairing...") : ""
                    actions: [{ text: Tr.tr("Pair"), off: root.pairing !== null, run: () => root.bt.pair(device.id) }]
                }
            }
        }

        Group {
            visible: root.bt?.enabled ?? false
            title: Tr.tr("Nearby devices may")

            ToggleRow {
                icon.name: "eye"
                text: Tr.tr("Find this computer")
                checked: root.bt?.adapter?.discoverable ?? false
                onToggled: root.bt.adapter.discoverable = checked
            }

            ToggleRow {
                icon.name: "link"
                text: Tr.tr("Pair with this computer")
                checked: root.bt?.adapter?.pairable ?? false
                onToggled: root.bt.adapter.pairable = checked
            }
        }
    }
}
