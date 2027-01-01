pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Bluetooth
import Caelestia.I18n
import qs.utils
import qs.modules.nexus
import qs.modules.nexus.common

RowsPage {
    id: root

    readonly property var bt: SettingsKit.services?.bluetooth ?? null
    readonly property var phones: SettingsKit.services?.telephoneSound ?? null
    readonly property BluetoothDevice device: root.nState.selectedBtDevice
    readonly property bool connected: root.device?.state === BluetoothDeviceState.Connected
    readonly property bool changing: (!root.connected && Boolean(root.bt?.trying.includes(root.device?.address))) || root.device?.state === BluetoothDeviceState.Disconnecting

    onDeviceChanged: {
        // Auto close when device lost
        if (!root.device)
            root.nState.closeSubPage();
    }

    title: root.device?.name ?? Tr.trCtx("Device", "unnamed bluetooth device")

    Group {
        first: true

        InfoRow {
            icon: Icons.getBluetoothIcon(root.device?.icon ?? "")
            label: root.changing ? Tr.tr("One moment...") : root.connected ? Tr.trCtx("Connected", "bluetooth device state") : Tr.tr("Not connected")
            value: root.device?.batteryAvailable ? Tr.tr("Battery %1").arg(Strings.percentOne(root.device.battery)) : ""
            actions: [{ text: root.connected ? Tr.trCtx("Disconnect", "button") : Tr.trCtx("Connect", "button"), off: root.changing, run: () => root.bt.toggleDevice(root.device.address) }]
        }

        TextFieldRow {
            label: Tr.tr("Name")
            value: root.device?.name ?? ""
            onEditingFinished: words => {
                if (root.device && words.trim() !== "" && words.trim() !== root.device.name)
                    root.bt.rename(root.device.address, words);
            }
        }
    }

    NoteText {
        bad: true
        text: root.bt?.errorId === root.device?.address ? root.bt?.error ?? "" : ""
        action: root.bt?.errorAgain ? Tr.tr("Try again") : ""
        onActed: root.bt.tryAgain()
    }

    Group {
        visible: music.offered

        ToggleRow {
            id: music

            readonly property string address: root.device?.address ?? ""
            readonly property bool offered: Boolean(root.phones?.canPlay(root.bt?.devices.find(d => d.id === music.address)))

            text: root.phones?.title ?? ""
            subtext: root.phones?.hint ?? ""
            checked: Boolean(root.phones?.isOn(music.address))
            onToggled: root.phones.setOn(music.address, checked)
        }
    }

    NoteText {
        bad: true
        text: root.phones?.errorId === root.device?.address ? root.phones?.error ?? "" : ""
    }

    Group {
        RowTable {
            table: [
                {
                    icon: "check", text: Tr.trCtx("Trusted", "bluetooth device state"), about: Tr.tr("Allow this device to connect automatically"),
                    get: () => root.device?.trusted ?? false, set: on => root.device.trusted = on
                },
                {
                    icon: "close", text: Tr.trCtx("Blocked", "bluetooth device state"), about: Tr.tr("Prevent this device from connecting"),
                    get: () => root.device?.blocked ?? false, set: on => root.device.blocked = on
                },
                {
                    icon: "power", text: Tr.tr("Wake allowed"), about: Tr.tr("Allow this device to wake the system"),
                    get: () => root.device?.wakeAllowed ?? false, set: on => root.device.wakeAllowed = on
                }
            ]
        }
    }

    Group {
        InfoRow {
            label: Tr.trCtx("Address", "bluetooth MAC address")
            value: root.device?.address ?? ""
        }

        ConfirmRow {
            action: Tr.tr("Remove this device")
            question: Tr.tr("Press again to remove it")
            onConfirmed: root.bt.forget(root.device.address)
        }
    }
}
