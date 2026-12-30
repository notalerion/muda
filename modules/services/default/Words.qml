// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

Text {
    property var look: null
    property bool strong: false

    textFormat: Text.PlainText
    renderType: Text.NativeRendering
    color: look?.text ?? "white"
    elide: Text.ElideRight
    font.family: look?.font ?? "Noto Sans"
    font.pixelSize: 14
    font.weight: strong ? Font.Medium : Font.Normal
}
