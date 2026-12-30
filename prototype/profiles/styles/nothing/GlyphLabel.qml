// SPDX-License-Identifier: GPL-3.0-or-later
// Tracked uppercase monospace label adapted from glyph-rice Lb.qml (GPL-3.0).
pragma ComponentBehavior: Bound

import QtQuick

Text {
    id: root

    property real px: 12

    Component.onCompleted: GlyphFontStore.retain()
    Component.onDestruction: GlyphFontStore.release()

    textFormat: Text.PlainText
    color: "#8c8c8c"

    font {
        family: GlyphFontStore.mono
        pixelSize: Math.max(10, Math.round(root.px)) // smaller cannot be read
        letterSpacing: root.px * 0.14
        capitalization: Font.AllUppercase
    }
}
