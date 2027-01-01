// SPDX-License-Identifier: GPL-3.0-or-later
pragma Singleton

import Quickshell
import Quickshell.Services.UPower

Singleton {
    id: root

    readonly property var device: UPower.displayDevice
    readonly property bool hasBattery: root.device.ready && root.device.isLaptopBattery
    readonly property real percent: root.device.percentage * 100
    readonly property bool falling: root.hasBattery && UPower.onBattery
}
