// SPDX-License-Identifier: GPL-3.0-or-later
// From: Face.qml of services and of store. What stands where a list would be
import QtQuick
import "parts" as Parts

Column {
    id: root

    property var ui: null
    property string mark: "0"
    property string says: ""

    width: Math.min(360, (parent?.width ?? 0) - 48)
    spacing: 16

    Parts.Digits {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        ui: root.ui
        color: root.ui.dim
        text: root.mark
    }

    Parts.Words {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        ui: root.ui
        color: root.ui.dim
        text: root.says
    }
}
