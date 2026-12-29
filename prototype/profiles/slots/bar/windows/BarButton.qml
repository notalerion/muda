// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/BarButton.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

AcrylicButton {
    id: root

    Layout.fillHeight: true
    topInset: 4
    bottomInset: 4
    leftInset: 0
    rightInset: 0
    horizontalPadding: 8

    // Second plate behind an app with several windows
    property bool stacked: false
    // Can be moved along the bar. The place of the pointer is told in the coordinates of the parent
    property bool draggable: false
    property bool dragging: false
    property real grabX: 0
    property real grabY: 0
    property bool shiftHeld: false

    signal dragMoved(x: real, y: real)
    signal dropped(x: real, y: real)

    // Start, Search and Task View have no square behind them (owner); programs do
    property bool plate: true
    readonly property bool plateVisible: root.plate && (root.hovered || root.checked || root.down)

    background: Item {
        // Only the edge that sticks out: the plates are translucent
        Item {
            visible: root.stacked && root.plateVisible
            anchors {
                top: parent.top
                bottom: parent.bottom
                right: parent.right
            }
            width: 3
            clip: true

            Rectangle {
                anchors {
                    top: parent.top
                    bottom: parent.bottom
                    right: parent.right
                }
                width: 16
                radius: Looks.radius.medium
                color: Looks.colors.barButtonActive
                border.color: Looks.colors.barButtonBorder
            }
        }

        Rectangle {
            anchors.fill: parent
            anchors.rightMargin: root.stacked ? 4 : 0
            radius: Looks.radius.medium
            opacity: root.plateVisible ? 1 : 0
            color: root.down ? Looks.colors.barButtonActive
                : root.checked && root.hovered ? (Looks.dark ? "#17FFFFFF" : "#B3FFFFFF") : Looks.colors.barButton
            border.color: Looks.colors.barButtonBorder

            Behavior on color {
                animation: Looks.transition.color.createObject(this)
            }
            Behavior on opacity {
                animation: Looks.transition.opacity.createObject(this)
            }
        }
    }

    MouseArea {
        id: area

        property bool moved: false

        function place(event: var): point {
            return area.mapToItem(root.parent, event.x, event.y);
        }

        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        preventStealing: root.draggable
        onPressed: event => {
            area.moved = false;
            root.grabX = event.x;
            root.grabY = event.y;
            root.shiftHeld = Boolean(event.modifiers & Qt.ShiftModifier);
            root.down = true;
            root.hoverTimer.stop();
            root.shouldShowTooltip = false;
            if (OpenPopup.current && !OpenPopup.current.holds(root))
                OpenPopup.current.close();
        }
        onPositionChanged: event => {
            if (!root.draggable || !(event.buttons & Qt.LeftButton))
                return;
            if (!area.moved && Math.hypot(event.x - root.grabX, event.y - root.grabY) < 8)
                return;
            area.moved = true;
            root.down = false;
            root.dragging = true;
            const at = area.place(event);
            root.dragMoved(at.x, at.y);
        }
        onReleased: event => {
            root.down = false;
            if (!root.dragging)
                return;
            root.dragging = false;
            const at = area.place(event);
            root.dropped(at.x, at.y);
        }
        onCanceled: {
            root.down = false;
            if (root.dragging) {
                root.dragging = false;
                root.dropped(NaN, NaN);
            }
        }
        onClicked: event => {
            if (area.moved)
                return;
            if (event.button === Qt.LeftButton)
                root.clicked();
            else if (event.button === Qt.RightButton && typeof root.altAction === "function")
                root.altAction();
            else if (event.button === Qt.MiddleButton && typeof root.middleClickAction === "function")
                root.middleClickAction();
        }
    }
}
