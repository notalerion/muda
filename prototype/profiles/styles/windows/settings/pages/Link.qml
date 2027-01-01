// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import qs.pieces

Label {
    id: root

    signal clicked

    color: root.page.kit.accent
    opacity: area.containsMouse ? 0.8 : 1

    TapArea {
        id: area

        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
