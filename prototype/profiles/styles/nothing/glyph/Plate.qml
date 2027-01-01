// SPDX-License-Identifier: GPL-3.0-or-later
// From: the same four panels as ViewPanel.qml. The ground of a panel; a click on it stays there
import QtQuick

Rectangle {
    property string place: "panels"

    radius: Theme.corner(44)
    color: Theme.surf(place)
    border { width: 1; color: Theme.rim(place) }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
    }
}
