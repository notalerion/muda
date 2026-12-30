// SPDX-License-Identifier: GPL-3.0-or-later
// What an empty page says
import QtQuick
import "kit" as Kit

Column {
    id: root

    property var ui: null
    property string glyph: ""
    property string text: ""
    property string more: ""

    width: Math.min(420, parent.width - 48)
    spacing: 10

    Glyph {
        anchors.horizontalCenter: parent.horizontalCenter
        ui: root.ui
        size: 40
        name: root.glyph
        color: root.ui.off
    }

    Kit.Words {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        ui: root.ui
        size: 16
        strong: true
        text: root.text
    }

    Kit.Words {
        visible: text !== ""
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        ui: root.ui
        size: 14
        color: root.ui.dim
        text: root.more
    }
}
