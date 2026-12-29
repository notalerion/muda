// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick

Item {
    id: root

    required property string text
    property bool shown: false
    property real horizontalPadding: 10
    property real verticalPadding: 5
    property alias font: tooltipTextObject.font
    property bool isVisible: backgroundRectangle.implicitHeight > 0

    implicitWidth: tooltipTextObject.implicitWidth + 2 * root.horizontalPadding
    implicitHeight: tooltipTextObject.implicitHeight + 2 * root.verticalPadding

    Rectangle {
        id: backgroundRectangle

        anchors {
            bottom: root.bottom
            horizontalCenter: root.horizontalCenter
        }
        color: Looks.colors.bg1Base
        border.width: 1
        border.color: Looks.colors.bg2Border
        radius: Looks.radius.medium
        opacity: root.shown ? 1 : 0
        implicitWidth: root.shown ? (tooltipTextObject.implicitWidth + 2 * root.horizontalPadding) : 0
        implicitHeight: root.shown ? (tooltipTextObject.implicitHeight + 2 * root.verticalPadding) : 0
        clip: true

        Behavior on opacity {
            NumberAnimation {
                duration: 120
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Looks.transition.easing.bezierCurve.easeIn
            }
        }

        WText {
            id: tooltipTextObject

            anchors.centerIn: parent
            text: root.text
            font.pixelSize: Looks.font.pixelSize.normal
            font.hintingPreference: Font.PreferNoHinting
            color: Looks.colors.fg
            wrapMode: Text.Wrap
        }
    }
}
