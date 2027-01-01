// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/screenshot/windows/WRectangularSelection.qml and ColorPick.qml
// Marks a part of any screen with the mouse, in the measure of that screen. Escape and the right button go back
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.pieces

Variants {
    id: root

    required property string hint
    readonly property int smallest: 8

    signal marked(screenName: string, area: rect)
    signal cancelled

    model: Quickshell.screens

    PanelWindow {
        id: win

        required property ShellScreen modelData
        property rect area: Snip.NONE

        screen: win.modelData
        color: "transparent"
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        WlrLayershell.namespace: "muda-mark-part"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        MouseArea {
            id: mouse

            property point from

            anchors.fill: parent
            focus: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.CrossCursor
            Keys.onEscapePressed: root.cancelled()

            onPressed: event => {
                if (event.button === Qt.RightButton)
                    root.cancelled();
                else
                    mouse.from = Qt.point(event.x, event.y);
            }
            onPositionChanged: event => {
                if (mouse.pressedButtons & Qt.LeftButton)
                    win.area = Snip.rounded(Snip.between(mouse.from, Snip.inside(Qt.point(event.x, event.y), mouse)));
            }
            onReleased: event => {
                if (event.button !== Qt.LeftButton)
                    return;
                if (win.area.width >= root.smallest && win.area.height >= root.smallest)
                    root.marked(win.modelData.name, win.area);
                else
                    win.area = Snip.NONE;
            }
        }

        Cutout {
            anchors.fill: parent
            tone: "#66000000"
            hole: win.area
        }

        Rectangle {
            visible: win.area.width > 0
            x: win.area.x - 1
            y: win.area.y - 1
            width: win.area.width + 2
            height: win.area.height + 2
            color: "transparent"
            border.width: 1
            border.color: "#ffffff"
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 48
            visible: win.area.width === 0
            width: words.implicitWidth + 32
            height: words.implicitHeight + 16
            radius: 8
            color: "#d9000000"

            Text {
                id: words

                anchors.centerIn: parent
                text: root.hint
                color: "#ffffff"
                font.pixelSize: 14
            }
        }
    }
}
