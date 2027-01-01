// SPDX-License-Identifier: GPL-3.0-or-later
// From: StateHead.qml, its button; the order is that of a dialog of Windows 11
import QtQuick
import "pages"

Row {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})

    spacing: 8

    PushButton {
        page: root
        primary: true
        enabled: root.control?.ready ?? false
        text: String(root.control?.accept ?? "")
        onClicked: root.control.accepted()
    }

    PushButton {
        page: root
        text: String(root.control?.cancel ?? "")
        onClicked: root.control.nState.closeSubPage()
    }
}
