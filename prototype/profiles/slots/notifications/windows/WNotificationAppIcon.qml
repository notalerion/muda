// Adapted from end-4/dots-hyprland (waffle/notificationCenter/WNotificationAppIcon.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"

Item {
    id: root

    property string icon: ""
    property real implicitSize: 16
    property var services: Looks.services

    implicitWidth: root.implicitSize
    implicitHeight: root.implicitSize

    Loader {
        anchors.fill: parent
        sourceComponent: root.icon !== "" ? appIconComp : fallbackIconComp
    }

    Component {
        id: appIconComp

        WAppIcon {
            iconName: root.icon
            implicitSize: root.implicitSize
            services: root.services
            tryCustomIcon: false
        }
    }

    Component {
        id: fallbackIconComp

        FluentIcon {
            icon: "apps"
            implicitSize: Math.round(root.implicitSize)
            color: Looks.colors.fg
        }
    }
}
