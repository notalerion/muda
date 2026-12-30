// SPDX-License-Identifier: GPL-3.0-or-later
// Batteries under 15 %, of this computer and of its devices. UPower tells changes itself
import QtQuick
import Quickshell.Services.UPower

QtObject {
    readonly property var low: UPower.devices.values.filter(d => d.ready && d.isPresent !== false && d.type !== UPowerDeviceType.LinePower && d.state !== UPowerDeviceState.Charging && d.percentage > 0 && d.percentage < 0.15).map(d => ({ name: d.isLaptopBattery ? qsTr("The battery") : d.model || qsTr("A device") }))
}
