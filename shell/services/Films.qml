pragma Singleton
// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at modules/background/Background.qml, which had this for each screen

import Quickshell
import Quickshell.Wayland
import qs.services

Singleton {
    readonly property bool software: Quickshell.env("QT_QUICK_BACKEND") === "software" || Quickshell.env("LIBGL_ALWAYS_SOFTWARE") === "1"
    readonly property bool away: idle.isIdle
    readonly property bool rest: software || away || !Power.screensOn || Power.onBattery || Saver.on

    IdleMonitor {
        id: idle

        timeout: 90
        respectInhibitors: false
    }
}
