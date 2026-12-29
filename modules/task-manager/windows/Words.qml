// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

Text {
    property var ui: null
    property int size: 12
    property bool strong: false

    textFormat: Text.PlainText
    renderType: Text.NativeRendering
    color: ui?.text ?? "white"
    elide: Text.ElideRight
    font.family: ui?.font ?? "Noto Sans"
    font.pixelSize: size
    font.weight: strong ? Font.DemiBold : Font.Normal
}
