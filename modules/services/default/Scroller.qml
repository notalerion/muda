// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls.Basic

ScrollBar {
    id: root

    property var look: null

    padding: 2
    minimumSize: 0.06
    contentItem: Rectangle {
        implicitWidth: 6
        radius: 3
        color: root.look.dim
        opacity: root.size >= 1 ? 0 : root.pressed ? 0.8 : root.hovered || root.active ? 0.5 : 0.25

        Behavior on opacity {
            NumberAnimation {
                duration: root.look.time(200)
            }
        }
    }
}
