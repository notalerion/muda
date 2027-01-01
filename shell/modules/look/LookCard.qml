// SPDX-License-Identifier: GPL-3.0-or-later
// From: ScreenCheck.qml in shell/profiles/services
import QtQuick

Rectangle {
    id: root

    property alias title: title.text
    property alias about: about.text
    property alias spacing: column.spacing
    property int pad: 24
    property int padTop: 22
    default property alias content: column.data

    implicitHeight: column.height + 2 * root.padTop
    radius: Look.windows ? 8 : 24
    color: Look.bg
    border.width: 1
    border.color: Look.fieldLine

    Column {
        id: column

        x: root.pad
        y: root.padTop
        width: parent.width - 2 * root.pad
        spacing: 6

        LookText {
            id: title

            width: parent.width
            font.family: Look.titleFont
            font.pixelSize: Look.nothing ? 26 : 20
            font.weight: Look.nothing ? Font.Black : Font.DemiBold
            textFormat: Text.PlainText
            maximumLineCount: 3
            elide: Text.ElideRight
        }
        LookText {
            id: about

            visible: text !== ""
            width: parent.width
            soft: true
        }
    }
}
