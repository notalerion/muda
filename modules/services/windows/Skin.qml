// SPDX-License-Identifier: GPL-3.0-or-later
// From: Face.qml of services and of store. The colours and letters that the parts of this style read
import QtQuick
import Quickshell

FocusScope {
    required property var model
    required property var look

    readonly property var win: look.win
    readonly property bool dark: look.dark
    readonly property color accentColor: look.accentColor
    readonly property color accentInk: look.accentInk
    readonly property color base: look.base
    readonly property color text: look.text
    readonly property color dim: look.dim
    readonly property color off: look.off
    readonly property color hover: look.hover
    readonly property color pressed: look.pressed
    readonly property color menu: look.menu
    readonly property color stroke: look.stroke
    readonly property color strokeStrong: dark ? "#9a9a9a" : "#868686"
    readonly property color bad: look.bad
    readonly property color badBack: dark ? "#442726" : "#fde7e9"
    readonly property color warn: dark ? "#fce100" : "#9d5d00"
    readonly property color warnBack: dark ? "#433519" : "#fff4ce"
    readonly property color good: look.good
    readonly property string font: look.font
    readonly property string iconFont: segoe.status === FontLoader.Ready ? segoe.name : ""

    function time(ms: real): int {
        return look.time(ms);
    }

    FontLoader {
        id: segoe

        source: Quickshell.env("MUDA_ICON_FONT") ? `file://${Quickshell.env("MUDA_ICON_FONT")}` : ""
    }
}
