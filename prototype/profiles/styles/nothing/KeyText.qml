// SPDX-License-Identifier: GPL-3.0-or-later
// Text of the panels a key opens: the label of this style, or plain in Caelestia's font
import QtQuick

GlyphLabel {
    id: root

    required property var tokens

    color: root.tokens?.plain ? root.tokens.fg : "#f2f2f2"
    font.family: root.tokens?.plain ? root.tokens.fontFamily : GlyphFontStore.mono
    font.pixelSize: root.tokens?.plain ? root.px + 2 : root.px
    font.letterSpacing: root.tokens?.plain ? 0 : root.px * 0.14
    font.capitalization: root.tokens?.plain ? Font.MixedCase : Font.AllUppercase
}
