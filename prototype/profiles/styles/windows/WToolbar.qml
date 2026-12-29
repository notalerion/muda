// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/looks/WToolbar.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property real padding: 9
    property alias colBackground: background.color
    property alias spacing: toolbarLayout.spacing
    property alias radius: background.radius
    default property alias toolbarData: toolbarLayout.data

    implicitWidth: background.implicitWidth
    implicitHeight: background.implicitHeight

    Rectangle {
        id: background

        anchors.fill: parent
        implicitHeight: 50
        implicitWidth: toolbarLayout.implicitWidth + root.padding * 2
        radius: Looks.radius.large
        color: Looks.colors.bg0Base
        border {
            width: 1
            color: Looks.colors.bg1Border
        }

        RowLayout {
            id: toolbarLayout

            spacing: 4
            anchors {
                fill: parent
                margins: root.padding
            }
        }
    }
}
