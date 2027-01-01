// SPDX-License-Identifier: GPL-3.0-or-later
// From: slots/quickSettings/nothing/QuickPanel.qml
import QtQuick

Rectangle {
    id: root

    property string icon
    property string place: "panels"

    signal tapped

    width: 44
    height: 44
    radius: 22
    color: Theme.tile(root.place)

    Icon {
        anchors.centerIn: parent
        text: root.icon
    }

    Tap {
        onTapped: root.tapped()
    }
}
