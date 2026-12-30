// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/components/Icon.qml
// A sign, by its code in Material Design Icons (Nerd Fonts, U+F0001 to F1AF0)
import QtQuick

Text {
    readonly property real lead: -0.16 * font.pixelSize
    font { family: Theme.nf; pixelSize: 19 }
    textFormat: Text.PlainText
    topPadding: lead
    bottomPadding: lead
    color: Theme.fg
}
