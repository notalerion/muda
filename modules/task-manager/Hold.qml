// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at ScriptModel (rebuilds the rows each second) and Flickable.pressed (not under a MouseArea)
// Over a list: while a button is held on it and a moment after, its rows stay where they are
import QtQuick

Item {
    id: root

    property var monitor: null

    anchors.fill: parent
    z: 1
    Component.onDestruction: root.monitor?.hold(false)

    PointHandler {
        acceptedButtons: Qt.AllButtons
        onActiveChanged: root.monitor?.hold(active)
    }
}
