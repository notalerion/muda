// SPDX-License-Identifier: GPL-3.0-or-later
// From: pages/UpdatePage.qml of this style, its head
pragma ComponentBehavior: Bound

import QtQuick
import "pages"

Column {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})
    readonly property bool bad: Boolean(root.control?.bad)

    spacing: 10

    Text {
        width: parent.width
        text: String(root.control?.mark ?? "")
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: root.bad ? root.kit.danger : root.kit.fg
        font {
            family: root.kit.dotFont
            pixelSize: 64
            weight: Font.Black
            variableAxes: ({ "ROND": 100, "wght": 900 })
        }
    }

    Text {
        width: parent.width
        text: String(root.control?.text ?? "")
        textFormat: Text.PlainText
        color: root.kit.fg
        font.family: root.kit.fontFamily
        font.pixelSize: root.kit.text(18)
        font.weight: Font.Medium
        wrapMode: Text.Wrap
    }

    Text {
        width: parent.width
        visible: text !== ""
        text: String(root.control?.subtext ?? "")
        textFormat: Text.PlainText
        color: root.kit.subfg
        font.family: root.kit.monoFont
        font.pixelSize: root.kit.text(12)
        wrapMode: Text.Wrap
    }

    Dots {
        visible: (root.control?.level ?? -1) >= 0
        width: parent.width
        kit: root.kit
        level: Math.max(0, Number(root.control?.level ?? 0))
        bad: false
    }

    Flow {
        width: parent.width
        spacing: 8

        Repeater {
            model: root.control?.actions ?? []

            Pill {
                required property var modelData

                kit: root.kit
                text: modelData.text
                enabled: !modelData.off
                onClicked: modelData.run()
            }
        }
    }
}
