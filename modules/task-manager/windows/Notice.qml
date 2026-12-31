// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

Rectangle {
    id: root

    property var ui: null
    readonly property string message: ui?.monitor.error ?? ""

    visible: message !== ""
    width: Math.min(words.implicitWidth + 32, parent.width - 32)
    height: 40
    radius: 4
    color: ui.menu
    border.color: ui.stroke
    Words {
        id: words

        anchors.fill: parent
        anchors.margins: 12
        verticalAlignment: Text.AlignVCenter
        ui: root.ui
        text: root.message
    }
}
