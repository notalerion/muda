// SPDX-License-Identifier: GPL-3.0-or-later
// An icon of Caelestia: Material Symbols, the font its shell needs too
import QtQuick

Text {
    property int size: 20
    property real fill: 0

    textFormat: Text.PlainText
    renderType: Text.NativeRendering    // the other one leaves holes in filled icons
    font.family: "Material Symbols Rounded"
    font.pixelSize: size
    font.variableAxes: ({ FILL: fill, opsz: Math.max(20, Math.min(48, size)), wght: 450 })
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    Accessible.ignored: true
}
