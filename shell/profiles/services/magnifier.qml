// SPDX-License-Identifier: GPL-3.0-or-later
// The magnifier: hypr/hyprland/tools.lua does it and tells the shell how large (SmallTools.qml).
import QtQuick
import Quickshell
import Caelestia.I18n
import qs.services
import qs.utils

Scope {
    id: root

    required property var shortcuts

    property real zoom: 1
    // Where the pointer is on the screen, 0 to 1: the part that is seen lies around it
    property point pointer: Qt.point(0.5, 0.5)
    readonly property alias wayOut: saying.shown

    onZoomChanged: Sent.hold("zoom", root.zoom > 1 ? root.sendAgain : null)

    function sendAgain(): void {
        Hypr.extras.message(`eval hl.config({ cursor = { zoom_factor = ${root.zoom} } }) require("hyprland.hide_pointer").follow_magnifier()`);
    }

    // 1 larger, -1 smaller, 0 off
    function step(by: int): void {
        Hypr.extras.message(`eval require("hyprland.tools").magnify(${by})`);
    }

    function begin(smaller: string, off: string): void {
        const keys = key => root.shortcuts.parts(key).join(" + ");
        saying.show([smaller === "" ? "" : Tr.tr("%1: smaller").arg(keys(smaller)), off === "" ? "" : Tr.tr("%1: off").arg(keys(off))].filter(t => t !== "").join("   "));
    }

    Moment {
        id: saying

        interval: 6000
    }
}
