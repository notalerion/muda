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
    readonly property color strokeStrong: look.shade("dim", "#9a9a9a", "#868686")
    readonly property color bad: look.bad
    readonly property color badBack: look.ownGround ? Qt.tint(look.card, Qt.alpha(look.bad, 0.08)) : dark ? "#442726" : "#fde7e9"
    readonly property color warn: dark ? "#fce100" : "#9d5d00"
    readonly property color warnBack: look.ownGround ? Qt.tint(look.card, Qt.alpha(warn, 0.08)) : dark ? "#433519" : "#fff4ce"
    readonly property color good: look.good
    readonly property color line: Qt.alpha(look.text, 0.1)
    readonly property color selection: Qt.tint(look.content, Qt.alpha(look.accentColor, 0.14))
    readonly property color control: look.control
    readonly property color controlHover: Qt.tint(look.control, Qt.alpha(look.text, 0.03))
    readonly property color controlStroke: look.cardLine
    readonly property var heat: (dark ? [0.16, 0.34, 0.5, 0.66, 0.82] : [0.09, 0.22, 0.36, 0.5, 0.66]).map(part => {
        const hot = look.shade("accent", "#0078d4", "#4a5fc0"), ground = look.sheet;
        const between = channel => ground[channel] + (hot[channel] - ground[channel]) * part;
        return look.underText(Qt.rgba(between("r"), between("g"), between("b"), 1), ground);
    })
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
