// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/BarButton.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../../styles/windows"

AcrylicButton {
    id: root

    Layout.fillHeight: true
    topInset: 4
    bottomInset: 4
    leftInset: 0
    rightInset: 0
    horizontalPadding: 8

    // The taskbar it stands on (BarContent.qml)
    required property var bar
    readonly property var services: root.bar.services
    readonly property var bus: root.bar.bus
    readonly property string screenName: root.bar.screenName
    readonly property bool barAtBottom: root.bar.barAtBottom

    // The panel it opens, its words and the rows of its menu
    property string slot: ""
    property string tip: ""
    property bool tipAllowed: !root.checked
    property var rows: []
    property alias menu: ownMenu
    property var press: root.slot === "" ? null : () => root.bus.toggle(root.slot, root.screenName)

    checked: root.slot !== "" && root.bar.openSlot === root.slot
    onClicked: root.press?.()
    altAction: () => {
        if (root.rows.length > 0)
            ownMenu.toggle();
    }
    onHoveredChanged: {
        if (root.slot !== "")
            root.bus.emit("slot.soon", root.screenName, { slot: root.slot, soon: root.hovered });
    }

    BarMenu {
        id: ownMenu

        anchorItem: root
        barAtBottom: root.barAtBottom
        model: root.rows
    }

    BarToolTip {
        barAtBottom: root.barAtBottom
        extraVisibleCondition: root.shouldShowTooltip && root.tipAllowed && root.tip !== "" && !ownMenu.active
        text: root.tip
    }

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
    readonly property var options: root.services.taskbar ?? null
    // Light or dark parts: the bar knows what is behind it, a flyout follows the style
    // qmllint disable missing-property
    readonly property bool dark: root.QsWindow.window?.dark ?? Looks.dark
    // qmllint enable missing-property
    readonly property color fg: root.dark ? Looks.darkColors.fg : Looks.lightColors.fg
    readonly property color subfg: root.dark ? Looks.darkColors.subfg : Looks.lightColors.subfg

    function plateColor(onDark: string, onLight: string): color {
        const c = Qt.color(root.dark ? onDark : onLight);
        return Qt.rgba(c.r, c.g, c.b, Math.min(1, c.a * (root.options?.get("plateStrength") ?? 100) / 100));
    }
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
                color: root.plateColor("#0AFFFFFF", "#4DFFFFFF")
                border.color: root.plateColor("#18FFFFFF", "#0F000000")
            }
        }

        Rectangle {
            anchors.fill: parent
            anchors.rightMargin: root.stacked ? 4 : 0
            radius: Looks.radius.medium
            opacity: root.plateVisible ? 1 : 0
            color: root.down ? root.plateColor("#0AFFFFFF", "#4DFFFFFF")
                : root.checked && root.hovered ? root.plateColor("#17FFFFFF", "#B3FFFFFF") : root.plateColor("#0FFFFFFF", "#80FFFFFF")
            border.color: root.plateColor("#18FFFFFF", "#0F000000")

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
