// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/components/Lb.qml
// w: the context of the widget. Never under 10 px on the screen, however small the widget is
import QtQuick
import QtQuick.Window

Text {
    required property var w
    property real px: 12
    readonly property real zoom: w.pixelScale / Screen.devicePixelRatio

    textFormat: Text.PlainText
    font { family: Face.mono; pixelSize: Math.max(px, Math.min(1.6 * px, 10 / zoom)); letterSpacing: px * 0.14; capitalization: Font.AllUppercase }
    color: Face.grey
}
