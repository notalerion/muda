// SPDX-License-Identifier: GPL-3.0-or-later
// Tooltip after a short rest
import QtQuick
import QtQuick.Controls.Basic

ToolTip {
    id: root

    property var ui: null
    property bool shown: false
    property bool side: false

    visible: shown && text !== ""
    delay: 600
    x: side ? parent.width + 8 : (parent.width - width) / 2
    y: side ? (parent.height - height) / 2 : -height - 6
    padding: 8

    contentItem: Words {
        ui: root.ui
        text: root.text
    }
    background: Rectangle {
        radius: 4
        color: root.ui.menu
        border.color: root.ui.stroke
    }
}
