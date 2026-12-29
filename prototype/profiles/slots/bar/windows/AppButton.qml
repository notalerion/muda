// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/AppButton.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import "../../../styles/windows"

BarButton {
    id: root

    required property string iconName
    property bool multiple: false
    property bool separateLightDark: false
    // The picture in shades of this colour; transparent: as it is
    property color shade: "transparent"
    property alias tryCustomIcon: iconWidget.tryCustomIcon
    property real pressedScale: 5 / 6
    property bool springBack: false
    // From the options, not from its own height, which follows the icon
    readonly property int barHeight: ({ small: 36, large: 60 })[root.options?.get("height")] ?? 48
    property int iconSize: Math.min(root.barHeight - 12, root.options?.get("iconSize") ?? 24)
    // Place on the bar: the button and the room around its icon
    readonly property int slotWidth: Math.max(40, root.barHeight - 4, root.iconSize + 16)
    // Beside the icon, when the buttons are not combined
    property string label: ""
    property int labelWidth: 108

    // A new window: up and back. Minimized: down and back
    function hop(by: real): void {
        hopAnim.stop();
        hopTo.to = by;
        hopAnim.start();
    }

    stacked: root.multiple
    leftInset: 2
    rightInset: 2
    implicitWidth: root.label !== "" ? 32 + root.labelWidth + 20 : root.slotWidth

    onDownChanged: {
        const spring = root.springBack && !root.down;
        scaleAnim.duration = root.down ? 150 : (spring ? 350 : 200);
        scaleAnim.easing.type = spring ? Easing.OutBack : Easing.BezierSpline;
        scaleAnim.easing.overshoot = 2.5;
        scaleAnim.easing.bezierCurve = root.down
            ? Looks.transition.easing.bezierCurve.easeIn
            : Looks.transition.easing.bezierCurve.easeOut;
        iconWidget.scale = root.down ? root.pressedScale : 1;
    }

    contentItem: Item {
        id: buttonContent

        anchors.centerIn: parent
        implicitHeight: iconWidget.implicitHeight
        implicitWidth: iconWidget.implicitWidth + (root.label !== "" ? 8 + root.labelWidth : 0)

        SequentialAnimation {
            id: hopAnim

            NumberAnimation {
                id: hopTo

                target: lift
                property: "y"
                duration: 130
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: lift
                property: "y"
                to: 0
                duration: 320
                easing.type: Easing.OutBack
                easing.overshoot: 2.5
            }
        }

        WText {
            visible: root.label !== ""
            x: root.iconSize + 8
            width: root.labelWidth
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            elide: Text.ElideRight
            color: root.fg
        }

        WAppIcon {
            id: iconWidget

            // The button gives its content more room than the icon needs
            x: root.label !== "" ? 0 : Math.round((parent.width - width) / 2)
            anchors.verticalCenter: parent.verticalCenter
            iconName: root.iconName
            implicitSize: root.iconSize
            dark: root.dark
            color: root.fg
            layer.enabled: root.shade.a > 0
            layer.smooth: true
            layer.effect: MultiEffect {
                autoPaddingEnabled: false
                brightness: 0.45 // its darkest blue would come out nearly black
                colorization: 1
                colorizationColor: root.shade
            }
            transform: Translate {
                id: lift
            }

            Behavior on scale {
                NumberAnimation {
                    id: scaleAnim

                    easing.type: Easing.BezierSpline
                }
            }

            separateLightDark: root.separateLightDark
        }
    }
}
