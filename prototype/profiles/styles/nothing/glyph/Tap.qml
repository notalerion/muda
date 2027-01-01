// SPDX-License-Identifier: GPL-3.0-or-later
// New: the TapHandlers of glyph-rice, which have no keyboard and no pointer states
pragma ComponentBehavior: Bound

import QtQuick

MouseArea {
    id: root

    property real radius: Math.min(root.width, root.height) / 2
    property bool ring: true

    signal tapped
    signal menu

    anchors.fill: parent
    activeFocusOnTab: root.enabled
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: mouse => mouse.button === Qt.RightButton ? root.menu() : root.tapped()
    Keys.onPressed: event => {
        const press = [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key);
        if (event.key !== Qt.Key_Menu && !press)
            return;
        event.accepted = true;
        if (!root.enabled)
            return;
        if (event.key === Qt.Key_Menu || (event.modifiers & Qt.ShiftModifier))
            root.menu();
        else
            root.tapped();
    }

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: "#808080"
        opacity: root.pressed ? 0.3 : root.containsMouse ? 0.16 : 0
    }

    Rectangle {
        anchors { fill: parent; margins: -4 }
        visible: root.ring && root.activeFocus
        radius: root.radius + 4
        color: "transparent"
        border { width: Theme.contrast ? 4 : 2; color: Theme.fg }
    }
}
