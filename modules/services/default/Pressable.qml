// SPDX-License-Identifier: GPL-3.0-or-later
// From: Press, Place, Tile, and Card and Line of the store: what a plate that can be pressed does
import QtQuick

Rectangle {
    id: root

    property var look: null
    property string says: ""
    property bool still: false
    readonly property alias hovered: mouse.containsMouse
    readonly property alias pressed: mouse.pressed
    signal clicked

    border.width: activeFocus ? 2 : 0
    border.color: look.accentColor
    activeFocusOnTab: !still
    Accessible.role: Accessible.Button
    Accessible.name: says
    Accessible.onPressAction: root.clicked()
    Keys.onPressed: event => {
        event.accepted = [Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key);
        if (event.accepted && !event.isAutoRepeat)
            root.clicked();
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        enabled: !root.still
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
