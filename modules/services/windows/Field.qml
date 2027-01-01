// SPDX-License-Identifier: GPL-3.0-or-later
// Search field: Escape empties it, then lets go. Without clearText there is no cross
import QtQuick
import "../kit" as Kit

Kit.TextBox {
    id: root

    property string icon: ""
    property string clearText: ""

    leftPad: icon ? 38 : 10
    rightPad: clear.visible ? 34 : 10
    radius: 4
    color: input.activeFocus ? ui.look.shade("content", "#1f1f1f", "#ffffff") : ui.look.shade("control", "#0fffffff", "#b3ffffff")
    border.color: ui.controlStroke

    Rectangle {
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width - 4
        height: root.input.activeFocus ? 2 : 1
        color: root.input.activeFocus ? root.ui.accentColor : root.ui.strokeStrong
    }

    Glyph {
        visible: root.icon !== ""
        x: 12
        anchors.verticalCenter: parent.verticalCenter
        ui: root.ui
        size: 14
        name: root.icon
        color: root.ui.dim
    }

    PushButton {
        id: clear

        visible: root.clearText !== "" && root.text !== ""
        anchors.right: parent.right
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        width: 26
        height: 24
        ui: root.ui
        flat: true
        bare: true
        activeFocusOnTab: false
        glyph: "dismiss"
        glyphSize: 10
        text: root.clearText
        onClicked: root.begin("")
    }
}
