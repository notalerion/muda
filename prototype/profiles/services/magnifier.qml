// SPDX-License-Identifier: GPL-3.0-or-later
// The magnifier: hypr/hyprland/tools.lua does it and tells the shell how large (ProfileHost.qml).
// Same file in shell/profiles/services and prototype/profiles/services.
import QtQuick
import Quickshell

QtObject {
    id: root

    property real zoom: 1
    // Where the pointer is on the screen, 0 to 1: the part that is seen lies around it
    property point pointer: Qt.point(0.5, 0.5)

    // 1 larger, -1 smaller, 0 off
    function step(by: int): void {
        Quickshell.execDetached(["hyprctl", "eval", `require("hyprland.tools").magnify(${by})`]);
    }
}
