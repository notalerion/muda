// SPDX-License-Identifier: GPL-3.0-or-later
// Text of the panels a key opens: the label of this style, or plain in Caelestia's font
import QtQuick
import "glyph"

GlyphLabel {
    id: root

    color: Theme.fg
    font.family: Theme.words
    font.pixelSize: Theme.plain ? root.px + 2 : root.px
    font.letterSpacing: Theme.plain ? 0 : root.px * 0.14
    font.capitalization: Theme.plain ? Font.MixedCase : Font.AllUppercase
}
