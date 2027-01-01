// SPDX-License-Identifier: GPL-3.0-or-later
// Rings that close around the pointer. White between dark edges: seen on every ground, in every style
// From: DisplayNumber.qml
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var modelData
    readonly property point at: root.modelData.at
    readonly property int reach: 110
    readonly property int smallest: 14
    readonly property bool still: Saver.motion === 0
    property real way: root.still ? 0.5 : 0

    signal done

    screen: root.modelData.screen
    color: "transparent"
    implicitWidth: root.reach * 2 + 8
    implicitHeight: root.implicitWidth
    mask: Region {}

    anchors {
        left: true
        top: true
    }

    WlrLayershell.margins.left: root.at.x - root.implicitWidth / 2
    WlrLayershell.margins.top: root.at.y - root.implicitHeight / 2
    WlrLayershell.namespace: "muda-find-pointer"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Repeater {
        model: 3

        Rectangle {
            id: ring

            required property int index
            readonly property real widest: root.reach * (ring.index + 1) / 3

            anchors.centerIn: parent
            width: 2 * (ring.widest + (root.smallest - ring.widest) * root.way)
            height: ring.width
            radius: ring.width / 2
            color: "transparent"
            border.width: 5
            border.color: "#b0000000"

            Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                radius: width / 2
                color: "transparent"
                border.width: 3
                border.color: "white"
            }
        }
    }

    NumberAnimation {
        target: root
        property: "way"
        to: root.still ? 0.5 : 1
        duration: 700
        easing.type: Easing.InOutQuad
        running: true
        onFinished: root.done()
    }
}
