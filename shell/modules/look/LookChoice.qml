// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// One of several answers: Space, Enter or a click takes it
Rectangle {
    id: root

    property bool picked: false
    readonly property alias hovered: area.containsMouse

    signal clicked

    activeFocusOnTab: true
    Keys.onSpacePressed: root.clicked()
    Keys.onReturnPressed: event => root.enter(event)
    Keys.onEnterPressed: event => root.enter(event)

    // On the answer that is chosen already, or from a field in it, the page may take the key
    function enter(event: var): void {
        event.accepted = root.activeFocus && !root.picked;
        if (event.accepted && !event.isAutoRepeat)
            root.clicked();
    }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.clicked()
    }
}
