// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

Text {
    property bool soft: false

    color: soft ? Look.subfg : Look.fg
    font.family: Look.font
    font.pixelSize: Look.text
    textFormat: Text.PlainText
    wrapMode: Text.Wrap
}
