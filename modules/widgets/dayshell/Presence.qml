// SPDX-License-Identifier: GPL-3.0-or-later
// Nobody touched the computer for five minutes
import QtQuick
import Quickshell.Wayland

Item {
    readonly property bool away: idle.isIdle

    IdleMonitor {
        id: idle

        timeout: 300
        respectInhibitors: false
    }
}
