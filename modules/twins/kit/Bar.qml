// SPDX-License-Identifier: GPL-3.0-or-later
// Scroll bar of Windows 11: a thin line that grows under the pointer
import QtQuick
import QtQuick.Controls.Basic

ScrollBar {
    id: root

    property var ui: null

    padding: 3
    minimumSize: 0.08
    contentItem: Rectangle {
        implicitWidth: root.hovered || root.pressed ? 6 : 2
        radius: 3
        color: root.ui.off
        opacity: root.size < 1 ? 1 : 0

        Behavior on implicitWidth {
            NumberAnimation {
                duration: root.ui.time(100)
            }
        }
    }
}
