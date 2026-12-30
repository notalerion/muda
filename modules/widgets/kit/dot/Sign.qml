// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/components/Icon.qml
import QtQuick

Text {
    readonly property real lead: -0.16 * font.pixelSize

    font { family: Face.signs; pixelSize: 19 }
    textFormat: Text.PlainText
    topPadding: lead
    bottomPadding: lead
    color: Face.fg
}
