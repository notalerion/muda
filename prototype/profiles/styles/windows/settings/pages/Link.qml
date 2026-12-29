// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

Label {
    id: root

    signal clicked

    color: root.page?.kit?.accent ?? "#4cc2ff"
    opacity: area.containsMouse ? 0.8 : 1

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
