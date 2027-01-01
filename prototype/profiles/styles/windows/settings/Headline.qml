// SPDX-License-Identifier: GPL-3.0-or-later
// From: pages/ClockHeader.qml, its left side
import QtQuick
import "pages"

Column {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})

    bottomPadding: 12

    Label {
        page: root
        width: parent.width
        text: String(root.control?.text ?? "")
        font.pixelSize: 40
        font.weight: Font.DemiBold
    }
    Label {
        page: root
        width: parent.width
        visible: text !== ""
        text: String(root.control?.subtext ?? "")
    }
}
