// SPDX-License-Identifier: GPL-3.0-or-later
// A menu at a place of the bar, in the letters of this style
import QtQuick
import qs.pieces

BarMenu {
    id: root

    readonly property GlyphLabel label: GlyphLabel {
        px: 12
    }

    letters: root.label.font
}
