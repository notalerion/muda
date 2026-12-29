// SPDX-License-Identifier: GPL-3.0-or-later
// Circular app icon badge.
pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: root

    property var services: null
    property string iconName: ""
    property color plateColor: "#1a1a1a"
    property color borderColor: "#2a2a2a"
    property int badgeSize: 28
    property bool active: true

    implicitWidth: root.badgeSize
    implicitHeight: root.badgeSize
    width: root.badgeSize
    height: root.badgeSize

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: root.plateColor
        border {
            width: 1
            color: root.borderColor
        }

        GlyphAppImage {
            anchors.centerIn: parent
            width: Math.max(12, Math.round(root.badgeSize * 0.58))
            height: width
            services: root.services
            names: [root.iconName]
            active: root.active
        }
    }
}
