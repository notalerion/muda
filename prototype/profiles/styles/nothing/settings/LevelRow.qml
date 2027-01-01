// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "pages"

Column {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})

    spacing: 8
    bottomPadding: 16

    Text {
        text: String(root.control?.headline ?? "")
        color: root.kit.fg
        font {
            family: root.kit.dotFont
            pixelSize: 48
            weight: Font.Black
            variableAxes: ({ "ROND": 100, "wght": 900 })
        }
    }
    Dots {
        visible: root.control?.bar ?? true
        width: parent.width
        kit: root.kit
        level: Number(root.control?.level ?? 0)
        bad: Boolean(root.control?.bad)
    }
    Words {
        kit: root.kit
        text: [root.control?.detail, root.control?.subtext].filter(Boolean).join("\n")
    }
}
