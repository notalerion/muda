// SPDX-License-Identifier: GPL-3.0-or-later
// From: Face.qml of services and of store. The colours and letters that the parts of this style read
import QtQuick

FocusScope {
    required property var model
    required property var look

    readonly property bool dark: look.dark
    readonly property color base: look.base
    readonly property color card: look.content
    readonly property color hover: look.hover
    readonly property color line: look.line
    readonly property color text: look.text
    readonly property color soft: dark ? "#bdbdbd" : "#3a3a3a"
    readonly property color dim: look.dim
    readonly property color dotOff: look.dotOff
    readonly property color red: look.bad
    readonly property color point: look.mark
    readonly property color quiet: look.quiet
    readonly property string font: look.font
    readonly property string monoFont: look.monoFont
    readonly property string dotFont: look.dotFont

    function time(ms: real): int {
        return look.time(ms);
    }
}
