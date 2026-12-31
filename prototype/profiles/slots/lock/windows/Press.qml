// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/styles/windows/WSessionScreenTextButton.qml (end-4/dots-hyprland), without Quickshell
import QtQuick
import QtQuick.Templates as T

T.Button {
    id: root

    property string sign: ""
    property int signSize: 20
    property string hint: root.text
    property color ground: "transparent"
    property color groundHover: "#22FFFFFF"
    property color groundHeld: "#14FFFFFF"
    readonly property color ink: !root.enabled ? "#66FFFFFF" : root.down ? "#D1D1D1" : "#FFFFFF"

    focusPolicy: Qt.TabFocus
    hoverEnabled: true
    implicitWidth: Math.max(40, implicitContentWidth + leftPadding + rightPadding)
    implicitHeight: 40
    font.pixelSize: 14
    Accessible.name: root.hint

    Keys.onPressed: event => {
        if (event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter)
            return;
        event.accepted = true;
        if (!event.isAutoRepeat)
            root.clicked();
    }

    background: Rectangle {
        radius: 4
        color: root.down ? root.groundHeld : root.hovered ? root.groundHover : root.ground

        Behavior on color {
            ColorAnimation {
                duration: 80
            }
        }

        Rectangle {
            visible: root.activeFocus
            anchors.fill: parent
            anchors.margins: -3
            radius: 7
            color: "transparent"
            border.width: 2
            border.color: "#FFFFFF"
        }
    }

    contentItem: Item {
        implicitWidth: label.visible ? label.implicitWidth : root.signSize
        implicitHeight: root.signSize

        Icon {
            anchors.centerIn: parent
            visible: root.sign !== ""
            sign: root.sign
            size: root.signSize
            ink: root.ink
        }
        Text {
            id: label

            anchors.centerIn: parent
            visible: root.sign === "" && text !== ""
            text: root.text
            textFormat: Text.PlainText
            renderType: Text.NativeRendering
            color: root.ink
            font: root.font
        }
    }
}
