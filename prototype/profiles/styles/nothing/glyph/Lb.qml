// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/components/Lb.qml
// A label: small capitals. Never under 10 px on the screen
import QtQuick

Text {
    textFormat: Text.PlainText
    property real px: 12
    font { family: Theme.mono; pixelSize: Math.max(px, 10 / Theme.s); letterSpacing: px * 0.14; capitalization: Font.AllUppercase }
    color: Theme.grey
}
