// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

Text {
    property bool soft: false

    textFormat: Text.PlainText
    elide: Text.ElideRight
    color: soft ? Style.dim : Style.text
    font.family: Style.font
    font.pixelSize: Style.shape.text
}
