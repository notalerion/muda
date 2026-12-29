// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

Text {
    property var ui: null
    property int size: 13
    property bool mono: false

    textFormat: Text.PlainText
    color: ui?.text ?? "white"
    elide: Text.ElideRight
    font.family: mono ? ui?.monoFont ?? "Space Mono" : ui?.font ?? "Space Grotesk"
    font.pixelSize: size
    font.weight: mono ? Font.Normal : Font.Medium
}
