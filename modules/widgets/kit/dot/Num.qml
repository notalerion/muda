// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/components/Num.qml
import QtQuick

Text {
    readonly property real lead: -0.175 * font.pixelSize

    textFormat: Text.PlainText
    renderType: font.pixelSize >= 100 ? Text.CurveRendering : Text.QtRendering
    font { family: Face.dot; pixelSize: 44; weight: Font.Black; variableAxes: ({ "ROND": 100, "wght": 900 }) }
    topPadding: lead
    bottomPadding: lead
    color: Face.fg
}
