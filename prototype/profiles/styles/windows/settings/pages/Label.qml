// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../.." as Style

Text {
    property var page: null
    property bool soft: false

    color: soft ? page.kit.subfg : page.kit.fg
    font.family: page.kit.fontFamily
    font.pixelSize: Style.Looks.text(14)
    // Names come from devices, networks and files: never markup
    textFormat: Text.PlainText
    elide: Text.ElideRight
}
