// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at the clock of pages/TimePage.qml and at UpdatePage.qml, both of this style
import QtQuick
import "pages"

Column {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})

    Text {
        width: parent.width
        text: String(root.control?.text ?? "")
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: root.kit?.fg ?? "#f2f2f2"
        font {
            family: root.kit?.dotFont ?? "Doto"
            pixelSize: 88
            weight: Font.Black
            variableAxes: ({ "ROND": 100, "wght": 900 })
        }
    }
    Words {
        kit: root.kit
        text: String(root.control?.subtext ?? "")
    }
}
