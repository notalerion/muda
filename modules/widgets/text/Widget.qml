// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../kit"

Item {
    id: root

    property var w

    Num {
        anchors.fill: parent
        visible: text !== ""
        text: String(root.w.settings.words ?? "")
        px: root.w.settings.px
        color: root.w.settings.accent ? root.w.look.accent : root.w.look.fg
        fontSizeMode: Text.Fit
        minimumPixelSize: 10
        wrapMode: Text.Wrap
        verticalAlignment: Text.AlignVCenter
        horizontalAlignment: ({ left: Text.AlignLeft, right: Text.AlignRight })[root.w.settings.side] ?? Text.AlignHCenter
    }

    Empty {
        visible: String(root.w.settings.words ?? "") === ""
        icon: "title"
        text: root.w.tr("Write your words in its settings")
    }
}
