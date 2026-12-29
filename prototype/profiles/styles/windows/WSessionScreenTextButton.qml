// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick

WTextButton {
    id: root

    implicitWidth: 135
    implicitHeight: 40
    horizontalPadding: 5

    property bool keyboardDown: false
    // For a screen that moves the ring itself
    property bool focusRingShown: root.focus
    property alias focusRingRadius: focusRing.radius
    fgColor: (root.pressed || root.keyboardDown) ? Looks.darkColors.fg1 : Looks.darkColors.fg

    onActiveFocusChanged: {
        if (!root.activeFocus)
            root.keyboardDown = false;
    }
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (!event.isAutoRepeat)
                root.keyboardDown = true;
            event.accepted = true;
        }
    }
    Keys.onReleased: event => {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            // A release without its press belongs to whoever had the focus before
            if (root.keyboardDown && !event.isAutoRepeat) {
                root.keyboardDown = false;
                root.clicked();
            }
            event.accepted = true;
        }
    }

    contentItem: Item {
        implicitWidth: buttonText.implicitWidth
        implicitHeight: buttonText.implicitHeight

        WText {
            id: buttonText

            anchors.fill: parent
            color: root.fgColor
            text: root.text
            font.pixelSize: Looks.font.pixelSize.large
        }
    }

    Rectangle {
        id: focusRing

        visible: root.focusRingShown
        anchors {
            fill: parent
            margins: -4
        }
        color: "transparent"
        border.width: 2
        border.color: "#FFFFFF"
        radius: Looks.radius.medium + 4
    }
}
