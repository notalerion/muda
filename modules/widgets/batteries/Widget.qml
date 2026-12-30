// SPDX-License-Identifier: GPL-3.0-or-later
// Every battery UPower knows; it tells changes itself, nothing is asked again and again
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.UPower
import "../kit"

Item {
    id: root

    property var w
    readonly property var list: UPower.devices.values.filter(d => d.ready && d.isPresent !== false && d.type !== UPowerDeviceType.LinePower && (d.percentage > 0 || d.isLaptopBattery)).map(d => ({
                name: d.isLaptopBattery ? root.w.tr("This PC") : d.model || root.w.tr("Device"),
                // Without the backup power, like everywhere else
                part: d.isLaptopBattery && root.w.services?.power?.hasBattery ? root.w.services.power.batteryPercent / 100 : d.percentage,
                charging: d.state === UPowerDeviceState.Charging,
                icon: d.isLaptopBattery ? "laptop" : d.type === UPowerDeviceType.Mouse || d.type === UPowerDeviceType.Touchpad ? "mouse" : d.type === UPowerDeviceType.Keyboard ? "keyboard" : d.type === UPowerDeviceType.GamingInput ? "sports_esports" : d.type === UPowerDeviceType.Phone ? "smartphone" : [UPowerDeviceType.Headset, UPowerDeviceType.Headphones].includes(d.type) ? "headphones" : "battery_full"
            }))

    Rows {
        anchors.fill: parent
        model: root.list

        delegate: Item {
            id: line

            required property var modelData

            width: ListView.view.width
            height: 42

            Glyph {
                anchors.verticalCenter: parent.verticalCenter
                name: line.modelData.icon
                size: 20
            }
            Txt {
                x: 32
                y: 4
                width: parent.width - 100
                text: line.modelData.name
            }
            Txt {
                anchors.right: parent.right
                y: 4
                strong: true
                color: line.modelData.part <= 0.15 && !line.modelData.charging ? root.w.look.bad : root.w.look.fg
                text: `${line.modelData.charging ? "+ " : ""}${Math.round(line.modelData.part * 100)} %`
            }
            Meter {
                x: 32
                y: 28
                width: parent.width - x
                value: line.modelData.part
                color2: line.modelData.part <= 0.15 && !line.modelData.charging ? root.w.look.bad : root.w.look.accent
            }
        }
    }

    Empty {
        visible: root.list.length === 0
        icon: "battery_full"
        text: root.w.tr("No device with a battery")
    }
}
