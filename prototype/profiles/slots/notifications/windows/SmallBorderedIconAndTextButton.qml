// Adapted from end-4/dots-hyprland (waffle/notificationCenter/SmallBorderedIconAndTextButton.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"

AcrylicButton {
    id: root

    property bool iconVisible: true
    property string iconName: ""
    property bool iconFilled: true
    property color colBorder: Looks.colors.bg2Border
    property color colBorderToggled: Looks.colors.accent

    colBackground: Looks.colors.bg2
    colBackgroundHover: Looks.colors.bg2Hover
    colBackgroundActive: Looks.colors.bg2Active
    border.color: root.checked ? root.colBorderToggled : root.colBorder

    leftPadding: 12
    rightPadding: 12
    implicitWidth: focusButtonContent.implicitWidth + leftPadding + rightPadding
    implicitHeight: 26

    contentItem: Row {
        id: focusButtonContent

        spacing: 6

        FluentIcon {
            visible: root.iconVisible && root.iconName !== ""
            icon: root.iconName
            genuine: true
            filled: root.iconFilled
            implicitSize: 12
            anchors.verticalCenter: parent.verticalCenter
        }

        WText {
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            font.pixelSize: Looks.font.pixelSize.large
        }
    }
}
