// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

MenuItem {
    id: root

    property color colBackground: ColorUtils.transparentize(Looks.colors.bg1)
    // Sizes and colours of WinUI's MenuFlyoutItem (microsoft/microsoft-ui-xaml, MIT)
    property color colBackgroundHover: Looks.dark ? "#0FFFFFFF" : "#09000000"
    property color colBackgroundActive: Looks.dark ? "#0AFFFFFF" : "#06000000"
    property color colBackgroundToggled: root.colBackgroundHover
    property color colBackgroundToggledHover: root.colBackgroundActive
    property color colBackgroundToggledActive: root.colBackgroundHover
    property color colForeground: Looks.colors.fg
    property color colForegroundToggled: Looks.colors.fg
    property color colForegroundDisabled: Looks.dark ? "#5DFFFFFF" : "#5C000000"

    property color color: {
        if (!root.enabled)
            return root.colBackground;
        if (root.checked) {
            if (root.down)
                return root.colBackgroundToggledActive;
            if (root.hovered)
                return root.colBackgroundToggledHover;
            return root.colBackgroundToggled;
        }
        if (root.down)
            return root.colBackgroundActive;
        if (root.hovered)
            return root.colBackgroundHover;
        return root.colBackground;
    }
    property color fgColor: {
        if (root.checked)
            return root.colForegroundToggled;
        if (root.enabled)
            return root.colForeground;
        return root.colForegroundDisabled;
    }

    // Keeps the texts in line when only some items have an icon
    // qmllint disable missing-property
    property bool forceShowIcon: Boolean(root.menu?.hasIcons)
    // qmllint enable missing-property
    property alias monochromeIcon: itemIcon.monochrome
    property alias genuineIcon: itemIcon.genuine

    topInset: 2
    bottomInset: 2
    leftInset: 4
    rightInset: 4
    leftPadding: root.leftInset + 11
    rightPadding: root.rightInset + 11
    topPadding: root.topInset
    bottomPadding: root.bottomInset

    width: ListView.view?.width ?? implicitWidth
    height: visible ? implicitHeight : 0

    background: Rectangle {
        id: backgroundRect

        radius: Looks.radius.medium
        color: root.color
        Behavior on color {
            ColorAnimation {
                duration: 80
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Looks.transition.easing.bezierCurve.easeIn
            }
        }
    }

    implicitHeight: Math.max(28, contentItem.implicitHeight) + topInset + bottomInset
    implicitWidth: contentItem.implicitWidth + leftPadding + rightPadding

    contentItem: Item {
        implicitWidth: contentLayout.implicitWidth
        implicitHeight: contentLayout.implicitHeight

        RowLayout {
            id: contentLayout

            anchors.fill: parent
            spacing: 12

            FluentIcon {
                id: itemIcon

                monochrome: true
                implicitSize: 16
                Layout.fillWidth: false
                Layout.alignment: Qt.AlignVCenter
                color: root.fgColor
                visible: root.forceShowIcon || root.icon.name !== ""
                icon: root.icon.name
            }

            WText {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter | Qt.AlignLeft
                text: root.text
                horizontalAlignment: Text.AlignLeft
                font.pixelSize: Looks.font.pixelSize.large
                color: root.fgColor
            }
        }

        WFadeLoader {
            anchors {
                verticalCenter: parent.verticalCenter
                left: parent.left
                leftMargin: root.leftInset - root.leftPadding
            }
            shown: root.checked
            sourceComponent: Rectangle {
                implicitWidth: 3
                implicitHeight: 3
                radius: width / 2
                color: Looks.colors.accent
                property bool forceZeroHeight: true
                height: forceZeroHeight ? 0 : Math.max(root.down ? 10 : 16, backgroundRect.height - 36)
                Component.onCompleted: forceZeroHeight = false

                Behavior on height {
                    NumberAnimation {
                        duration: 200
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Looks.transition.easing.bezierCurve.easeIn
                    }
                }
            }
        }
    }
}
