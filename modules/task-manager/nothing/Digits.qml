// SPDX-License-Identifier: GPL-3.0-or-later
// Dot-matrix numbers
import QtQuick

Text {
    property var ui: null
    property int size: 40

    textFormat: Text.PlainText
    color: ui?.text ?? "white"
    topPadding: -0.175 * size
    bottomPadding: -0.175 * size
    font.family: ui?.dotFont ?? "Doto"
    font.pixelSize: size
    font.weight: Font.Black
    font.variableAxes: ({ ROND: 100, wght: 900 })
}
