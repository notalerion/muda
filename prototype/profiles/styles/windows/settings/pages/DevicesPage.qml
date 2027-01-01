// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces

Page {
    id: root

    readonly property var bt: root.services?.bluetooth ?? null
    readonly property var mine: (root.bt?.devices ?? []).filter(d => d.paired || d.connected)

    Component.onCompleted: root.bt?.clearError()

    SwitchRow {
        page: root
        icon: "bluetooth"
        title: root.tr("Bluetooth")
        enabled: Boolean(root.bt?.available) && !root.bt.busy
        sub: root.bt?.problem === "service" || root.bt?.problem === "adapter" ? root.bt.problemText : root.bt?.enabled ? `${root.tr("This computer is called")} "${root.bt.ownName}"` : root.tr("Turn on to use your devices")
        on: Boolean(root.bt?.enabled)
        onMoved: v => root.bt.setEnabled(v)
    }
    LinkRow {
        page: root
        arrow: false
        enabled: Boolean(root.bt?.enabled)
        icon: "plus"
        title: root.tr("Devices")
        sub: root.mine.map(d => `${d.name || root.tr("Unknown device")}${d.connected ? "" : ` (${root.tr("Not connected")})`}${d.battery >= 0 ? `, ${Math.round(d.battery * 100)}%` : ""}`).join(" · ") || root.tr("Mouse, keyboard, pen, audio, displays and docks, and more")
        onOpened: root.go(1035, -1)

        PushButton {
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            page: root
            primary: true
            text: root.tr("Add device")
            onClicked: root.go(1035, -1)
        }
    }

    Heading {
        page: root
        visible: drives.count > 0
        text: root.tr("USB drives")
    }
    Repeater {
        id: drives

        model: KeyedRows {
            objectProp: "id"
            rows: root.services?.devices?.drives ?? []
        }

        LinkRow {
            id: drive

            required property var modelData

            page: root
            arrow: false
            icon: "usb"
            title: drive.modelData.name
            sub: [root.services.devices.limitText(drive.modelData), drive.modelData.volumes.map(v => `${root.services.devices.title(v, null)} (${root.services.storage.size(v.size)})`).join(", ")].filter(Boolean).join(" · ")
            onOpened: root.services.devices.open(drive.modelData.volumes[0].device)

            PushButton {
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                page: root
                enabled: root.services?.devices?.ejecting === ""
                text: root.tr("Eject")
                onClicked: root.services.devices.eject(drive.modelData.id)
            }
        }
    }

    Item {
        width: 1
        height: 16
    }
    LinkRow {
        page: root
        icon: "smartphone"
        title: root.tr("Mobile devices & sharing")
        sub: root.tr("Phone Link, nearby sharing")
        onOpened: root.go(1120, -1)
    }
    LinkRow {
        page: root
        icon: "printer"
        title: root.tr("Printers & scanners")
        sub: root.tr("Add, queue, test page")
        onOpened: root.go(1070, -1)
    }
    LinkRow {
        page: root
        icon: "camera"
        title: root.tr("Cameras")
        sub: root.tr("See yourself before a call")
        onOpened: root.go(1083, -1)
    }
    LinkRow {
        page: root
        icon: "mouse"
        title: root.tr("Mouse")
        sub: root.tr("Buttons, mouse pointer speed, scrolling")
        onOpened: root.go(1071, -1)
    }
    LinkRow {
        page: root
        icon: "touchpad"
        title: root.tr("Touchpad")
        sub: root.tr("Taps, gestures, scrolling")
        onOpened: root.go(1072, -1)
    }
    LinkRow {
        page: root
        icon: "keyboard"
        title: root.tr("Typing")
        sub: root.tr("Repeat rate, Num Lock")
        onOpened: root.go(1073, -1)
    }
    LinkRow {
        page: root
        icon: "pen"
        title: root.tr("Pen & touch screen")
        sub: root.tr("Which hand, screen for the pen, touch on or off")
        onOpened: root.go(1074, -1)
    }
    LinkRow {
        page: root
        icon: "speed"
        title: root.tr("Fans and device support")
        sub: root.services?.hardware?.knownText || root.tr("Fan mode, recognised devices, add yours")
        onOpened: root.go(1082, -1)
    }
    LinkRow {
        page: root
        icon: "play_circle"
        title: root.tr("AutoPlay")
        sub: root.tr("Defaults for removable drives")
        onOpened: root.go(1075, -1)
    }
    LinkRow {
        page: root
        icon: "computer"
        title: root.tr("Device Manager")
        sub: root.tr("Devices of this computer and their drivers")
        onOpened: root.go(1076, -1)
    }
}
