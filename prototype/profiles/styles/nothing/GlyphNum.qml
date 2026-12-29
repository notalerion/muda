// SPDX-License-Identifier: GPL-3.0-or-later
// Dot-matrix display typography adapted from glyph-rice Num.qml (GPL-3.0).
pragma ComponentBehavior: Bound

import QtQuick

Text {
    id: root

    property int px: 44
    readonly property real lead: -0.175 * root.px

    Component.onCompleted: GlyphFontStore.retain()
    Component.onDestruction: GlyphFontStore.release()

    textFormat: Text.PlainText
    color: "#f2f2f2"
    topPadding: root.lead
    bottomPadding: root.lead

    font {
        family: GlyphFontStore.dot
        pixelSize: Math.max(12, root.px)
        weight: Font.Black
        variableAxes: ({ "ROND": 100, "wght": 900 })
    }
}
