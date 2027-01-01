// SPDX-License-Identifier: GPL-3.0-or-later
// From: https://github.com/end-4/dots-hyprland, onScreenKeyboard/OskKey.qml (GPL-3.0)
import QtQuick
import qs.components
import qs.modules.look

Rectangle {
    id: root

    property string text: ""
    property string icon: ""
    property bool lit: false
    property bool held: false
    property bool still: false

    readonly property bool special: root.icon !== "" || root.text.length > 2
    readonly property color ink: root.lit ? Look.buttonFg : Look.fg

    signal pressed()
    signal released()

    radius: Math.min(Look.small, height / 2)
    color: root.lit ? Look.button : finger.pressed && !root.still ? Look.cardHover : Look.card
    border.width: 1
    border.color: root.held ? Look.fg : Look.line

    Accessible.role: Accessible.Button
    Accessible.name: root.text || root.icon

    TapHandler {
        id: finger

        gesturePolicy: TapHandler.WithinBounds
        onPressedChanged: {
            if (finger.pressed)
                root.pressed();
            else
                root.released();
        }
    }

    Text {
        anchors.centerIn: parent
        visible: root.icon === ""
        text: root.text
        textFormat: Text.PlainText
        color: root.ink
        font.family: Look.font
        font.pixelSize: root.height * (root.special ? 0.28 : 0.42)
    }

    MaterialIcon {
        anchors.centerIn: parent
        visible: root.icon !== ""
        text: root.icon
        color: root.ink
    }
}
