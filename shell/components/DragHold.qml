// SPDX-License-Identifier: GPL-3.0-or-later
// Something dragged from a window rests here for half a second. Let go here, it stays where it was
// Same file in shell/components and prototype/profiles/slots/bar
// New: looked at DropArea of Qt and the one of shell/pieces/desktop/DesktopIcons.qml, which takes files itself
import QtQuick

DropArea {
    id: root

    signal held()

    onEntered: drag => drag.accept(Qt.IgnoreAction)
    onPositionChanged: drag => drag.accept(Qt.IgnoreAction)
    onDropped: drop => drop.accepted = false

    Timer {
        id: rest

        interval: 500
        running: root.containsDrag
        onTriggered: root.held()
    }
}
