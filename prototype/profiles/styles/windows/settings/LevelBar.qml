// SPDX-License-Identifier: GPL-3.0-or-later
// From: pages/ControllerPage.qml, the gauge of the triggers
import QtQuick

Item {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})
    property real thick: 8

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: root.thick
        radius: height / 2
        color: root.kit.trackBg

        Rectangle {
            width: Math.round(parent.width * Math.max(0, Math.min(1, Number(root.control?.level ?? 0))))
            height: parent.height
            radius: parent.radius
            color: root.control?.bad ? root.kit.closeHover : root.kit.accent
        }
    }
}
