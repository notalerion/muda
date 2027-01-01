// SPDX-License-Identifier: GPL-3.0-or-later
// A short sign at the top of a screen that takes neither the pointer nor the keys.
// From: FullScreenWays.qml
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.modules.look

PanelWindow {
    id: root

    required property string line
    property string more: ""

    anchors.top: true
    margins.top: 72
    implicitWidth: sign.width
    implicitHeight: sign.height
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    mask: Region {}
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "muda-short-sign"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Rectangle {
        id: sign

        width: words.width + 40
        height: words.height + 24
        radius: Look.radius
        color: Look.bg
        border.width: 1
        border.color: Look.line

        Column {
            id: words

            anchors.centerIn: parent
            spacing: 4

            LookText {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: text !== ""
                text: root.line
            }
            LookText {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: text !== ""
                soft: true
                font.pixelSize: Look.subText
                text: root.more
            }
        }
    }
}
